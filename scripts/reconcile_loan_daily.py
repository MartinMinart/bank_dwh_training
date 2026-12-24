#!/usr/bin/env python3
# ============================================================
# scripts/reconcile_loan_daily.py
# ============================================================
# Каноническая сверка двух CSV-выгрузок витрины dm.loan_daily и
# эталона src.abs_balances за полуоткрытый период [start, end).
#
# Что проверяется:
#   - колонки и пустые значения;
#   - формат дат report_date и границ периода (строго YYYY-MM-DD);
#   - сумма balance_amount в копейках через Decimal (ошибка при >2 знаков);
#   - агрегация до merge по ключу (report_date, contract_id) с rows_cnt —
#     число исходных строк по ключу (дубли не схлопываются молча);
#   - merge с validate="one_to_one", indicator=True, Int64 без sentinel;
#   - классификация: "нет в DWH" / "лишнее в DWH" / "дубли в DWH" /
#     "дубли в источнике" / "расходится сумма".
#     Сумма по ключу сравнивается по согласованному правилу: SUM(balance_amount)
#     (в копейках) с обеих сторон; дубли по ключу в DWH не маскируются суммой.
#
# Запуск (после выгрузки CSV; требуется pandas):
#   py -3 scripts/reconcile_loan_daily.py \
#       --src-csv abs_balances.csv --dwh-csv loan_daily.csv \
#       --period-start 2026-08-31 --period-end 2026-09-01
#
# Реальные выгрузки из PostgreSQL теперь можно делать вручную (Docker запущен):
#   \copy (SELECT balance_date AS report_date, contract_id, balance_amount
#          FROM src.abs_balances
#          WHERE balance_date >= DATE '2026-08-31'
#            AND balance_date <  DATE '2026-09-01') TO 'abs_balances.csv' CSV HEADER
#   \copy (SELECT report_date, contract_id, balance_amount
#          FROM dm.loan_daily
#          WHERE report_date >= DATE '2026-08-31'
#            AND report_date <  DATE '2026-09-01') TO 'loan_daily.csv' CSV HEADER
# Статус проверки 24.12.2026:
#   - функции load/reconcile покрыты in-memory pytest-тестами;
#   - реальные CSV-выгрузки из PostgreSQL ещё не прогонялись,
#     поэтому следующий шаг — \copy двух дат и повторный запуск скрипта.
# ============================================================

from __future__ import annotations

import argparse
import logging
import re
import sys
from datetime import datetime
from decimal import Decimal, InvalidOperation

try:
    import pandas as pd  # type: ignore[import-not-found,import-untyped]
except ModuleNotFoundError as exc:
    raise SystemExit(
        "Ошибка запуска: пакет pandas не установлен. "
        "Установите его командой: python -m pip install pandas"
    ) from exc

# Ключ сверки: одна строка витрины = договор × отчётная дата.
KEYS = ["report_date", "contract_id"]
# Обязательные колонки обеих выгрузок (приводятся к единому виду).
REQUIRED_COLUMNS = {"report_date", "contract_id", "balance_amount"}
CENT = Decimal("0.01")
DATE_FORMAT = "%Y-%m-%d"
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# Колонки, возвращаемые load(): ключ, сумма в копейках и число строк по ключу.
LOADED_COLUMNS = ["report_date", "contract_id", "kop", "rows_cnt"]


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


def is_valid_iso_date(value: object) -> bool:
    """True только для существующей даты в формате YYYY-MM-DD."""
    if not isinstance(value, str) or not DATE_RE.match(value):
        return False
    try:
        datetime.strptime(value, DATE_FORMAT)
    except ValueError:
        return False
    return True


def validate_period_bound(label: str, value: str) -> None:
    """Проверяет границу периода: строго YYYY-MM-DD и существующая дата."""
    if not is_valid_iso_date(value):
        raise ValueError(f"{label}: ожидается дата YYYY-MM-DD, получено {value!r}")


def load(path: str, period_start: str, period_end: str) -> pd.DataFrame:
    """Читает CSV, проверяет колонки и даты, фильтрует период и агрегирует.

    Возвращает DataFrame по ключам (report_date, contract_id):
      - kop — сумма balance_amount в копейках;
      - rows_cnt — число исходных строк по ключу (для контроля дублей).
    """
    validate_period_bound("period_start", period_start)
    validate_period_bound("period_end", period_end)
    if period_start >= period_end:
        raise ValueError(
            f"period_start ({period_start}) должен быть меньше period_end ({period_end})"
        )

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

    # Строгая проверка формата отчётной даты: строковое сравнение ниже
    # корректно только для YYYY-MM-DD, мусор в дате иначе молча отфильтруется.
    bad_dates = df.loc[~df["report_date"].map(is_valid_iso_date), "report_date"]
    if not bad_dates.empty:
        examples = sorted(set(bad_dates.astype(str)))[:5]
        raise ValueError(
            f"{path}: report_date не в формате YYYY-MM-DD (примеры: {examples})"
        )

    # Полуоткрытый интервал [period_start, period_end).
    df = df[(df["report_date"] >= period_start) & (df["report_date"] < period_end)]
    df = df.copy()
    df["kop"] = df["balance_amount"].map(lambda v: to_kopecks(path, v))
    # Агрегация до merge: одна строка на ключ (report_date, contract_id).
    # rows_cnt сохраняет число исходных строк, чтобы reconcile() видел дубли.
    return df.groupby(KEYS, as_index=False).agg(
        kop=("kop", "sum"),
        rows_cnt=("kop", "size"),
    )


def reconcile(src: pd.DataFrame, dwh: pd.DataFrame) -> pd.DataFrame:
    """Сверяет агрегаты src (эталон) и dwh (витрина); возвращает расхождения.

    Ожидаемые колонки обеих таблиц: report_date, contract_id, kop, rows_cnt
    (как возвращает load()). Возможные reason:
      - "нет в DWH" — ключ есть в источнике, но отсутствует в витрине;
      - "лишнее в DWH" — ключ есть в витрине, но отсутствует в источнике;
      - "дубли в DWH" / "дубли в источнике" — rows_cnt <> 1 по ключу;
      - "расходится сумма" — расходятся SUM(balance_amount) в копейках.
    """
    merged = src.merge(
        dwh,
        on=KEYS,
        how="outer",
        suffixes=("_src", "_dwh"),
        indicator=True,
        validate="one_to_one",
    )
    # Целочисленный тип с поддержкой пропуска: не upcast в float.
    for column in ("kop_src", "kop_dwh", "rows_cnt_src", "rows_cnt_dwh"):
        merged[column] = merged[column].astype("Int64")

    merged["reason"] = None
    left_only = merged["_merge"] == "left_only"
    right_only = merged["_merge"] == "right_only"
    both = merged["_merge"] == "both"
    merged.loc[left_only, "reason"] = "нет в DWH"
    merged.loc[right_only, "reason"] = "лишнее в DWH"

    # Без sentinel -1: -1 может быть валидной суммой.
    amount_diff = (
        merged["kop_src"].isna()
        | merged["kop_dwh"].isna()
        | (merged["kop_src"] != merged["kop_dwh"])
    )
    merged.loc[both & amount_diff, "reason"] = "расходится сумма"
    # Дубли важнее расхождения суммы: строки по ключу не должны схлопываться.
    merged.loc[both & (merged["rows_cnt_src"] != 1), "reason"] = "дубли в источнике"
    merged.loc[both & (merged["rows_cnt_dwh"] != 1), "reason"] = "дубли в DWH"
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
