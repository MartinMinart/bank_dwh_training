#!/usr/bin/env python3
# ============================================================
# scripts/om_test_cases.py
# ============================================================
# Работа с тест-кейсами OpenMetadata 1.10 через REST API:
#   - create_test_case(base_url, token, payload) — POST /api/v1/dataQuality/testCases;
#   - get_failed_tests(base_url, token) — GET /api/v1/dataQuality/testCases/search/list?testCaseStatus=Failed;
#   - пример payload для tableCustomSQLQuery (сверка dm.loan_daily с src.abs_balances).
# Образец: examples/OpenMetadata_тесты_для_ЗОМ.md §1.
#
# Запуск (требуется requests и OM_JWT_TOKEN в окружении):
#   py -3 scripts/om_test_cases.py --list-failed
#   py -3 scripts/om_test_cases.py --create-example
#
# Токен берётся ТОЛЬКО из переменной окружения OM_JWT_TOKEN
# (см. openmetadata/README.md, раздел «Получить JWT-токен»).
#
# TODO: скрипт НЕ проверялся на живом OpenMetadata (Docker недоступен).
#   При первом запуске проверить:
#   - точный формат endpoint и полей payload в 1.10 (entityLink, testSuite,
#     parameterValues, operator "==" или "<=" при strategy=ROWS);
#   - привязку теста к TestSuite (сейчас testSuite не передаётся — если API
#     требует, добавить id/FQN существующего Executable Test Suite таблицы);
#   - установить зависимость: pip install requests.
# ============================================================

from __future__ import annotations

import argparse
import logging
import os
import sys

import requests

DEFAULT_BASE_URL = "http://localhost:8585"
DEFAULT_TIMEOUT = 30
TEST_CASES_PATH = "/api/v1/dataQuality/testCases"
FAILED_TESTS_PATH = "/api/v1/dataQuality/testCases/search/list"

# FQN таблицы в каталоге OpenMetadata: service.database.schema.table
TABLE_FQN = "bank_dwh_training.bank_dwh_training.dm.loan_daily"

# Каноническая сверка dm.loan_daily с src.abs_balances (SQL.md §2):
# одинаковый фильтр периода, present-флаг, IS NOT DISTINCT FROM,
# IS DISTINCT FROM, CASE по present IS NULL.
EXAMPLE_SQL = """WITH latest AS (
    SELECT MAX(balance_date) AS d
    FROM src.abs_balances
),
mart AS (
    SELECT
        m.contract_id,
        COUNT(*)              AS rows_cnt,
        SUM(m.balance_amount) AS mart_amount,
        TRUE                  AS present
    FROM dm.loan_daily m
    CROSS JOIN latest l
    WHERE m.report_date = l.d
    GROUP BY m.contract_id
),
abs AS (
    SELECT
        a.contract_id,
        SUM(a.balance_amount) AS abs_amount,
        TRUE                  AS present
    FROM src.abs_balances a
    CROSS JOIN latest l
    WHERE a.balance_date = l.d
    GROUP BY a.contract_id
)
SELECT
    COALESCE(m.contract_id, a.contract_id) AS contract_id,
    m.rows_cnt,
    m.mart_amount,
    a.abs_amount,
    CASE
        WHEN m.present IS NULL THEN 'нет в витрине'
        WHEN a.present IS NULL THEN 'лишнее в витрине'
        WHEN m.rows_cnt <> 1   THEN 'дубли в витрине'
        ELSE 'расходится сумма'
    END AS reason
FROM mart m
FULL OUTER JOIN abs a
    ON m.contract_id IS NOT DISTINCT FROM a.contract_id
WHERE m.present IS NULL
   OR a.present IS NULL
   OR m.rows_cnt <> 1
   OR m.mart_amount IS DISTINCT FROM a.abs_amount"""


def _headers(token: str) -> dict:
    return {
        "Authorization": f"Bearer {token}",
        "Accept": "application/json",
        "Content-Type": "application/json",
    }


def _parse_json(response: requests.Response, url: str):
    """Возвращает JSON ответа или ValueError, если тело не JSON."""
    try:
        return response.json()
    except ValueError as exc:
        raise ValueError(
            f"{url}: ответ не JSON (HTTP {response.status_code}): {response.text[:200]!r}"
        ) from exc


def create_test_case(
    base_url: str,
    token: str,
    payload: dict,
    timeout: int = DEFAULT_TIMEOUT,
):
    """Создаёт TestCase: POST /api/v1/dataQuality/testCases."""
    url = base_url.rstrip("/") + TEST_CASES_PATH
    try:
        response = requests.post(
            url,
            headers=_headers(token),
            json=payload,
            timeout=timeout,
        )
    except requests.Timeout as exc:
        logging.error("Таймаут POST %s (%s с)", url, timeout)
        raise
    except requests.RequestException as exc:
        logging.error("Ошибка запроса POST %s: %s", url, exc)
        raise

    # 4xx/5xx -> HTTPError (подробности в теле ответа)
    response.raise_for_status()
    return _parse_json(response, url)


def get_failed_tests(
    base_url: str,
    token: str,
    limit: int = 100,
    timeout: int = DEFAULT_TIMEOUT,
):
    """Возвращает упавшие TestCase: GET .../search/list?testCaseStatus=Failed."""
    url = base_url.rstrip("/") + FAILED_TESTS_PATH
    params = {"testCaseStatus": "Failed", "limit": limit}
    try:
        response = requests.get(
            url,
            headers=_headers(token),
            params=params,
            timeout=timeout,
        )
    except requests.Timeout as exc:
        logging.error("Таймаут GET %s (%s с)", url, timeout)
        raise
    except requests.RequestException as exc:
        logging.error("Ошибка запроса GET %s: %s", url, exc)
        raise

    response.raise_for_status()
    return _parse_json(response, url)


def build_example_payload() -> dict:
    """Пример payload для tableCustomSQLQuery: сверка loan_daily vs abs_balances."""
    return {
        "name": "loan_daily_vs_abs_reconciliation",
        "testDefinition": "tableCustomSQLQuery",
        "entityLink": f"<#E::table::{TABLE_FQN}>",
        "parameterValues": [
            {"name": "sqlExpression", "value": EXAMPLE_SQL},
            {"name": "strategy", "value": "ROWS"},
            {"name": "operator", "value": "<="},
            {"name": "threshold", "value": "0"},
        ],
        "description": (
            "Сверка dm.loan_daily с src.abs_balances на MAX(balance_date): "
            "пропуски, лишние, дубли и расхождение суммы (ожидаемо FAIL на учебных дефектах)"
        ),
    }


def main() -> int:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
    )
    parser = argparse.ArgumentParser(
        description="Создание тест-кейсов OpenMetadata и список упавших тестов."
    )
    parser.add_argument(
        "--base-url",
        default=os.environ.get("OM_BASE_URL", DEFAULT_BASE_URL),
        help="адрес OpenMetadata (по умолчанию OM_BASE_URL или http://localhost:8585)",
    )
    parser.add_argument("--list-failed", action="store_true", help="показать упавшие TestCase")
    parser.add_argument(
        "--create-example",
        action="store_true",
        help="создать пример TestCase tableCustomSQLQuery для dm.loan_daily",
    )
    args = parser.parse_args()

    token = os.environ.get("OM_JWT_TOKEN", "").strip()
    if not token:
        logging.error(
            "Не задана переменная окружения OM_JWT_TOKEN. Получите токен по "
            "openmetadata/README.md (раздел «Получить JWT-токен»)."
        )
        return 2
    if not (args.list_failed or args.create_example):
        parser.print_help()
        return 1

    try:
        if args.create_example:
            result = create_test_case(args.base_url, token, build_example_payload())
            name = result.get("fullyQualifiedName") or result.get("name")
            logging.info("Test-кейс создан: %s", name)
        if args.list_failed:
            data = get_failed_tests(args.base_url, token)
            rows = data.get("data", []) if isinstance(data, dict) else data
            if not isinstance(rows, list):
                rows = []
            logging.info("Упавших тест-кейсов: %d", len(rows))
            for item in rows:
                logging.info("FAILED %s", item.get("fullyQualifiedName") or item.get("name"))
    except (requests.RequestException, ValueError, RuntimeError) as exc:
        logging.error("Ошибка: %s", exc)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
