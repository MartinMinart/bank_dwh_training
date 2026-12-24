# Data Quality — правила качества данных bank_dwh_training

**Статус:** рабочая версия 0.1 · **Дата:** 2026-12-23
**Область:** PostgreSQL 15, три схемы: `src` (`clients`, `products`, `branches`,
`contracts`, `contract_versions`, `payments`, `daily_balances`, `abs_balances`,
`collections`, `gl_balances`), `dds` (`dim_client`, `dim_product`, `dim_branch`,
`dim_contract`), `dm` (`loan_daily`). Данные синтетические, демонстрационные дефекты
оставлены намеренно.

> Документ описывает контрольные правила качества данных. Файл
> `Bases/01_init_bank_dwh.sql` не изменяется (правило `AGENTS.md`), поэтому все
> контроли ниже — DQ-правила и SQL-запросы, а не ограничения БД. В DDL объявлены
> только `PRIMARY KEY` и `NOT NULL`; `FOREIGN KEY`, `UNIQUE` и `CHECK` нет.
> Ссылки: [README.md](../README.md), [ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md),
> [02_tasks.md](../Bases/02_tasks.md), [openmetadata/README.md](../openmetadata/README.md).

---

## 1. Измерения качества

| Измерение | Определение | Пример нарушения в bank_dwh_training |
|---|---|---|
| Полнота (completeness) | Обязательные поля заполнены непустыми значениями; нет пропущенных строк | `src.contracts` без существующего клиента (`contract_id = 900001`, `client_id = 999999`); в `dm.loan_daily` удалены 19 строк (`contract_id % 257 = 0`); в `src.collections` нет записи для части просроченных договоров |
| Валидность (validity) | Значения соответствуют коду из справочника и допустимому диапазону | `contracts.status` вне `active/closed/defaulted`; `payments.payment_status` вне `processed/pending/reversed`; `balance_amount < 0`; `loan_amount <= 0` |
| Уникальность (uniqueness) | Нет запрещённых дублей; ключ и зерно уникальны | Дубли в `dm.loan_daily` по зерну `report_date + contract_id` (9 лишних строк, `contract_id % 503 = 0`); дубли `contract_id` в `src.daily_balances` невозможны по зерну, но не запрещены БД |
| Согласованность (consistency) | Связанные поля и слои не противоречат друг другу | `dm.loan_daily` не равна срезу `src.daily_balances` за 2026-08-31; `src.abs_balances` отличается от `src.daily_balances` на +250 (`contract_id % 113 = 0`); `src.gl_balances` расходится с ABS и mart (`% 197`, `% 241`); у `dds.dim_client` SCD2-версии: у каждого 10-го клиента две версии, у остальных одна — контроль текущей версии |
| Своевременность (timeliness) | Данные относятся к нужной отчётной дате и актуальны | Витрина `dm.loan_daily` содержит только 2026-08-31, хотя `src.daily_balances` — две даты (2026-08-30 и 2026-08-31); `src.payments.payment_date` выходит за 2026-08-31 |
| Ссылочная целостность (integrity) | Нет «осиротевших» записей; логические ссылки указывают на существующие строки | `src.contracts.contract_id = 900001` с `client_id = 999999` не существует в `src.clients` (попадает и в `dds.dim_contract`) |
| Точность (accuracy) | Фактическое значение соответствует реальности | В тренажёре проверяется косвенно: сверки `abs_balances` / `gl_balances` / `daily_balances` / `dm.loan_daily`; расхождения заложены генерацией |

---

## 2. Обязательные поля по сущностям

Ограничения `NOT NULL` взяты из `Bases/01_init_bank_dwh.sql`. У
`dm.loan_daily` ограничений нет: таблица создана через `CREATE TABLE ... AS SELECT`
(витрина), поэтому формально все её колонки nullable, а `PRIMARY KEY`, `UNIQUE`,
`FOREIGN KEY`, `CHECK` отсутствуют.

| Сущность (таблица) | Обязательные поля (`NOT NULL`) | Необязательные (`nullable`) | Примечания |
|---|---|---|---|
| `src.clients` | `client_id` (PK), `source_system`, `full_name`, `segment`, `region_code`, `updated_at` | `birth_date` | Генерируется 1000 клиентов |
| `src.products` | `product_id` (PK), `product_name`, `product_group`, `currency_code`, `base_rate` | — | 20 продуктов |
| `src.branches` | `branch_id` (PK), `branch_name`, `region_code` | — | 12 филиалов |
| `src.contracts` | `contract_id` (PK), `contract_number`, `client_id`, `product_id`, `branch_id`, `issue_date`, `status`, `loan_amount`, `currency_code`, `updated_at` | — | 5001 строка: 1..5000 + orphan 900001 |
| `src.contract_versions` | `contract_id`, `contract_number`, `client_id`, `status`, `loan_amount`, `version_date`, `load_date` | — | PK и уникальности нет; 1–2 версии на договор |
| `src.payments` | `payment_id` (PK), `contract_id`, `payment_date`, `due_date`, `amount`, `payment_status` | — | 30 000 платежей |
| `src.daily_balances` | `balance_date`, `contract_id`, `balance_amount`, `overdue_days`, `overdue_amount`, `interest_rate` | — | PK нет; зерно `balance_date + contract_id`; 10 000 строк |
| `src.abs_balances` | `balance_date`, `contract_id`, `balance_amount` | — | PK нет; 5000 строк на 2026-08-31 |
| `src.collections` | `contract_id`, `stage`, `overdue_days_at_stage`, `contact_result`, `updated_at` | `promise_to_pay_date`, `promise_amount` | PK нет; 1551 строка |
| `src.gl_balances` | `gl_date`, `contract_id`, `gl_account`, `balance_amount` | — | PK нет; 5000 строк на 2026-08-31 |
| `dds.dim_client` | `customer_sk` (PK), `customer_bk`, `source_system`, `source_client_id`, `full_name`, `segment`, `region_code`, `valid_from`, `valid_to`, `is_current` | — | SCD2; 1100 строк (1000 текущих + 100 исторических) |
| `dds.dim_product` | Все колонки `src.products` (`product_id` объявлен PK после `CREATE TABLE ... AS TABLE ... WITH NO DATA`) | — | Копия справочника, 20 строк |
| `dds.dim_branch` | Все колонки `src.branches` (`branch_id` — PK) | — | Копия справочника, 12 строк |
| `dds.dim_contract` | `contract_sk` (PK), `contract_id`, `contract_number`, `client_id`, `product_id`, `branch_id`, `issue_date`, `status`, `loan_amount`, `valid_from`, `valid_to`, `is_current` | — | 5001 строка; одна версия на договор, включая orphan 900001 |
| `dm.loan_daily` | — (ограничений нет, `CREATE TABLE AS SELECT`) | `report_date`, `contract_id`, `client_id`, `product_id`, `branch_id`, `balance_amount`, `overdue_days`, `overdue_amount`, `interest_rate` | 4990 строк; ожидаемо 4981 уникальный `contract_id` |

---

## 3. Допустимые значения, коды и диапазоны

### 3.1. Коды и статусы

`CHECK` в DDL нет, поэтому валидность кодов — только DQ-контроль (SQL и тесты).

| Таблица.колонка | Допустимые значения | Правило генерации (код) |
|---|---|---|
| `src.contracts.status` | `active`, `closed`, `defaulted` | `g % 10`: `0` → `closed`, `1` → `defaulted`, иначе `active`; у orphan `active` |
| `src.contracts.currency_code`, `src.products.currency_code` | `RUB`, `USD` | `g % 5 = 0` → `USD`, иначе `RUB` |
| `src.payments.payment_status` | `processed`, `pending`, `reversed` | `g % 12`: `0` → `reversed`, `1` → `pending`, иначе `processed` |
| `src.collections.stage` | `soft`, `hard`, `legal` | `overdue_days < 30` → `soft`, `< 90` → `hard`, иначе `legal`; в данных `12` → `soft`, `35`/`65` → `hard`, `120` → `legal` |
| `src.collections.contact_result` | `promise_to_pay`, `partial_payment`, `refused`, `no_contact`, `in_progress` | `% 13` → `promise_to_pay`, `% 17` → `partial_payment`, `% 19` → `refused`, `% 23` → `no_contact`, иначе `in_progress` |
| `src.gl_balances.gl_account` | `30101`, `30102` | `overdue_days > 0` → `30102` (просрочка), иначе `30101` (основной долг) |
| `src.clients.source_system` | `CRM`, `ABS`, `LOAN` | `g % 3`: `0` → `CRM`, `1` → `ABS`, иначе `LOAN` |
| `src.clients.segment` | `RETAIL`, `MASS`, `AFFLUENT`, `SME` | `g % 4`: `0` → `RETAIL`, `1` → `MASS`, `2` → `AFFLUENT`, иначе `SME` |
| `src.products.product_group` | `MORTGAGE`, `CONSUMER`, `CARD`, `SME_LOAN` | `g % 4`: `0` → `MORTGAGE`, `1` → `CONSUMER`, `2` → `CARD`, иначе `SME_LOAN` |
| `src.clients.region_code`, `src.branches.region_code` | `R01`..`R08` | `'R' \|\| lpad(((g % 8) + 1)::text, 2, '0')` |
| `dds.dim_client.region_code` | `R01`..`R08` для исторических версий, `R99` для новой версии SCD2 | у `client_id % 10 = 0` новая версия (с 2026-06-01) получает `R99` |
| `dds.dim_client.customer_bk` | `C-00001`..`C-01000` (`^C-[0-9]{5}$`) | `'C-' \|\| lpad(client_id::text, 5, '0')` |
| `src.contracts.contract_number` | `CR-2026-NNNNNN` | `'CR-2026-' \|\| lpad(g::text, 6, '0')`; orphan — `CR-2026-900001` |

### 3.2. Диапазоны и sanity-правила

| Таблица.колонка | Диапазон / правило | Как получено в генерации |
|---|---|---|
| `src.contracts.loan_amount` | `> 0`; 50 000..1 999 999 | `50000 + ((g * 7919) % 1950000)` (границы формулы, расчёт по коду); orphan — `125000` |
| `src.contracts.issue_date` | 2024-01-01..2026-06-18 | `DATE '2024-01-01' + ((g * 7) % 900)` (расчёт по коду); orphan — `2026-08-20` |
| `src.payments.amount` | `> 0`; 100..25 099 | `100 + ((g * 97) % 25000)` (границы формулы, расчёт по коду) |
| `src.payments.payment_date` | 2025-01-01..2026-09-02 | `DATE '2025-01-01' + ((g * 3) % 610)` (расчёт по коду) |
| `src.payments.due_date` | `<= payment_date`; разница ровно 35 дней либо 0 | `payment_date - 35` при `g % 7 = 0` (4285 платежей, расчёт по коду), иначе равна `payment_date` |
| `src.daily_balances.balance_amount`, `dm.loan_daily.balance_amount` | `>= 0` | `GREATEST(0, loan_amount - ((... ) % GREATEST(loan_amount::int, 1)))` |
| `src.abs_balances.balance_amount` | `>= 0` | равно `daily_balances` за 2026-08-31 плюс `250` при `contract_id % 113 = 0` |
| `src.daily_balances.overdue_days`, `dm.loan_daily.overdue_days` | `>= 0`; значения `0`, `12`, `35`, `65`, `120` | `% 17` → `120`, `% 11` → `65`, `% 7` → `35`, `% 5` → `12`, иначе `0` (проверка `CASE` идёт сверху вниз) |
| `src.daily_balances.overdue_amount`, `dm.loan_daily.overdue_amount` | `>= 0` | `round(loan_amount * доля, 2)`: 25% (`% 17`), 15% (`% 11`), 10% (`% 7`), 3% (`% 5`), иначе `0` |
| `overdue_amount <= balance_amount` | не гарантируется | TODO: правило не очевидно по генерации (`overdue_amount` — доля `loan_amount`, а `balance_amount` может быть меньше); проверить запросом и зафиксировать результат |
| `src.daily_balances.interest_rate`, `dm.loan_daily.interest_rate` | 10.0000..19.9900 (%) | `round(10 + (loan_amount % 1000) / 100, 4)` (расчёт по коду) |
| `src.gl_balances.balance_amount` | отличается от `daily_balances` на `+250` / `−500` / `+300` | `+250` при `% 113 = 0`, `−500` при `% 197 = 0`, `+300` при `% 241 = 0`; TODO: неотрицательность не гарантируется при `−500` — проверить запросом |
| `src.daily_balances.balance_date` | `2026-08-30`, `2026-08-31` | `(VALUES (date '2026-08-30'), (date '2026-08-31'))` × `src.contracts` |
| `src.abs_balances.balance_date`, `src.gl_balances.gl_date` | `2026-08-31` | константа в `INSERT` |
| `dm.loan_daily.report_date` | `2026-08-31` | `balance_date AS report_date`, фильтр `balance_date = DATE '2026-08-31'` |
| `dds.dim_client.valid_to >= valid_from` | да, во всех строках | историческая: 2024-01-01..2026-05-31; текущие: 2024-01-01..9999-12-31 и 2026-06-01..9999-12-31 |
| `dds.dim_client.is_current` | `is_current = (valid_to = DATE '9999-12-31')` | по генерации выполняется; для `client_id % 10 = 0` одна текущая и одна закрытая версия |
| `dds.dim_contract.valid_from` / `valid_to` / `is_current` | 2024-01-01 / 9999-12-31 / `true` | одна версия на договор, включая orphan 900001 |
| `src.clients.birth_date` | не в будущем | `DATE '1965-01-01' + ((g * 17) % 15000)` (сдвиг до ~41 года) |
| `src.products.base_rate` | 8.000..12.950 | `round(8 + (g % 12) * 0.45, 3)` (расчёт по коду) |

### 3.3. Что проверяется на входе

В этом проекте нет API и прикладной приёмки данных: все таблицы создаются и
заполняются одним скриптом `Bases/01_init_bank_dwh.sql` (`INSERT ... SELECT` /
`generate_series` / `CREATE TABLE AS SELECT`) при инициализации контейнера.
Проверки «на входе» ограничены ограничениями DDL (`PRIMARY KEY`, `NOT NULL`,
типы PostgreSQL), а всё остальное (коды, диапазоны, уникальность зерна,
ссылочная целостность, сверки слоёв) выполняется DQ-запросами после загрузки и
тестами OpenMetadata.

---

## 4. Уникальность, дедупликация и гранулярность

### 4.1. Зерно таблиц

| Таблица | Зерно | Ограничения в DDL | Возможные дубли и контроль |
|---|---|---|---|
| `src.clients` | одна строка = один клиент | `client_id` PK | Дубли `client_id` запрещены PK |
| `src.products`, `src.branches` | одна строка = один продукт / филиал | `product_id` / `branch_id` PK | Дубли запрещены PK |
| `src.contracts` | одна строка = один договор | `contract_id` PK; `contract_number` не `UNIQUE` | `contract_number` контролируется SQL (дублей быть не должно) |
| `src.contract_versions` | одна строка = договор × версия | PK/уникальности нет | Несколько версий на договор — штатно: 2 версии при `contract_id % 4 = 0` (1250 договоров), всего 6250 строк (расчёт по коду; orphan 900001 отсутствует — версии сгенерированы до его вставки); дедупликация — задача 12 (`version_date`, затем `load_date`) |
| `src.payments` | одна строка = один платёж | `payment_id` PK | `contract_id + payment_date` не уникальны по смыслу; дубли `payment_id` запрещены PK |
| `src.daily_balances` | одна строка = договор × отчётная дата | PK/уникальности нет | 2 даты × 5000 договоров = 10 000 строк, 10 000 уникальных пар `(balance_date, contract_id)` (расчёт по коду); дубли пар — задача 18 |
| `src.abs_balances` | одна строка = договор × отчётная дата | PK/уникальности нет | 5000 строк на 2026-08-31; дубли `(balance_date, contract_id)` контролируются SQL |
| `src.collections` | одна строка = договор (снимок на 2026-08-31) | PK/уникальности нет | 1551 строка; дубли `contract_id` контролируются SQL |
| `src.gl_balances` | одна строка = договор × дата × счёт ГК | PK/уникальности нет | 5000 строк на 2026-08-31; дубли `(gl_date, contract_id, gl_account)` контролируются SQL |
| `dds.dim_client` | одна строка = клиент × версия SCD2 | `customer_sk` PK; `customer_bk`/`is_current` не `UNIQUE` | 1000 клиентов → 1100 строк: 1000 текущих + 100 исторических (у `client_id % 10 = 0` две версии, расчёт по коду); правило: одна `is_current = true` версия на `customer_bk` — SQL-контроль (задачи 23–24) |
| `dds.dim_product`, `dds.dim_branch` | копия справочника | `product_id` / `branch_id` PK | 20 / 12 строк |
| `dds.dim_contract` | одна строка = договор (одна версия) | `contract_sk` PK; `contract_id` не `UNIQUE` | 5001 строка; `contract_sk = contract_id`; SCD2-история не генерируется — одна версия `2024-01-01..9999-12-31`, `is_current = true` |
| `dm.loan_daily` | одна строка = договор × отчётная дата (`report_date + contract_id`) | PK/UNIQUE/NOT NULL нет (`CREATE TABLE AS SELECT`) | Дубли по построению: 9 лишних строк с `contract_id % 503 = 0` (503..4527, расчёт по коду); контроль — задача 17, тест `loan_daily_vs_abs_reconciliation` |

### 4.2. Дефекты уникальности витрины

`dm.loan_daily` строится из `src.daily_balances` за 2026-08-31 (`JOIN src.contracts`),
затем двумя намеренными шагами меняется:

1. `DELETE FROM dm.loan_daily WHERE contract_id % 257 = 0` — удалено 19 строк
   (257 × 19 = 4883 ≤ 5000, расчёт по коду).
2. `INSERT INTO dm.loan_daily SELECT * FROM dm.loan_daily WHERE contract_id % 503 = 0`
   — добавлено 9 дублей (503 × 9 = 4527, расчёт по коду).

Итог: 4990 строк, 4981 уникальный `contract_id`, 9 `contract_id` с двумя строками
(расчёт по коду генерации; проверить запросами из раздела 9). В DDL нет ни
`PRIMARY KEY`, ни `UNIQUE`, поэтому дедупликация/контроль — только SQL и тест
OpenMetadata.

---

## 5. Отчётные даты, актуальность и SCD2

### 5.1. Отчётные даты и срезы

| Объект | Отчётные даты | Объём |
|---|---|---|
| `src.daily_balances` | 2026-08-30, 2026-08-31 | 2 × 5000 = 10 000 строк |
| `src.abs_balances` | 2026-08-31 | 5000 строк |
| `src.gl_balances` | 2026-08-31 | 5000 строк |
| `src.collections` | снимок на 2026-08-31 (колонки даты нет, есть `updated_at`) | 1551 строка |
| `dm.loan_daily` | только 2026-08-31 (`report_date = balance_date`) | 4990 строк после дефектов |
| `src.payments` | `payment_date` 2025-01-01..2026-09-02 (исторический диапазон, расчёт по коду) | 30 000 платежей |
| `src.contracts` | `issue_date` 2024-01-01..2026-06-18 (расчёт по коду); orphan — 2026-08-20 | 5001 строка |

- Витрина `dm.loan_daily` покрывает только 2026-08-31; срез 2026-08-30 в витрину не
  попадает. Сверка «витрина ↔ источник» корректна только на дату 2026-08-31.
- Соглашение по датам: `report_date` витрины = `balance_date` в
  `src.daily_balances` / `src.abs_balances`.
- Свежесть/устаревание и `retention` в демонстрационной базе не реализованы: TTL,
  purge, архивации и фоновых удалений нет; данные статичны и полностью задаются
  `Bases/01_init_bank_dwh.sql` (см. [DATA_GOVERNANCE.md](DATA_GOVERNANCE.md)).

### 5.2. SCD2 в `dds.dim_client`

| Версия | Условие | `valid_from` | `valid_to` | `is_current` | Особенности |
|---|---|---|---|---|---|
| Историческая | `client_id % 10 = 0` (100 клиентов) | 2024-01-01 | 2026-05-31 | `false` | `full_name` + `' Old'`; `region_code` R01..R08 |
| Текущая (обычные) | `client_id % 10 <> 0` (900 клиентов) | 2024-01-01 | 9999-12-31 | `true` | — |
| Текущая (с историей) | `client_id % 10 = 0` (100 клиентов) | 2026-06-01 | 9999-12-31 | `true` | `full_name` + `' New'`; `region_code = 'R99'` |

- Даты не пересекаются и не имеют разрывов: 2026-05-31 → 2026-06-01.
- As-of запросы: задача 23 (состояние клиента на 2026-05-31),
  задача 24 (только текущие версии), задача 25 (историческая версия в JOIN).
  Для as-of использовать `valid_from <= d AND d <= valid_to` (либо `is_current`
  для текущего среза).
- `dds.dim_contract` объявлена с SCD2-колонками, но история не генерируется:
  5001 строка, одна версия на договор, включая orphan 900001.

---

## 6. Ссылочная целостность, orphan-записи

`FOREIGN KEY` в `Bases/01_init_bank_dwh.sql` не объявлены намеренно (см.
`Bases/ER_DIAGRAM.md`): связи ниже — логические, и в данных есть демонстрационная
orphan-запись.

| Дочерняя таблица | Колонка | Родительская таблица | FK в DDL | Ожидаемое нарушение |
|---|---|---|---|---|
| `src.contracts` | `client_id` | `src.clients.client_id` | нет | **1** — `contract_id = 900001`, `client_id = 999999` |
| `src.contracts` | `product_id` | `src.products.product_id` | нет | 0 |
| `src.contracts` | `branch_id` | `src.branches.branch_id` | нет | 0 |
| `src.contract_versions` | `contract_id` | `src.contracts.contract_id` | нет | 0 (6250 строк по договорам 1..5000; orphan 900001 отсутствует — сгенерирован до вставки orphan) |
| `src.payments` | `contract_id` | `src.contracts.contract_id` | нет | 0 (`contract_id` 1..5000) |
| `src.daily_balances` | `contract_id` | `src.contracts.contract_id` | нет | 0 (orphan не попадает: вставлен после генерации) |
| `src.abs_balances` | `contract_id` | `src.contracts.contract_id` | нет | 0 |
| `src.collections` | `contract_id` | `src.contracts.contract_id` | нет | 0 |
| `src.gl_balances` | `contract_id` | `src.contracts.contract_id` | нет | 0 |
| `dds.dim_client` | `source_client_id` | `src.clients.client_id` | нет | 0 |
| `dds.dim_product` | `product_id` | `src.products.product_id` | нет | 0 (копия) |
| `dds.dim_branch` | `branch_id` | `src.branches.branch_id` | нет | 0 (копия) |
| `dds.dim_contract` | `contract_id` | `src.contracts.contract_id` | нет | 0 (включает 900001) |
| `dds.dim_contract` | `client_id` | `src.clients.client_id` | нет | **1** — orphan 900001 (`client_id = 999999`) проброшен в DDS |
| `dm.loan_daily` | `contract_id` | `src.contracts.contract_id` | нет | 0 (строится из `daily_balances` 1..5000) |
| `dm.loan_daily` | `client_id`, `product_id`, `branch_id` | `src.clients`, `src.products`, `src.branches` | нет | 0 (берутся из существующего договора) |

Правила DQ:

- 0 orphan-записей по всем логическим связям, **кроме** намеренной записи
  `src.contracts.contract_id = 900001` (и её отражения в `dds.dim_contract`;
  в `src.contract_versions` версии orphan нет — она сгенерирована до вставки
  orphan); ожидаемое число нарушений — 1 строка договора в `src.contracts` и 1 в
  `dds.dim_contract` по полю `client_id`.
- Проверка orphan — задачи 16 и 20 (`Bases/02_tasks.md`); без FK это
  `LEFT JOIN ... WHERE parent.id IS NULL` или `NOT EXISTS`.

---

## 7. Правила по слоям и сверки

> Реестр требований «требование → правило → тест → инцидент» —
> [DQ_REGISTRY.md](DQ_REGISTRY.md); формальный контракт витрины —
> [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml); действия при
> FAIL/инциденте — [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

### 7.1. Правила переходов `src` → `dds` → `dm`

| Переход | Правило | Ожидаемая проверка |
|---|---|---|
| `src.products` → `dds.dim_product` | Полная копия справочника без потерь и дублей | 20 строк, 20 уникальных `product_id`; расхождений по `product_name`, `product_group`, `currency_code`, `base_rate` нет |
| `src.branches` → `dds.dim_branch` | Полная копия справочника | 12 строк, 12 уникальных `branch_id` |
| `src.clients` → `dds.dim_client` | SCD2: на каждого клиента ровно одна текущая версия; у `client_id % 10 = 0` — историческая версия `2024-01-01..2026-05-31` и текущая `2026-06-01..9999-12-31` | 1000 `customer_bk`, 1100 строк, 1000 `is_current = true`, 100 исторических; `valid_to >= valid_from`; нет пересечений периодов; `is_current = (valid_to = DATE '9999-12-31')` |
| `src.contracts` → `dds.dim_contract` | Одна версия на договор; переносятся все договоры, включая orphan 900001 | 5001 строка, `contract_sk = contract_id` уникален; `valid_from = 2024-01-01`, `valid_to = 9999-12-31`, `is_current = true`; orphan `client_id = 999999` остаётся в DDS |
| `src.daily_balances` + `src.contracts` → `dm.loan_daily` | Витрина должна быть равна срезу `src.daily_balances` за 2026-08-31, соединённому с `src.contracts`: `b.balance_date AS report_date`, `b.contract_id`, `c.client_id`, `c.product_id`, `c.branch_id`, `b.balance_amount`, `b.overdue_days`, `b.overdue_amount`, `b.interest_rate` (задача 19, «Сверка агрегатов») | До дефектов — 5000 строк и 5000 уникальных `contract_id`. После `DELETE % 257` и `INSERT % 503`: 4990 строк, 4981 уникальный `contract_id`, 9 дублей (расчёт по коду; проверить запросом) |
| `dm.loan_daily` ↔ `src.abs_balances` | Остаток на 2026-08-31 в витрине должен совпадать с ABS | 0 расхождений ожидаемо; фактически расхождения есть (демонстрационный дефект) |
| `dm.loan_daily` ↔ `src.abs_balances` ↔ `src.gl_balances` | Трёхсторонняя сверка на 2026-08-31: ABS = mart = GL | 0 расхождений ожидаемо; фактически есть (задача 31) |

> Витрина `dm.loan_daily` в тренажёре строится напрямую из `src`, минуя `dds`
> (`ER_DIAGRAM.md`, раздел о нюансах архитектуры). Это демонстрационное упрощение, а не
> правило «правильного» DWH; для сверки слоёв учитывайте это.

### 7.2. Намеренные дефекты и какие правила их ловят

| Дефект | Правило в коде | Ожидаемый эффект | Какое DQ-правило/тест ловит | Задача `Bases/02_tasks.md` |
|---|---|---|---|---|
| Orphan-договор | После генерации: `INSERT INTO src.contracts VALUES (900001, 'CR-2026-900001', 999999, 1, 1, '2026-08-20', 'active', 125000, 'RUB', ...)` | 1 договор без клиента (`client_id = 999999`); в `dds.dim_contract` тоже 1 orphan; в `daily_balances`, `abs_balances`, `gl_balances`, `collections`, `contract_versions`, `dm.loan_daily` его нет | Orphan-check `src.contracts` → `src.clients`; ожидаемо 1 строка | 16, 20 |
| Пропущенные строки витрины | `DELETE FROM dm.loan_daily WHERE contract_id % 257 = 0` | Удалено 19 строк (257..4883, расчёт по коду); анти-join находит 19 договоров, которые есть в `daily_balances`/ABS, но отсутствуют в mart | Anti-join «контракты vs mart», сверка с ABS, сверка агрегатов | 14, 18, 19, 20 |
| Дубли витрины | `INSERT INTO dm.loan_daily SELECT * FROM dm.loan_daily WHERE contract_id % 503 = 0` | +9 строк дублей (503..4527); 4990 строк, 4981 уникальный `contract_id` (расчёт по коду) | Дубли по зерну `report_date + contract_id` (задача 17); кастомный SQL-тест OpenMetadata | 17 |
| Расхождение ABS vs `daily_balances` | `src.abs_balances.balance_amount = daily_balances.balance_amount + CASE WHEN contract_id % 113 = 0 THEN 250 ELSE 0 END` | 44 договора с разницей +250 на 2026-08-31 (113 × 44 = 4972, расчёт по коду) | FULL JOIN ABS ↔ mart (задача 15); сверка с ABS; сверка агрегатов | 15, 19, 31 |
| Расхождения GL | `gl_balances = daily_balances + 250 при % 113 = 0 − 500 при % 197 = 0 + 300 при % 241 = 0`; `gl_account` 30102 при `overdue_days > 0`, иначе 30101 | GL отличается от `daily_balances` у 89 договоров (44 + 25 + 20, пересечений нет, расчёт по коду); GL vs ABS — у 45 договоров (`% 197`: 25, `% 241`: 20) | Трёхсторонняя сверка GL/ABS/mart | 31 |
| Неполное покрытие взыскания | `src.collections` только для `overdue_days > 0` и `contract_id % 4 <> 0` на 2026-08-31 | 1551 строка; у части просроченных договоров записи нет (≈25% — демонстрационный сценарий для LEFT JOIN) | Полнота связей `collections` ↔ `contracts`; LEFT JOIN-задача | 32 |
| Несколько версий договора | `src.contract_versions`: `generate_series(1, CASE WHEN contract_id % 4 = 0 THEN 2 ELSE 1 END)`; у второй версии статус `active` → `closed`, `loan_amount + 1000`, более поздние `version_date`/`load_date` | 1250 договоров с двумя версиями, всего 6250 строк (расчёт по коду) | Дедупликация по `version_date`, затем `load_date` | 12 |
| SCD2-версии клиентов | Для `client_id % 10 = 0` две версии `dds.dim_client`: историческая (`full_name + ' Old'`, `region_code` R01..R08, `valid_to = 2026-05-31`) и текущая (`full_name + ' New'`, `region_code = 'R99'`, `valid_from = 2026-06-01`) | 1100 строк на 1000 клиентов; 100 исторических версий, 1000 текущих | Одна `is_current = true` на `customer_bk`; as-of на 2026-05-31 | 23, 24, 25 |
| Гранулярность `daily_balances` | Одна строка на договор × дату; две даты × 5000 договоров | 10 000 строк, 10 000 уникальных пар `(balance_date, contract_id)` (расчёт по коду) | Проверка уникальности зерна `GROUP BY ... HAVING COUNT(*) > 1` | 18 |
| Витрина только на одну дату | `WHERE b.balance_date = DATE '2026-08-31'` | 2026-08-30 в `dm.loan_daily` отсутствует | Сверка покрытия дат витрины и источника | — |

---

## 8. Метрики качества и контроль

Для демонстрационной базы часть правил **намеренно не выполняется**: целевое
значение «0 нарушений» для них недостижимо без правки генерации, и это
демонстрационный дефект. В таблице это отмечено явно.

| Метрика DQ | Формула / правило | Целевое значение | Фактическое ожидаемое (расчёт по коду) | Как проверяется |
|---|---|---|---|---|
| Объёмы таблиц | `COUNT(*)` по каждой таблице | Совпадает с эталоном генерации | `clients` 1000, `products` 20, `branches` 12, `contracts` 5001, `contract_versions` 6250, `payments` 30 000, `daily_balances` 10 000, `abs_balances` 5000, `collections` 1551, `gl_balances` 5000, `dim_client` 1100, `dim_contract` 5001, `dm.loan_daily` 4990 | SQL `COUNT(*)`; `loan_daily_row_count_min_1` проверяет только `>= 1` |
| Полнота обязательных полей | 0 NULL в `NOT NULL`-колонках; для `dm.loan_daily` — 0 NULL в `report_date` и ключевых колонках | 100% / 0 NULL | 0 NULL (по генерации); тест `loan_daily_report_date_not_null` | SQL `IS NULL`; `columnValuesToBeNotNull` |
| Валидность кодов | 0 строк с кодом вне справочника (статусы, сегменты, группы, gl_account, результат контакта, `customer_bk`) | 0 нарушений | 0 | SQL `NOT IN` / `!~ '^C-[0-9]{5}$'` |
| Неотрицательные суммы | `balance_amount >= 0`, `loan_amount > 0`, `payments.amount > 0`, `overdue_amount >= 0` | 0 нарушений | 0 (по `GREATEST(0, ...)` и генерации) | SQL; `loan_daily_balance_amount_non_negative` (`columnValuesToBeBetween`, min 0) |
| Уникальность зерна `src.daily_balances` | 0 дублей `(balance_date, contract_id)` | 0 | 0 | SQL `GROUP BY ... HAVING COUNT(*) > 1` (задача 18) |
| Уникальность зерна `dm.loan_daily` | 0 дублей `(report_date, contract_id)` | 0 | **9** лишних строк (9 `contract_id` по 2 строки) — демонстрационный дефект, ожидаемо > 0 | SQL; `loan_daily_vs_abs_reconciliation` |
| Orphan-записи | 0 договоров без клиента/продукта/филиала; 0 фактов без договора | 0 | **1** договор `900001` — демонстрационный дефект, ожидаемо > 0 | SQL orphan-check (задачи 16, 20) |
| Сверка «mart = срез daily_balances 2026-08-31 JOIN contracts» | 0 расхождений, 0 пропущенных, 0 лишних | 0 | **19** пропущенных договоров (`% 257`), 0 лишних `contract_id`, 9 дублей, разница суммы | FULL OUTER JOIN / anti-join; задача 19 |
| Сверка ABS vs mart | 0 расхождений по `balance_amount` | 0 | **44** договора с разницей +250 (`% 113`) + пропуски/дубли mart — демонстрационный дефект, ожидаемо > 0 | FULL OUTER JOIN; `loan_daily_vs_abs_reconciliation` |
| Трёхсторонняя сверка GL / ABS / mart | 0 расхождений на 2026-08-31 | 0 | **> 0** (демонстрационный дефект: GL vs ABS — 45 договоров; GL vs mart — 89; ABS vs mart — 44 + пропуски/дубли) | FULL OUTER JOIN; задача 31 |
| SCD2: одна текущая версия на `customer_bk` | 0 `customer_bk` с `COUNT(*) > 1` при `is_current = true` | 0 | 0 (1000 `customer_bk` = 1000 текущих строк) | SQL (задача 24) |
| SCD2: непротиворечивость дат | `valid_to >= valid_from`; `is_current = (valid_to = DATE '9999-12-31')`; 0 пересечений периодов | 0 | 0 | SQL |
| Агрегатная сверка суммы (задача 19) | `SUM(balance_amount)` ABS = mart на 2026-08-31 | Равны | **Не равны** — демонстрационный дефект, ожидаемо > 0 | SQL `SUM` |

---

## 9. Примеры SQL-проверок (PostgreSQL)

> Готовый исполняемый набор проверок ниже сведён в один отчёт:
> [Bases/05_dq_checks.sql](../Bases/05_dq_checks.sql) (колонки
> `check_category, check_name, violations, expected, status`; `status`
> сравнивает `violations` с точным `expected`: `OK` / `KNOWN_DEFECT` /
> `UNEXPECTED`). Требования и привязка к тестам —
> [DQ_REGISTRY.md](DQ_REGISTRY.md), контракт —
> [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml), инциденты —
> [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

Запросы — шаблоны контроля для PostgreSQL 15. Во всех примерах:

- **0 строк / 0 нарушений** — правило выполнено (норма);
- **> 0** — есть нарушение; для демонстрационных дефектов `bank_dwh_training` это
  ожидаемый результат (см. раздел 7.2).

Числа «ожидаемо» — расчёт по коду генерации, при первом запуске сверить с
фактическим результатом.

> Защита от пустых таблиц: в `Bases/05_dq_checks.sql` добавлены проверки
> `abs_balances.not_empty`, `daily_balances.not_empty`, `dm.loan_daily.not_empty`
> (expected 0), а кастомный SQL-тест сверки возвращает нарушение `ABS пуст`,
> если `src.abs_balances` пуст — пустой эталон не даёт ложный PASS.

```sql
-- 1. Полнота: NULL в ключевых полях витрины (формально nullable из-за CREATE TABLE AS).
-- Ловит пропуски обязательных значений. 0 строк = норма; >0 = нарушение полноты.
SELECT report_date, contract_id, client_id, product_id, branch_id, balance_amount
FROM dm.loan_daily
WHERE report_date IS NULL
   OR contract_id IS NULL
   OR client_id IS NULL
   OR product_id IS NULL
   OR branch_id IS NULL
   OR balance_amount IS NULL;

-- 2. Валидность кодов: значения вне справочников (CHECK в DDL нет).
-- 0 строк по всем проверкам = норма; >0 = недопустимый код.
SELECT 'contracts.status' AS check_name, COUNT(*) AS violations
FROM src.contracts
WHERE status NOT IN ('active', 'closed', 'defaulted')
UNION ALL
SELECT 'payments.payment_status', COUNT(*)
FROM src.payments
WHERE payment_status NOT IN ('processed', 'pending', 'reversed')
UNION ALL
SELECT 'collections.stage', COUNT(*)
FROM src.collections
WHERE stage NOT IN ('soft', 'hard', 'legal')
UNION ALL
SELECT 'collections.contact_result', COUNT(*)
FROM src.collections
WHERE contact_result NOT IN ('promise_to_pay', 'partial_payment', 'refused', 'no_contact', 'in_progress')
UNION ALL
SELECT 'gl_balances.gl_account', COUNT(*)
FROM src.gl_balances
WHERE gl_account NOT IN ('30101', '30102')
UNION ALL
SELECT 'clients.source_system', COUNT(*)
FROM src.clients
WHERE source_system NOT IN ('CRM', 'ABS', 'LOAN')
UNION ALL
SELECT 'clients.segment', COUNT(*)
FROM src.clients
WHERE segment NOT IN ('RETAIL', 'MASS', 'AFFLUENT', 'SME')
UNION ALL
SELECT 'products.product_group', COUNT(*)
FROM src.products
WHERE product_group NOT IN ('MORTGAGE', 'CONSUMER', 'CARD', 'SME_LOAN')
UNION ALL
SELECT 'contracts.currency_code', COUNT(*)
FROM src.contracts
WHERE currency_code NOT IN ('RUB', 'USD')
UNION ALL
SELECT 'dim_client.customer_bk', COUNT(*)
FROM dds.dim_client
WHERE customer_bk !~ '^C-[0-9]{5}$';

-- 3. Неотрицательные суммы и корректные диапазоны.
-- 0 строк = норма; >0 = демонстрационный дефект/ошибка генерации.
SELECT 'daily_balances.balance_amount' AS check_name, COUNT(*) AS violations
FROM src.daily_balances WHERE balance_amount < 0
UNION ALL
SELECT 'abs_balances.balance_amount', COUNT(*)
FROM src.abs_balances WHERE balance_amount < 0
UNION ALL
SELECT 'loan_daily.balance_amount', COUNT(*)
FROM dm.loan_daily WHERE balance_amount < 0
UNION ALL
SELECT 'contracts.loan_amount', COUNT(*)
FROM src.contracts WHERE loan_amount <= 0
UNION ALL
SELECT 'payments.amount', COUNT(*)
FROM src.payments WHERE amount <= 0
UNION ALL
SELECT 'daily_balances.overdue', COUNT(*)
FROM src.daily_balances
WHERE overdue_days < 0 OR overdue_amount < 0
UNION ALL
SELECT 'loan_daily.overdue', COUNT(*)
FROM dm.loan_daily
WHERE overdue_days < 0 OR overdue_amount < 0
UNION ALL
SELECT 'daily_balances.interest_rate', COUNT(*)
FROM src.daily_balances
WHERE interest_rate < 10 OR interest_rate > 20;

-- 4. Дубли по зерну таблиц-источников (PK/UNIQUE в DDL нет).
-- 0 строк = норма; >0 = нарушение гранулярности (задача 18).
SELECT balance_date, contract_id, COUNT(*) AS rows_cnt
FROM src.daily_balances
GROUP BY balance_date, contract_id
HAVING COUNT(*) > 1;

SELECT balance_date, contract_id, COUNT(*) AS rows_cnt
FROM src.abs_balances
GROUP BY balance_date, contract_id
HAVING COUNT(*) > 1;

SELECT contract_id, COUNT(*) AS rows_cnt
FROM src.collections
GROUP BY contract_id
HAVING COUNT(*) > 1;

SELECT gl_date, contract_id, gl_account, COUNT(*) AS rows_cnt
FROM src.gl_balances
GROUP BY gl_date, contract_id, gl_account
HAVING COUNT(*) > 1;

-- 5. Orphan-записи по логическим связям (FK в DDL нет намеренно).
-- Ожидаемо: contracts.client_id = 1 (900001); dim_contract.client_id = 1 (900001);
-- остальные — 0. 0 = норма; >0 = демонстрационный дефект (задачи 16, 20).
SELECT 'contracts.client_id' AS relation_name, COUNT(*) AS orphans
FROM src.contracts c
LEFT JOIN src.clients cl ON cl.client_id = c.client_id
WHERE cl.client_id IS NULL
UNION ALL
SELECT 'contracts.product_id', COUNT(*)
FROM src.contracts c
LEFT JOIN src.products p ON p.product_id = c.product_id
WHERE p.product_id IS NULL
UNION ALL
SELECT 'contracts.branch_id', COUNT(*)
FROM src.contracts c
LEFT JOIN src.branches b ON b.branch_id = c.branch_id
WHERE b.branch_id IS NULL
UNION ALL
SELECT 'payments.contract_id', COUNT(*)
FROM src.payments p
LEFT JOIN src.contracts c ON c.contract_id = p.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'daily_balances.contract_id', COUNT(*)
FROM src.daily_balances d
LEFT JOIN src.contracts c ON c.contract_id = d.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'abs_balances.contract_id', COUNT(*)
FROM src.abs_balances a
LEFT JOIN src.contracts c ON c.contract_id = a.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'collections.contract_id', COUNT(*)
FROM src.collections cl
LEFT JOIN src.contracts c ON c.contract_id = cl.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'gl_balances.contract_id', COUNT(*)
FROM src.gl_balances g
LEFT JOIN src.contracts c ON c.contract_id = g.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'contract_versions.contract_id', COUNT(*)
FROM src.contract_versions v
LEFT JOIN src.contracts c ON c.contract_id = v.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'dim_client.source_client_id', COUNT(*)
FROM dds.dim_client dc
LEFT JOIN src.clients cl ON cl.client_id = dc.source_client_id
WHERE cl.client_id IS NULL
UNION ALL
SELECT 'dim_contract.contract_id', COUNT(*)
FROM dds.dim_contract dc
LEFT JOIN src.contracts c ON c.contract_id = dc.contract_id
WHERE c.contract_id IS NULL
UNION ALL
SELECT 'dim_contract.client_id', COUNT(*)
FROM dds.dim_contract dc
LEFT JOIN src.clients cl ON cl.client_id = dc.client_id
WHERE cl.client_id IS NULL;

-- 6. Сверка dm.loan_daily с эталоном src.abs_balances (FULL OUTER JOIN).
-- Ловит пропуски в витрине, лишние договоры, дубли (rows_cnt <> 1) и расхождение суммы.
-- 0 строк = норма; >0 = демонстрационный дефект (ожидаемо: пропуски %257, дубли %503, ABS +250 %113).
WITH mart AS (
    SELECT contract_id,
           COUNT(*)            AS rows_cnt,
           MAX(balance_amount) AS mart_amount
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
       m.rows_cnt,
       m.mart_amount,
       a.abs_amount,
       COALESCE(m.mart_amount, 0) - COALESCE(a.abs_amount, 0) AS delta
FROM mart m
FULL OUTER JOIN abs a ON a.contract_id = m.contract_id
WHERE m.contract_id IS NULL            -- есть в ABS, нет в витрине
   OR a.contract_id IS NULL            -- есть в витрине, нет в ABS
   OR m.rows_cnt <> 1                  -- дубль в витрине
   OR m.mart_amount <> a.abs_amount     -- расхождение суммы
ORDER BY contract_id;

-- 7. Сверка витрины со срезом src.daily_balances за 2026-08-31 (anti-join).
-- missing_in_mart: есть в daily_balances, нет в mart — ожидаемо 19 (демонстрационный дефект);
-- extra_in_mart: есть в mart, нет в daily_balances — ожидаемо 0.
SELECT 'missing_in_mart' AS kind, COUNT(*) AS contracts
FROM src.daily_balances d
WHERE d.balance_date = DATE '2026-08-31'
  AND NOT EXISTS (
      SELECT 1 FROM dm.loan_daily m
      WHERE m.report_date = DATE '2026-08-31'
        AND m.contract_id = d.contract_id
  )
UNION ALL
SELECT 'extra_in_mart', COUNT(DISTINCT m.contract_id)
FROM dm.loan_daily m
WHERE m.report_date = DATE '2026-08-31'
  AND NOT EXISTS (
      SELECT 1 FROM src.daily_balances d
      WHERE d.balance_date = DATE '2026-08-31'
        AND d.contract_id = m.contract_id
  );

-- 8. Дубли в витрине по зерну report_date + contract_id.
-- 0 строк = норма; >0 = демонстрационный дефект (задача 17; ожидаемо 9 contract_id).
SELECT contract_id, COUNT(*) AS rows_cnt
FROM dm.loan_daily
WHERE report_date = DATE '2026-08-31'
GROUP BY contract_id
HAVING COUNT(*) > 1
ORDER BY contract_id;

-- 9. SCD2: две и более текущих (is_current = true) версии на один customer_bk.
-- 0 строк = норма; >0 = нарушение SCD2 (задачи 23, 24).
SELECT customer_bk, COUNT(*) AS current_versions
FROM dds.dim_client
WHERE is_current
GROUP BY customer_bk
HAVING COUNT(*) > 1
ORDER BY customer_bk;

-- 10. Расхождение src.abs_balances vs src.daily_balances на 2026-08-31.
-- 0 строк = норма; >0 = демонстрационный дефект (ожидаемо 44 договора, delta = +250).
SELECT d.contract_id,
       d.balance_amount AS daily_amount,
       a.balance_amount AS abs_amount,
       a.balance_amount - d.balance_amount AS delta
FROM src.daily_balances d
JOIN src.abs_balances a
  ON a.contract_id = d.contract_id
 AND a.balance_date = DATE '2026-08-31'
WHERE d.balance_date = DATE '2026-08-31'
  AND a.balance_amount <> d.balance_amount
ORDER BY d.contract_id;

-- 11. Расхождения GL с ABS и daily_balances на 2026-08-31.
-- Ловит проводки GL, не совпадающие с остатками источника/ABS.
-- 0 строк = норма; >0 = демонстрационный дефект (ожидаемо 89 договоров; GL vs ABS — 45).
WITH d AS (
    SELECT contract_id, balance_amount
    FROM src.daily_balances
    WHERE balance_date = DATE '2026-08-31'
),
a AS (
    SELECT contract_id, balance_amount
    FROM src.abs_balances
    WHERE balance_date = DATE '2026-08-31'
),
g AS (
    SELECT contract_id, balance_amount
    FROM src.gl_balances
    WHERE gl_date = DATE '2026-08-31'
)
SELECT g.contract_id,
       d.balance_amount AS daily_amount,
       a.balance_amount AS abs_amount,
       g.balance_amount AS gl_amount,
       g.balance_amount - a.balance_amount AS gl_vs_abs,
       g.balance_amount - d.balance_amount AS gl_vs_daily
FROM g
JOIN d ON d.contract_id = g.contract_id
JOIN a ON a.contract_id = g.contract_id
WHERE g.balance_amount <> a.balance_amount
   OR g.balance_amount <> d.balance_amount
ORDER BY g.contract_id;

-- 12. SCD2: обратный интервал valid_to < valid_from и несоответствие is_current.
-- 0 строк = норма; >0 = нарушение SCD2.
SELECT 'dds.dim_client' AS entity, COUNT(*) AS violations
FROM dds.dim_client
WHERE valid_to < valid_from
   OR is_current <> (valid_to = DATE '9999-12-31')
UNION ALL
SELECT 'dds.dim_contract', COUNT(*)
FROM dds.dim_contract
WHERE valid_to < valid_from
   OR is_current <> (valid_to = DATE '9999-12-31');
```

---

## 10. Связь с тестами OpenMetadata

Тесты лежат в `openmetadata/tests/loan_daily_tests.yaml` (TestSuite для таблицы
`bank_dwh_training.bank_dwh_training.dm.loan_daily`). В них используются
фактические имена колонок схемы (`report_date`, `balance_amount`); в `SPEC.md`
часть колонок названа иначе (`total_amount`), это расхождение отмечено в
`openmetadata/README.md`.

| Правило DQ (разделы 8–9) | Тест OpenMetadata | Тип теста и параметры | Что ловит | Ожидаемый результат на демонстрационном стенде |
|---|---|---|---|---|
| Непустая витрина (минимум 1 строка) | `loan_daily_row_count_min_1` | `tableRowCountToBeBetween`, `minValue = 1` | Полностью пустую таблицу; точное число строк не проверяет | SQL-ожидание PASS: 4990 >= 1; OpenMetadata execution заблокирован executable suite |
| `report_date` без NULL | `loan_daily_report_date_not_null` | `columnValuesToBeNotNull`, `columnName: report_date` | NULL в отчётной дате | SQL-ожидание PASS: NULL нет; OpenMetadata execution заблокирован executable suite |
| `balance_amount >= 0` | `loan_daily_balance_amount_non_negative` | `columnValuesToBeBetween`, `columnName: balance_amount`, `minValue = 0` | Отрицательные остатки | SQL-ожидание PASS: отрицательных нет; OpenMetadata execution заблокирован executable suite |
| Сверка `dm.loan_daily` с `src.abs_balances` на 2026-08-31 | `loan_daily_vs_abs_reconciliation` | `tableCustomSQLQuery`: `strategy = ROWS`, `operator = <=`, `threshold = 0` | Пропущенные в витрине договоры, лишние договоры, дубли (`rows_cnt <> 1`), расхождение `balance_amount` | Фактический статус OpenMetadata: **Failed**; SQL-нарушений 72 (демонстрационные дефекты) |

Кастомный SQL-тест (`loan_daily_vs_abs_reconciliation`) устроен так: запрос
возвращает **нарушения**, тест проходит, если строк не больше порога
(`strategy: ROWS`, `operator: "<="`, `threshold: "0"`). Это та же логика, что
в запросе 6 раздела 9.

> Защита от пустого `src.abs_balances`: в запрос добавлена ветка `UNION ALL`,
> возвращающая строку-нарушение `ABS пуст`, если эталон пуст (иначе сверка
> вернула бы 0 строк и ложный PASS). В `Bases/05_dq_checks.sql` это дополнительно
> контролирует `abs_balances.not_empty`. Ссылки: [DQ_REGISTRY.md](DQ_REGISTRY.md),
> [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml),
> [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md).

Команда запуска тестов из `openmetadata/README.md` (из контейнера
`openmetadata-ingestion`):

```bash
docker compose -f docker-compose.openmetadata.yml exec \
  -e OM_JWT_TOKEN="$OM_JWT_TOKEN" \
  openmetadata-ingestion metadata test -c /tests/loan_daily_tests.yaml
```

> **Статус после запуска Docker 24.12.2026:** SQL-отчёт
> `Bases/05_dq_checks.sql` выполнен и фактические значения совпали с
> ожидаемыми демонстрационными дефектами. Database service
> пересоздан с прямыми credentials, authentication в DQ устранён.
> Кастомная сверка `loan_daily_vs_abs_reconciliation` фактически имеет
> статус `Failed` с демонстрационными нарушениями. Три простых TestCase
> остаются заблокированы отсутствием executable TestSuite.

---

## 11. Ссылки

- [README.md](../README.md) — описание проекта, PostgreSQL, Superset, OpenMetadata.
- [Bases/01_init_bank_dwh.sql](../Bases/01_init_bank_dwh.sql) — DDL и генерация данных (источник истины по именам и правилам).
- [Bases/02_tasks.md](../Bases/02_tasks.md) — задачи тренировки, в т.ч. уровень 3 «DWH / DQ» (16–20) и задача 31.
- [Bases/ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md) — логические связи, отсутствие FK, объёмы таблиц.
- [Bases/04_metadata.sql](../Bases/04_metadata.sql) — комментарии к таблицам и колонкам.
- [openmetadata/README.md](../openmetadata/README.md) — запуск ingestion и DQ-тестов.
- [openmetadata/tests/loan_daily_tests.yaml](../openmetadata/tests/loan_daily_tests.yaml) — тесты `dm.loan_daily`.
- [DATA_GOVERNANCE.md](DATA_GOVERNANCE.md) — управление данными, роли, retention, контракт.
- [GLOSSARY.md](GLOSSARY.md) — глоссарий терминов.
- [DQ_REGISTRY.md](DQ_REGISTRY.md) — реестр DQ-требований: требование → правило → тест → инцидент.
- [INCIDENT_PLAYBOOK.md](INCIDENT_PLAYBOOK.md) — действия при DQ FAIL и инциденте.
- [contracts/dm_loan_daily.yaml](../contracts/dm_loan_daily.yaml) — контракт витрины `dm.loan_daily`.
