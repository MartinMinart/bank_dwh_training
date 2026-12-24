"""Тесты scripts/reconcile_loan_daily.py на in-memory DataFrame (без БД и Docker)."""

from __future__ import annotations

import importlib.util
from pathlib import Path

import pandas as pd  # pyright: ignore[reportMissingImports,reportMissingModuleSource]
import pytest  # pyright: ignore[reportMissingImports,reportMissingModuleSource]

ROOT = Path(__file__).resolve().parents[1]
MODULE_PATH = ROOT / "scripts" / "reconcile_loan_daily.py"

_spec = importlib.util.spec_from_file_location("reconcile_loan_daily", MODULE_PATH)
assert _spec is not None and _spec.loader is not None
reconcile_loan_daily = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(reconcile_loan_daily)

load = reconcile_loan_daily.load
reconcile = reconcile_loan_daily.reconcile

COLUMNS = ["report_date", "contract_id", "kop", "rows_cnt"]


def make_frame(rows):
    """Агрегированная выгрузка в формате, который возвращает load()."""
    return pd.DataFrame(rows, columns=COLUMNS)


def test_reconcile_no_discrepancies():
    src = make_frame([
        ("2026-08-31", "1", 10000, 1),
        ("2026-08-31", "2", 2500, 1),
    ])
    dwh = src.copy()

    diff = reconcile(src, dwh)

    assert diff.empty


def test_reconcile_missing_in_dwh():
    src = make_frame([
        ("2026-08-31", "1", 10000, 1),
        ("2026-08-31", "2", 2500, 1),
    ])
    dwh = make_frame([
        ("2026-08-31", "1", 10000, 1),
    ])

    diff = reconcile(src, dwh)

    assert len(diff) == 1
    row = diff.iloc[0]
    assert row["contract_id"] == "2"
    assert row["reason"] == "нет в DWH"
    assert int(row["kop_src"]) == 2500
    assert pd.isna(row["kop_dwh"])


def test_reconcile_extra_in_dwh():
    src = make_frame([("2026-08-31", "1", 10000, 1)])
    dwh = make_frame([
        ("2026-08-31", "1", 10000, 1),
        ("2026-08-31", "3", 700, 1),
    ])

    diff = reconcile(src, dwh)

    assert len(diff) == 1
    row = diff.iloc[0]
    assert row["contract_id"] == "3"
    assert row["reason"] == "лишнее в DWH"
    assert pd.isna(row["kop_src"])
    assert int(row["kop_dwh"]) == 700


def test_reconcile_amount_mismatch():
    src = make_frame([("2026-08-31", "1", 10000, 1)])
    dwh = make_frame([("2026-08-31", "1", 12500, 1)])

    diff = reconcile(src, dwh)

    assert len(diff) == 1
    row = diff.iloc[0]
    assert row["contract_id"] == "1"
    assert row["reason"] == "расходится сумма"
    assert int(row["kop_src"]) == 10000
    assert int(row["kop_dwh"]) == 12500


def test_reconcile_duplicates_in_dwh():
    # В DWH по ключу две строки: сумма совпала, но rows_cnt = 2.
    src = make_frame([("2026-08-31", "1", 10000, 1)])
    dwh = make_frame([("2026-08-31", "1", 10000, 2)])

    diff = reconcile(src, dwh)

    assert len(diff) == 1
    row = diff.iloc[0]
    assert row["contract_id"] == "1"
    assert row["reason"] == "дубли в DWH"
    assert int(row["rows_cnt_dwh"]) == 2
    assert int(row["rows_cnt_src"]) == 1


def test_reconcile_duplicates_in_source():
    src = make_frame([("2026-08-31", "1", 10000, 2)])
    dwh = make_frame([("2026-08-31", "1", 10000, 1)])

    diff = reconcile(src, dwh)

    assert len(diff) == 1
    row = diff.iloc[0]
    assert row["contract_id"] == "1"
    assert row["reason"] == "дубли в источнике"
    assert int(row["rows_cnt_src"]) == 2
    assert int(row["rows_cnt_dwh"]) == 1


def test_load_counts_rows_and_filters_period(tmp_path):
    csv_path = tmp_path / "dwh.csv"
    csv_path.write_text(
        "report_date,contract_id,balance_amount\n"
        "2026-08-31,1,100.00\n"
        "2026-08-31,1,50.50\n"
        "2026-08-31,2,10.00\n"
        "2026-08-30,3,5.00\n",
        encoding="utf-8",
    )

    loaded = load(str(csv_path), "2026-08-31", "2026-09-01")

    assert list(loaded.columns) == COLUMNS
    assert len(loaded) == 2  # ключ 3 вне периода [2026-08-31, 2026-09-01)
    by_key = loaded.set_index("contract_id")
    assert int(by_key.loc["1", "kop"]) == 15050
    assert int(by_key.loc["1", "rows_cnt"]) == 2
    assert int(by_key.loc["2", "kop"]) == 1000
    assert int(by_key.loc["2", "rows_cnt"]) == 1


def test_load_rejects_invalid_date_format(tmp_path):
    csv_path = tmp_path / "bad_date.csv"
    csv_path.write_text(
        "report_date,contract_id,balance_amount\n"
        "31.08.2026,1,100.00\n",
        encoding="utf-8",
    )

    with pytest.raises(ValueError, match="YYYY-MM-DD"):
        load(str(csv_path), "2026-08-31", "2026-09-01")


def test_load_rejects_invalid_period_bound(tmp_path):
    csv_path = tmp_path / "ok.csv"
    csv_path.write_text(
        "report_date,contract_id,balance_amount\n"
        "2026-08-31,1,100.00\n",
        encoding="utf-8",
    )

    with pytest.raises(ValueError, match="YYYY-MM-DD"):
        load(str(csv_path), "2026-08-31", "not-a-date")
