# Словарь данных bank_dwh_training

**Статус:** рабочая версия 1.0 · **Дата:** 2026-12-24
**Источник истины по типам и ограничениям:** `Bases/01_init_bank_dwh.sql`.
**Источник описаний:** `Bases/04_metadata.sql` (комментарии попадают в каталог
OpenMetadata как Description).

Словарь составлен по DDL и дополнен фактическим запуском PostgreSQL
24.12.2026: скрипт `Bases/04_metadata.sql` применён без ошибок.
Фактические типы и комментарии можно сверить запросом из раздела 6.

Связанные документы: [README.md](../README.md),
[DATA_QUALITY.md](DATA_QUALITY.md),
[DATA_GOVERNANCE.md](DATA_GOVERNANCE.md),
[GLOSSARY.md](GLOSSARY.md),
[Bases/ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md).

---

## 1. Обзор схем и таблиц

| Схема | Таблица | Зерно (гранулярность) | Ограничения в DDL | Строк (расчёт по коду) |
|---|---|---|---|---|
| `src` | `clients` | 1 строка = 1 клиент | PK `client_id`, NOT NULL | 1000 |
| `src` | `products` | 1 строка = 1 продукт | PK `product_id`, NOT NULL | 20 |
| `src` | `branches` | 1 строка = 1 филиал | PK `branch_id`, NOT NULL | 12 |
| `src` | `contracts` | 1 строка = 1 договор | PK `contract_id`, NOT NULL | 5001 (5000 + orphan 900001) |
| `src` | `contract_versions` | 1 строка = договор × версия | PK/UNIQUE нет, NOT NULL | 6250 |
| `src` | `payments` | 1 строка = 1 платёж | PK `payment_id`, NOT NULL | 30 000 |
| `src` | `daily_balances` | 1 строка = договор × отчётная дата | PK/UNIQUE нет, NOT NULL | 10 000 (2 даты × 5000) |
| `src` | `abs_balances` | 1 строка = договор × отчётная дата | PK/UNIQUE нет, NOT NULL | 5000 |
| `src` | `collections` | 1 строка = договор (снимок) | PK/UNIQUE нет, часть nullable | 1551 |
| `src` | `gl_balances` | 1 строка = договор × дата × счёт ГК | PK/UNIQUE нет, NOT NULL | 5000 |
| `dds` | `dim_client` | 1 строка = клиент × версия SCD2 | PK `customer_sk`, NOT NULL | 1100 |
| `dds` | `dim_product` | 1 строка = 1 продукт | PK `product_id` (ALTER); NOT NULL не наследуются (`CREATE TABLE AS`) | 20 |
| `dds` | `dim_branch` | 1 строка = 1 филиал | PK `branch_id` (ALTER); NOT NULL не наследуются (`CREATE TABLE AS`) | 12 |
| `dds` | `dim_contract` | 1 строка = 1 договор (одна версия) | PK `contract_sk`, NOT NULL | 5001 |
| `dm` | `loan_daily` | 1 строка = договор × отчётная дата (`report_date + contract_id`) | Нет ограничений (`CREATE TABLE AS SELECT`) | 4990 (19 удалено, 9 продублировано) |

`FOREIGN KEY`, `UNIQUE` и `CHECK` в DDL не объявлены намеренно (демонстрационные дефекты
и orphan-записи); контроль — `Bases/05_dq_checks.sql` и `docs/DATA_QUALITY.md`.

---

## 2. Схема `src` — источники

### `src.clients`

Клиенты из CRM/ABS/кредитной системы. Зерно: одна строка = один клиент.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `client_id` | bigint | NOT NULL | PK | Бизнес-ключ клиента. |
| `source_system` | text | NOT NULL | | Источник: `CRM`, `ABS`, `LOAN`. |
| `full_name` | text | NOT NULL | | ФИО / наименование клиента. |
| `segment` | text | NOT NULL | | Сегмент: `RETAIL`, `MASS`, `AFFLUENT`, `SME`. |
| `birth_date` | date | NULL | | Дата рождения (nullable). |
| `region_code` | text | NOT NULL | | Код региона `R01`..`R08`. |
| `updated_at` | timestamp | NOT NULL | | Время обновления записи в источнике. |

### `src.products`

Справочник банковских продуктов.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `product_id` | int | NOT NULL | PK | Идентификатор продукта. |
| `product_name` | text | NOT NULL | | Название продукта. |
| `product_group` | text | NOT NULL | | Группа: `MORTGAGE`, `CONSUMER`, `CARD`, `SME_LOAN`. |
| `currency_code` | text | NOT NULL | | Валюта: `RUB`, `USD`. |
| `base_rate` | numeric(6,3) | NOT NULL | | Базовая ставка, % годовых (8.000..12.950). |

### `src.branches`

Справочник филиалов.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `branch_id` | int | NOT NULL | PK | Идентификатор филиала. |
| `branch_name` | text | NOT NULL | | Название филиала. |
| `region_code` | text | NOT NULL | | Код региона `R01`..`R08`. |

### `src.contracts`

Договоры (кредитные сделки) из кредитной системы. Зерно: одна строка = один договор.
Содержит намеренный orphan: `contract_id = 900001`, `client_id = 999999`.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `contract_id` | bigint | NOT NULL | PK | Бизнес-ключ договора. |
| `contract_number` | text | NOT NULL | | Номер договора, формат `CR-2026-NNNNNN`. |
| `client_id` | bigint | NOT NULL | | Клиент-заёмщик, ссылка на `src.clients.client_id` (логическая; может быть orphan). |
| `product_id` | int | NOT NULL | | Продукт, ссылка на `src.products.product_id`. |
| `branch_id` | int | NOT NULL | | Филиал, ссылка на `src.branches.branch_id`. |
| `issue_date` | date | NOT NULL | | Дата выдачи договора. |
| `status` | text | NOT NULL | | Статус: `active`, `closed`, `defaulted`. |
| `loan_amount` | numeric(18,2) | NOT NULL | | Сумма выдачи в валюте договора (в `SPEC.md` упомянута как `amount`). |
| `currency_code` | text | NOT NULL | | Валюта договора: `RUB`, `USD`. |
| `updated_at` | timestamp | NOT NULL | | Время последнего обновления записи в источнике. |

### `src.contract_versions`

Версии договоров из источника: несколько версий на один договор — материал для
дедупликации. У `contract_id % 4 = 0` две версии.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `contract_id` | bigint | NOT NULL | | Договор, ссылка на `src.contracts.contract_id`. PK/UNIQUE нет. |
| `contract_number` | text | NOT NULL | | Номер договора. |
| `client_id` | bigint | NOT NULL | | Клиент договора. |
| `status` | text | NOT NULL | | Статус на версию: `active`, `closed`, `defaulted`. |
| `loan_amount` | numeric(18,2) | NOT NULL | | Сумма договора на версию. |
| `version_date` | timestamp | NOT NULL | | Дата версии (первичный ключ дедупликации). |
| `load_date` | timestamp | NOT NULL | | Дата загрузки версии в хранилище. |

### `src.payments`

Платежи по договорам. Зерно: одна строка = один платёж.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `payment_id` | bigint | NOT NULL | PK | Идентификатор платежа. |
| `contract_id` | bigint | NOT NULL | | Договор платежа, ссылка на `src.contracts.contract_id`. |
| `payment_date` | date | NOT NULL | | Фактическая дата платежа. |
| `due_date` | date | NOT NULL | | Плановая дата платежа; `payment_date > due_date` = просрочка. |
| `amount` | numeric(18,2) | NOT NULL | | Сумма платежа в валюте договора. |
| `payment_status` | text | NOT NULL | | Статус: `processed`, `pending`, `reversed`. |

### `src.daily_balances`

Ежедневные остатки по договорам за две отчётные даты (2026-08-30, 2026-08-31).
Зерно: договор × дата. PK/UNIQUE нет; дубли контролируются SQL.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `balance_date` | date | NOT NULL | | Отчётная дата остатка (2026-08-30, 2026-08-31). |
| `contract_id` | bigint | NOT NULL | | Договор, ссылка на `src.contracts.contract_id`. |
| `balance_amount` | numeric(18,2) | NOT NULL | | Остаток основного долга (`>= 0`). |
| `overdue_days` | int | NOT NULL | | Дней просрочки: 0, 12, 35, 65, 120. |
| `overdue_amount` | numeric(18,2) | NOT NULL | | Сумма просроченной задолженности (`>= 0`). |
| `interest_rate` | numeric(7,4) | NOT NULL | | Процентная ставка, % годовых. |

### `src.abs_balances`

Остатки из ABS на отчётную дату (2026-08-31) — эталон для сверки с витриной.
Зерно: договор × отчётная дата. PK/UNIQUE нет; содержит намеренные расхождения
(+`250` для `contract_id % 113 = 0`).

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `balance_date` | date | NOT NULL | | Отчётная дата остатка (в `SPEC.md` упомянута как `report_date`). |
| `contract_id` | bigint | NOT NULL | | Договор, ссылка на `src.contracts.contract_id`. |
| `balance_amount` | numeric(18,2) | NOT NULL | | Остаток основного долга по данным ABS (в `SPEC.md` — `total_amount`). |

### `src.collections`

Взыскание: стадия, обещания платежа, результат контакта. Снимок на 2026-08-31.
Зерно: договор. PK/UNIQUE нет.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `contract_id` | bigint | NOT NULL | | Договор, ссылка на `src.contracts.contract_id`. |
| `stage` | text | NOT NULL | | Стадия: `soft` (0–29 дн.), `hard` (30–89), `legal` (90+). |
| `overdue_days_at_stage` | int | NOT NULL | | Дней просрочки на момент стадии. |
| `promise_to_pay_date` | date | NULL | | Дата обещанного платежа. |
| `promise_amount` | numeric(18,2) | NULL | | Сумма обещанного платежа. |
| `contact_result` | text | NOT NULL | | Результат контакта: `promise_to_pay`, `partial_payment`, `refused`, `no_contact`, `in_progress`. |
| `updated_at` | timestamp | NOT NULL | | Время обновления записи. |

### `src.gl_balances`

Остатки главной книги (GL) на 2026-08-31 для трёхсторонней сверки.
Зерно: договор × дата × счёт ГК. PK/UNIQUE нет; содержит намеренные расхождения.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `gl_date` | date | NOT NULL | | Дата остатка ГК (2026-08-31). |
| `contract_id` | bigint | NOT NULL | | Договор, ссылка на `src.contracts.contract_id`. |
| `gl_account` | text | NOT NULL | | Счёт: `30101` — основной долг, `30102` — просроченный основной долг. |
| `balance_amount` | numeric(18,2) | NOT NULL | | Остаток по данным ГК. |

---

## 3. Схема `dds` — детальный согласованный слой

### `dds.dim_client`

Измерение клиентов с SCD2 (`valid_from` / `valid_to` / `is_current`).
Зерно: клиент × версия. У `client_id % 10 = 0` две версии (историческая и текущая).

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `customer_sk` | bigint | NOT NULL | PK | Суррогатный ключ версии. |
| `customer_bk` | text | NOT NULL | | Бизнес-ключ клиента, формат `C-NNNNN` (`^C-[0-9]{5}$`). Не UNIQUE. |
| `source_system` | text | NOT NULL | | Исходная система: `CRM`, `ABS`, `LOAN`. |
| `source_client_id` | bigint | NOT NULL | | Ссылка на `src.clients.client_id`. |
| `full_name` | text | NOT NULL | | ФИО / наименование (у исторической версии суффикс `Old`, у новой `New`). |
| `segment` | text | NOT NULL | | Сегмент клиента. |
| `region_code` | text | NOT NULL | | `R01`..`R08`; у новой версии при смене региона — `R99`. |
| `valid_from` | date | NOT NULL | | Начало действия версии. |
| `valid_to` | date | NOT NULL | | Конец действия версии (`9999-12-31` — текущая). |
| `is_current` | boolean | NOT NULL | | Признак текущей версии; `is_current = (valid_to = '9999-12-31')`. |

### `dds.dim_product`

Измерение продуктов — полная копия `src.products`. Создано через
`CREATE TABLE ... AS TABLE src.products WITH NO DATA`, затем добавлен PK
(`NOT NULL` не наследуются, кроме PK-колонки).

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `product_id` | int | NOT NULL | PK | Идентификатор продукта. |
| `product_name` | text | NULL* | | Название продукта. |
| `product_group` | text | NULL* | | Группа продукта. |
| `currency_code` | text | NULL* | | Валюта. |
| `base_rate` | numeric(6,3) | NULL* | | Базовая ставка. |

\* формально nullable из-за `CREATE TABLE AS`; по данным — заполнены.

### `dds.dim_branch`

Измерение филиалов — полная копия `src.branches` (аналогично `dim_product`).

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `branch_id` | int | NOT NULL | PK | Идентификатор филиала. |
| `branch_name` | text | NULL* | | Название филиала. |
| `region_code` | text | NULL* | | Код региона. |

\* формально nullable из-за `CREATE TABLE AS`; по данным — заполнены.

### `dds.dim_contract`

Измерение договоров с SCD2-атрибутами. История не генерируется: одна версия на
договор (включая orphan 900001).

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `contract_sk` | bigint | NOT NULL | PK | Суррогатный ключ (тоже `contract_id`). |
| `contract_id` | bigint | NOT NULL | | Бизнес-ключ договора (`src.contracts.contract_id`). Не UNIQUE. |
| `contract_number` | text | NOT NULL | | Номер договора. |
| `client_id` | bigint | NOT NULL | | Клиент договора (orphan 999999 перенесён). |
| `product_id` | int | NOT NULL | | Продукт. |
| `branch_id` | int | NOT NULL | | Филиал. |
| `issue_date` | date | NOT NULL | | Дата выдачи договора. |
| `status` | text | NOT NULL | | Статус договора. |
| `loan_amount` | numeric(18,2) | NOT NULL | | Сумма договора. |
| `valid_from` | date | NOT NULL | | Начало действия версии (2024-01-01). |
| `valid_to` | date | NOT NULL | | Конец действия версии (9999-12-31). |
| `is_current` | boolean | NOT NULL | | Признак текущей версии (`true`). |

---

## 4. Схема `dm` — витрины

### `dm.loan_daily`

Витрина ежедневных остатков по договорам, собрана из `src.daily_balances` +
`src.contracts` за 2026-08-31 (минуя `dds`). Ограничений нет
(`CREATE TABLE AS SELECT`): все колонки формально nullable, PK/UNIQUE отсутствуют.
Демонстрационные дефекты: удалены строки с `contract_id % 257 = 0`, продублированы строки
с `contract_id % 503 = 0`.

| Колонка | Тип | NULL | Ключ | Описание |
|---|---|---|---|---|
| `report_date` | date | NULL* | | Отчётная дата среза, соответствует `src.abs_balances.balance_date` (в `SPEC.md` — `balance_date`). |
| `contract_id` | bigint | NULL* | | Договор, ссылка на `src.contracts.contract_id`. |
| `client_id` | bigint | NULL* | | Клиент договора, ссылка на `src.clients.client_id`. |
| `product_id` | int | NULL* | | Продукт договора. |
| `branch_id` | int | NULL* | | Филиал договора. |
| `balance_amount` | numeric(18,2) | NULL* | | Остаток основного долга на отчётную дату (в `SPEC.md` — `total_amount`). Не может быть отрицательным. |
| `overdue_days` | int | NULL* | | Количество дней просрочки. |
| `overdue_amount` | numeric(18,2) | NULL* | | Сумма просроченной задолженности. |
| `interest_rate` | numeric(7,4) | NULL* | | Процентная ставка, % годовых. |

\* формально nullable из-за `CREATE TABLE AS SELECT`; по данным — заполнены.
Зерно: `report_date + contract_id`.

---

## 5. Расхождения `SPEC.md` и фактической схемы

| В `SPEC.md` / тестах | В схеме БД | Где |
|---|---|---|
| `src.contracts.amount` | `loan_amount` | `src.contracts` |
| `src.abs_balances.report_date` | `balance_date` | `src.abs_balances` |
| `src.abs_balances.total_amount` | `balance_amount` | `src.abs_balances` |
| `dm.loan_daily.total_amount` | `balance_amount` | `dm.loan_daily` |

В SQL-моделях dbt, тестах OpenMetadata и `Bases/05_dq_checks.sql` используются
**фактические** имена колонок схемы.

---

## 6. Как сверить словарь с живой базой

После запуска основного стека:

```sql
-- Колонки и комментарии (сверить с таблицами выше)
SELECT table_schema,
       table_name,
       ordinal_position,
       column_name,
       data_type,
       is_nullable,
       col_description(format('%I.%I', table_schema, table_name)::regclass,
                       ordinal_position) AS description
FROM information_schema.columns
WHERE table_schema IN ('src', 'dds', 'dm')
ORDER BY table_schema, table_name, ordinal_position;

-- Комментарии к таблицам
SELECT n.nspname AS schema_name,
       c.relname AS table_name,
       obj_description(c.oid, 'pg_class') AS description
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('src', 'dds', 'dm')
  AND c.relkind = 'r'
ORDER BY n.nspname, c.relname;
```

Комментарии из `Bases/04_metadata.sql` появляются после его применения:

```bash
docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/04_metadata.sql
```
