# Реестр DQ-требований ЗОМ: dm.loan_daily

**Статус:** демонстрационный реестр, версия 1.0 · **Дата:** 2026-12-24
**Объект:** витрина `dm.loan_daily` (PostgreSQL `bank_dwh_training`).
**Образец:** `examples/OpenMetadata_тесты_для_ЗОМ.md §2` (цепочка
«требование → правило → тест → инцидент»); SQL-сверка — `SQL.md §2`.

Связанные документы: [loan_daily_tests.yaml](../openmetadata/tests/loan_daily_tests.yaml),
[Bases/05_dq_checks.sql](../Bases/05_dq_checks.sql),
[contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml),
[DATA_QUALITY.md](DATA_QUALITY.md), [DATA_GOVERNANCE.md](DATA_GOVERNANCE.md),
[INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

> Статус на 24.12.2026: Docker/PostgreSQL/OpenMetadata запущены, SQL-отчёт
> выполнен и фактические `violations` совпали с `expected`. Authentication
> database service устранён пересозданием service. Кастомная сверка фактически
> имеет статус `Failed` в OpenMetadata с 72 нарушениями.
> Три простых TestCase требуют восстановления executable TestSuite;
> dbt run/test/docs generate и dbt lineage ingestion выполнены.

---

## 1. Реестр «требование → правило → тест»

| ID требования | Формулировка требования | ID правила | Формулировка правила | TestCase (FQN) | TestSuite | Статус |
|---|---|---|---|---|---|---|
| REQ-ZOM-01 | Сумма остатков витрины `dm.loan_daily` на отчётную дату равна эталону `src.abs_balances` | RULE-ZOM-01 | Число расходящихся договоров (пропуски, лишние, дубли, разница `balance_amount`) = 0 | `bank_dwh_training.bank_dwh_training.dm.loan_daily.loan_daily_vs_abs_reconciliation` (`tableCustomSQLQuery`) | `bank_dwh_training.bank_dwh_training.dm.loan_daily` | Active · фактический **Failed** (72 нарушения: 19 пропусков, 9 дублей, 44 расхождения) |
| REQ-ZOM-02 | Отчётная дата `report_date` обязательна к заполнению | RULE-ZOM-02 | NULL в `report_date` = 0 | `bank_dwh_training.bank_dwh_training.dm.loan_daily.loan_daily_report_date_not_null` (`columnValuesToBeNotNull`) | `bank_dwh_training.bank_dwh_training.dm.loan_daily` | Active · PASS (ожидается) |
| REQ-ZOM-03 | Остаток `balance_amount` не отрицателен | RULE-ZOM-03 | `balance_amount < 0` = 0 | `bank_dwh_training.bank_dwh_training.dm.loan_daily.loan_daily_balance_amount_non_negative` (`columnValuesToBeBetween`, minValue=0) | `bank_dwh_training.bank_dwh_training.dm.loan_daily` | Active · PASS (ожидается) |
| REQ-ZOM-04 | Витрина за отчётную дату не пустая | RULE-ZOM-04 | `COUNT(*)` >= 1 | `bank_dwh_training.bank_dwh_training.dm.loan_daily.loan_daily_row_count_min_1` (`tableRowCountToBeBetween`, minValue=1) | `bank_dwh_training.bank_dwh_training.dm.loan_daily` | Active · PASS (ожидается) |
| REQ-ZOM-05 | Зерно витрины `(report_date, contract_id)` уникально | RULE-ZOM-05 | Дублей по `(report_date, contract_id)` = 0 | `Bases/05_dq_checks.sql` → `dm.loan_daily.grain_duplicates` (отдельного TestCase в OpenMetadata нет; дополнительно ловится `loan_daily_vs_abs_reconciliation` через `rows_cnt <> 1`) | — (SQL-отчёт) / `bank_dwh_training.bank_dwh_training.dm.loan_daily` | Active · **ожидается 9** (демонстрационный дефект `contract_id % 503 = 0`) |
| REQ-ZOM-06 | Данные витрины относятся только к ожидаемой отчётной дате 2026-08-31 | RULE-ZOM-06 | `report_date <> DATE '2026-08-31'` = 0 | `Bases/05_dq_checks.sql` → `dm.loan_daily.unexpected_report_date` | — (SQL-отчёт) | Active · 0 (ожидается) |
| REQ-ZOM-07 | Обязательные поля строки витрины заполнены (`report_date, contract_id, client_id, product_id, branch_id, balance_amount`) | RULE-ZOM-07 | NULL в обязательных полях = 0 | `Bases/05_dq_checks.sql` → `dm.loan_daily.key_nulls`; для `report_date` — REQ-ZOM-02 | — (SQL-отчёт) / OpenMetadata suite | Active · 0 (ожидается) |

**Связи:** требование → правило → тест. При изменении требования (например,
бизнес пересматривает SLA или состав колонок) обновляются правило, тест в
`openmetadata/tests/loan_daily_tests.yaml` / SQL-проверка в `Bases/05_dq_checks.sql`
и версия [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml).
При падении теста ссылка на требование показывает бизнес-влияние.

### 1.1. Тесты OpenMetadata (файл loan_daily_tests.yaml)

| № | TestCase name | testDefinitionName | Что проверяет | Ожидаемый результат (демонстрационные данные) |
|---|---|---|---|---|
| 1 | `loan_daily_row_count_min_1` | `tableRowCountToBeBetween` (minValue=1) | минимум 1 строка в витрине | PASS |
| 2 | `loan_daily_report_date_not_null` | `columnValuesToBeNotNull` | NULL в `report_date` | PASS |
| 3 | `loan_daily_balance_amount_non_negative` | `columnValuesToBeBetween` (minValue=0) | `balance_amount >= 0` | PASS |
| 4 | `loan_daily_vs_abs_reconciliation` | `tableCustomSQLQuery` (ROWS <= 0) | каноническая сверка с `src.abs_balances` на `MAX(balance_date)`: одинаковый фильтр, `present`-флаг, равенство в JOIN, `IS DISTINCT FROM` для сумм, `CASE` по `present IS NULL`; ловит пропуски, лишние, дубли и расхождение суммы | фактический **Failed**: 72 нарушения (19 пропусков, 9 дублей, 44 расхождения) |

### 1.2. SQL-проверки (Bases/05_dq_checks.sql)

Колонки отчёта: `check_category, check_name, violations, expected, status`; `status`
сравнивает `violations` с точным `expected`: `OK` (0 = 0), `KNOWN_DEFECT`
(`violations = expected > 0`), `UNEXPECTED` (`violations <> expected`).

| check_name | Что проверяет | Ожидаемое violations (демонстрационные данные) | status |
|---|---|---|---|
| `abs_balances.not_empty` / `daily_balances.not_empty` / `dm.loan_daily.not_empty` | защита от пустой таблицы (иначе сверки/диапазоны дают ложный PASS) | 0 | OK |
| `dm.loan_daily.key_nulls` | NULL в ключевых/обязательных полях витрины | 0 | OK |
| `dm.loan_daily.balance_amount_negative` | `balance_amount < 0` | 0 | OK |
| `dm.loan_daily.overdue_negative` | `overdue_days < 0` или `overdue_amount < 0` | 0 | OK |
| `dm.loan_daily.grain_duplicates` | дубли по `(report_date, contract_id)` | 9 (дефект `% 503 = 0`) | KNOWN_DEFECT |
| `contracts.client_id_orphans` | orphan-договоры без клиента | 1 (демонстрационный orphan 900001) | KNOWN_DEFECT |
| `dim_contract.client_id_orphans` | orphan-договоры без клиента в DDS | 1 (демонстрационный orphan 900001) | KNOWN_DEFECT |
| `mart_missing_vs_daily_balances` | пропуски витрины относительно `src.daily_balances` на 2026-08-31 | 19 (дефект `% 257 = 0`) | KNOWN_DEFECT |
| `mart_extra_vs_daily_balances` | лишние строки в витрине | 0 | OK |
| `abs_vs_daily_balance_mismatch` | расхождение `src.abs_balances` с `src.daily_balances` на 2026-08-31 | 44 (дефект `% 113 = 0`, +250) | KNOWN_DEFECT |
| `mart_vs_abs_reconciliation` | сверка витрины с `src.abs_balances` на 2026-08-31 (пропуски, дубли, сумма) | 72 (19 + 9 + 44) | KNOWN_DEFECT |
| `gl_vs_abs_mismatch` | расхождение `src.gl_balances` с `src.abs_balances` | 45 (25 `% 197` + 20 `% 241`) | KNOWN_DEFECT |
| `gl_vs_daily_mismatch` | расхождение `src.gl_balances` с `src.daily_balances` | 89 (44 `% 113` + 25 `% 197` + 20 `% 241`) | KNOWN_DEFECT |
| `dm.loan_daily.unexpected_report_date` | `report_date <> DATE '2026-08-31'` | 0 | OK |

> Проверено запуском 24.12.2026: точные числа в
> `Bases/05_dq_checks.sql` совпали с расчётом по коду генерации
> `Bases/01_init_bank_dwh.sql`. Любое `UNEXPECTED` — повод для
> [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

---

## 2. Инцидент-плейбук (кратко)

Полная версия — [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md), контракт —
[contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml).

**Триггер:** тест `loan_daily_vs_abs_reconciliation` (или иной тест из §1)
перешёл в **Failed**, либо `Bases/05_dq_checks.sql` показал рост нарушений
сверх ожидаемых демонстрационных значений. **Важно:** для намеренных демонстрационных дефектов
(19 пропусков, 9 дублей, +250 у 44 договоров) FAIL — штатный результат;
инцидент открывается только при **отклонении от ожидаемого** (новые пропуски,
больше дублей, пустая витрина, сбой загрузки).

**Действия:**

1. **Остановить публикацию:** поставить на паузу DAG `bank_dwh_pipeline`
   (при FAIL `dbt_test` задача `om_ingest` не запускается — цепочка
   `dbt_run >> dbt_test >> om_ingest`); не публиковать/скрыть дашборд.
2. **Уведомить владельца:** Data Owner витрины (team `analytics`, канал
   `#dwh-incidents` — демонстрационный плейсхолдер) и Data Steward; указать таблицу,
   правило, число нарушений, примеры `contract_id`.
3. **Создать инцидент в OpenMetadata:** карточка `dm.loan_daily` → Data
   Quality / Incidents → описание, затронутые тесты, ссылка на контракт
   `contracts/dm_loan_daily.yaml`.

**RCA (анализ первопричины):**

- Воспроизвести нарушение SQL из теста/`Bases/05_dq_checks.sql`, получить
  список `contract_id` и классификацию (`нет в витрине` / `лишнее в
  витрине` / `дубли в витрине` / `расходится сумма`).
- Локализовать слой: `src.daily_balances` → `dm.loan_daily` →
  `src.abs_balances`; проверить, не изменились ли данные/схема
  (`Bases/01_init_bank_dwh.sql`, `git log`) и дата среза.
- Оформить: триггер → причина → влияние → corrective action; при
  необходимости завести новое правило в [DATA_QUALITY.md](DATA_QUALITY.md).

**Повторный запуск:**

- После устранения причины пересобрать данные (при необходимости
  `docker compose -f docker-compose.training.yml down -v && up -d`),
  выполнить `dbt run` / `dbt test`, затем `metadata ingest` и
  `metadata test -c /tests/loan_daily_tests.yaml`, сверить
  `Bases/05_dq_checks.sql`.
- Закрывать инцидент **только после повторной сверки** (0 новых расхождений
  сверх ожидаемых демонстрационных), а не после исчезновения уведомления.
