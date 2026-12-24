#!/usr/bin/env python3
# ============================================================
# scripts/reconcile_loan_daily.py
# ============================================================
# Каноническая сверка двух CSV-выгрузок витрины dm.loan_daily и
# эталона src.abs_balances за полуоткрытый период [start, end).
# Образец: examples/Python.md §1.
#
# Что проверяется:
#   - колонки и пустые значения;
#   - сумма balance_amount в копейках через Decimal (ошибка при >2 знаков);
#   - агрегация до merge по ключу (report_date, contract_id);
#   - merge с validate="one_to_one", indicator=True, Int64 без sentinel;
#   - классификация: "нет в DWH" / "лишнее в DWH" / "расходится сумма".
#
# Запуск (после выгрузки CSV; требуется pandas):
#   py -3 scripts/reconcile_loan_daily.py \
#       --src-csv abs_balances.csv --dwh-csv loan_daily.csv \
#       --period-start 2026-08-31 --period-end 2026-09-01
#
# TODO: реальные выгрузки из PostgreSQL делать вручную (Docker недоступен):
#   \copy (SELECT balance_date AS report_date, contract_id, balance_amount
#          FROM src.abs_balances
#          WHERE balance_date >= DATE '2026-08-31'
#            AND balance_date <  DATE '2026-09-01') TO 'abs_balances.csv' CSV HEADER
#   \copy (SELECT report_date, contract_id, balance_amount
#          FROM dm.loan_daily
#          WHERE report_date >= DATE '2026-08-31'
#            AND report_date <  DATE '2026-09-01') TO 'loan_daily.csv' CSV HEADER
# TODO: скрипт НЕ запускался (нет выгрузок и pandas в среде проверки).
# ============================================================

from __future__ import annotations

import argparse
import logging
import sys
from decimal import Decimal, InvalidOperation

import pandas as pd

# Ключ сверки: одна строка витрины = договор × отчётная дата.
KEYS = ["report_date", "contract_id"]
# Обязательные колонки обеих выгрузок (приводятся к единому виду).
REQUIRED_COLUMNS = {"report_date", "contract_id", "balance_amount"}
CENT = Decimal("0.01")


def to_kopecks(path: str, value: str) -> int:
    """Переводит сумму в копейки без молчаливого округления."""
    try:
        d = Decimal(str(value))
    except InvalidOperation as exc:
        raise ValueError(f"{path}: нечисловая сумма {value!r}") from exc
    if not d.is_finite():
        raise ValueError(f"{path}: нечисловая сумма {value!r}")
    # 10.00/10.0 допустимо, 10.005 — ошибка (не теряем точность)
    if d != d.quantize(CENT):
        raise ValueError(f"{path}: больше двух знаков после запятой: {value!r}")
    return int(d * 100)


def load(path: str, period_start: str, period_end: str) -> pd.DataFrame:
    """Читает CSV, проверяет колонки, фильтрует период и суммирует по ключу."""
    try:
        df = pd.read_csv(
            path,
            dtype={
                "report_date": "string",
                "contract_id": "string",
                "balance_amount": "string",
            },
        )
    except FileNotFoundError as exc:
        raise ValueError(f"{path}: файл не найден") from exc

    missing = REQUIRED_COLUMNS - set(df.columns)
    if missing:
        raise ValueError(f"{path}: нет колонок {sorted(missing)}")
    if df[list(REQUIRED_COLUMNS)].isna().any().any():
        raise ValueError(f"{path}: пустые дата, ключ или сумма")

    # Полуоткрытый интервал; даты в формате ISO YYYY-MM-DD (строковое
    # сравнение корректно). Фильтр применяется к ОБЕИМ выгрузкам.
    df = df[(df["report_date"] >= period_start) & (df["report_date"] < period_end)]
    df = df.copy()
    df["kop"] = df["balance_amount"].map(lambda v: to_kopecks(path, v))
    # Агрегация до merge: одна строка на ключ (report_date, contract_id).
    return df.groupby(KEYS, as_index=False)["kop"].sum()


def reconcile(src: pd.DataFrame, dwh: pd.DataFrame) -> pd.DataFrame:
    """Сверяет агрегаты src (эталон) и dwh (витрина); возвращает расхождения."""
    merged = src.merge(
        dwh,
        on=KEYS,
        how="outer",
        suffixes=("_src", "_dwh"),
        indicator=True,
        validate="one_to_one",
    )
    # Целочисленный тип с поддержкой пропуска: не upcast в float.
    merged["kop_src"] = merged["kop_src"].astype("Int64")
    merged["kop_dwh"] = merged["kop_dwh"].astype("Int64")
    merged["reason"] = None
    merged.loc[merged["_merge"] == "left_only", "reason"] = "нет в DWH"
    merged.loc[merged["_merge"] == "right_only", "reason"] = "лишнее в DWH"
    both = merged["_merge"] == "both"
    # Без sentinel -1: -1 может быть валидной суммой.
    amount_diff = (
        merged["kop_src"].isna()
        | merged["kop_dwh"].isna()
        | (merged["kop_src"] != merged["kop_dwh"])
    )
    merged.loc[both & amount_diff, "reason"] = "расходится сумма"
    return merged[merged["reason"].notna()].drop(columns="_merge")


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    parser = argparse.ArgumentParser(
        description="Сверка dm.loan_daily (DWH) с src.abs_balances (источник) по CSV."
    )
    parser.add_argument("--src-csv", required=True, help="CSV эталона (report_date, contract_id, balance_amount)")
    parser.add_argument("--dwh-csv", required=True, help="CSV витрины (report_date, contract_id, balance_amount)")
    parser.add_argument("--period-start", required=True, help="начало периода включительно, YYYY-MM-DD")
    parser.add_argument("--period-end", required=True, help="конец периода не включительно, YYYY-MM-DD")
    parser.add_argument("--out-csv", default=None, help="файл для сохранения расхождений (необязательно)")
    args = parser.parse_args()

    try:
        src = load(args.src_csv, args.period_start, args.period_end)
        dwh = load(args.dwh_csv, args.period_start, args.period_end)
    except (ValueError, pd.errors.ParserError, pd.errors.EmptyDataError) as exc:
        logging.error("Ошибка загрузки данных: %s", exc)
        return 1

    diff = reconcile(src, dwh)
    logging.info(
        "Сверка [%s, %s): ключей в источнике=%d, в DWH=%d, расхождений=%d",
        args.period_start,
        args.period_end,
        len(src),
        len(dwh),
        len(diff),
    )
    if diff.empty:
        logging.info("Расхождений нет")
        return 0

    logging.warning("Найдены расхождения (первые 20):\n%s", diff.head(20).to_string(index=False))
    if args.out_csv:
        diff.to_csv(args.out_csv, index=False)
        logging.info("Расхождения сохранены: %s", args.out_csv)
    return 2


if __name__ == "__main__":
    sys.exit(main())
