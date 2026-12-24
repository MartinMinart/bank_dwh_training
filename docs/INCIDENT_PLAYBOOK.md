# Инцидент-плейбук: DQ FAIL по сверке витрины с ABS

**Область:** витрина `dm.loan_daily` и эталон `src.abs_balances`
(PostgreSQL `bank_dwh_training`). **Статус:** демонстрационный регламент.
Docker-стек и SQL-проверки запускались 24.12.2026.

Связанные документы: [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml),
[DATA_QUALITY.md](DATA_QUALITY.md) §7–§10, [DATA_GOVERNANCE.md](DATA_GOVERNANCE.md) §4.3 и §7,
[openmetadata/README.md](../openmetadata/README.md).

---

## 1. Триггер

Запуск DQ-тестов OpenMetadata:

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata test -c /tests/loan_daily_tests.yaml
```

**Триггер инцидента:** тест `loan_daily_vs_abs_reconciliation` завершился
со статусом **FAIL** (кастомный SQL-запрос вернул нарушения сверки
`dm.loan_daily` с `src.abs_balances` по `balance_amount`), **или**
`dbt_test` в DAG `bank_dwh_pipeline` завершился FAIL по тесту витрины, **или**
SQL-проверка `Bases/05_dq_checks.sql` показала рост нарушений
`mart_vs_abs_reconciliation`, `mart_missing_vs_daily_balances`,
`mart_extra_vs_daily_balances`, `dm.loan_daily.grain_duplicates` сверх
ожидаемых демонстрационных значений.

**Важно (демонстрационный контекст):** в демонстрационной базе дефекты **намеренные**
(19 пропущенных строк `% 257 = 0`, 9 дублей `% 503 = 0`, ABS +250 у
`% 113 = 0`). Для них FAIL — **ожидаемый** результат, а не инцидент
(см. `docs/DATA_QUALITY.md` §7.2). Инцидент — это **отклонение от
ожидаемого**: новые пропуски/дубли/расхождения, пустая витрина,
рост числа нарушений или сбой загрузки.

**Диагностика (до объявления инцидента):**

```sql
-- 1. Сколько нарушений и какого типа:
--    выполнить Bases/05_dq_checks.sql и сверить violations с expected

-- 2. Быстрая сверка ABS ↔ mart на отчётную дату
WITH mart AS (
    SELECT contract_id, COUNT(*) AS rows_cnt, MAX(balance_amount) AS mart_amount
    FROM dm.loan_daily
    WHERE report_date = DATE '2026-08-31'
    GROUP BY contract_id
),
abs AS (
    SELECT contract_id, balance_amount AS abs_amount
    FROM src.abs_balances
    WHERE balance_date = DATE '2026-08-31'
)
SELECT COALESCE(m.contract_id, a.contract_id) AS contract_id,
       m.rows_cnt, m.mart_amount, a.abs_amount
FROM mart m
FULL OUTER JOIN abs a ON a.contract_id = m.contract_id
WHERE m.contract_id IS NULL OR a.contract_id IS NULL
   OR m.rows_cnt <> 1 OR m.mart_amount <> a.abs_amount
ORDER BY contract_id;
```

Если результат совпадает с ожидаемыми демонстрационными значениями (19 пропусков,
9 дублей, 44 расхождения +250) — зафиксировать как штатный, инцидент не
открывать. Иначе — перейти к шагам ниже.

---

## 2. Действия

| Шаг | Действие | Кто | Как / где |
|---|---|---|---|
| 1 | **Остановить публикацию** витрины (если работал DAG — он уже остановлен: `om_ingest` не запускается после FAIL `dbt_test`) | Data Custodian / дежурный | Остановить DAG `bank_dwh_pipeline` (пауза) / не запускать `om_ingest`; в SQL: отозвать публикацию/чтение из витрины или скрыть дашборд в Superset; не пересобирать витрину до устранения причины |
| 2 | **Уведомить владельца** | Data Steward | Канал эскалации из контракта: `#dwh-incidents` (демонстрационный), primary — Data Owner (team `analytics`, `analytics@bank-dwh-training.local`), secondary — Data Steward; указать: таблица, правило DQ, число нарушений, примеры `contract_id` |
| 3 | **Создать инцидент в OpenMetadata** | Data Steward | UI: карточка таблицы `dm.loan_daily` → вкладка **Data Quality / Issues** (или **Incidents**) → создать инцидент: тип «Data Quality / Pipeline», описание, затронутые тесты, ссылка на контракт `contracts/dm_loan_daily.yaml`; продублировать запись в журнале инцидентов команды |
| 4 | **RCA (анализ первопричины)** | Data Owner + Data Steward | Сравнить с `Bases/01_init_bank_dwh.sql` (генерация), журналом изменений (`git log`), результатами `Bases/05_dq_checks.sql`; проверить: не изменились ли данные/схема, не сломалась ли сверка (дата, `balance_date`, `order by`), не влияет ли намеренный дефект. Зафиксировать: триггер → причина → влияние → corrective action |
| 5 | **Повторный запуск** | Data Custodian | После устранения причины: пересоздать/обновить данные (при необходимости `docker compose -f docker-compose.training.yml down -v && up -d`), выполнить `dbt run` / `dbt test`, затем `metadata ingest` и `metadata test`; убедиться, что DQ-результат вернулся к ожидаемому (демонстрационные дефекты — по списку, остальные тесты — PASS) |
| 6 | **Закрыть инцидент** | Data Steward | В OpenMetadata перевести инцидент в Resolved, добавить RCA и ссылку на повторный прогон; при необходимости добавить новое правило в `docs/DATA_QUALITY.md` и тест в `openmetadata/tests/` (правило «Профилактика», DATA_GOVERNANCE §4.3) |

### Запреты на время инцидента

- Не запускать `om_ingest` (загрузку метаданных) при FAIL `dbt_test`:
  в DAG это обеспечивается порядком `dbt_run >> dbt_test >> om_ingest`
  (при FAIL задачи-предшественника следующая не запускается).
- Не править замороженные файлы (`Bases/01_init_bank_dwh.sql`,
  `Bases/02_tasks.md`, `Bases/03_answers.sql`, `docker-compose.training.yml`);
  исправления — только новым файлом-надстройкой и через версию контракта.
- Не отключать упавший DQ-тест без записи в DATA_QUALITY и решения
  Data Owner.

---

## 3. Команды для шагов

```bash
# Остановить DAG (пауза) — Airflow UI или CLI
docker compose -f docker-compose.airflow.yml exec airflow-webserver \
  airflow dags pause bank_dwh_pipeline

# Проверка состояния витрины и ABS (после разрешения на запуск)
docker exec -it bank-dwh-training psql -U trainee -d bank_dwh_training \
  -c "SELECT report_date, COUNT(*), COUNT(DISTINCT contract_id) FROM dm.loan_daily GROUP BY 1;"

# Повторный прогон после устранения
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata test -c /tests/loan_daily_tests.yaml

# Снять паузу с DAG
docker compose -f docker-compose.airflow.yml exec airflow-webserver \
  airflow dags unpause bank_dwh_pipeline
```

> Проверено на Docker: PostgreSQL, OpenMetadata 1.10.0, Elasticsearch,
> ingestion-контейнер и Airflow запускаются. Не проверены раздел Incidents
> в UI 1.10 и реальный канал уведомлений. `#dwh-incidents` и адреса остаются
> демонстрационными плейсхолдерами. Database service credentials пересозданы,
> а кастомная сверка фактически имеет статус `Failed`.
