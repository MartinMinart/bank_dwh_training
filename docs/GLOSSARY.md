# Словарь терминов — bank_dwh_training

Термины тренировочного банковского DWH: таблицы и колонки `src → dds → dm`, архитектура, SQL, Data Quality, OpenMetadata и инфраструктура. Факты сверены с `Bases/01_init_bank_dwh.sql`, `Bases/ER_DIAGRAM.md`, `Bases/04_metadata.sql`, `README.md` и файлами OpenMetadata. Там, где допустимые значения известны только из генерации данных, это оговорено явно: **ни одного `CHECK` в DDL нет**.

---

## 1. Таблицы и сущности

| Английский | Русский | Зачем / где |
|---|---|---|
| `src.clients` | Клиенты (источник) | 1000 строк, зерно — один клиент. Поля: `client_id`, `source_system` (CRM/ABS/LOAN), `segment`, `region_code`, `updated_at` |
| `src.products` | Продукты (справочник) | 20 строк: `product_name`, `product_group`, `currency_code`, `base_rate` |
| `src.branches` | Филиалы (справочник) | 12 строк: `branch_name` вида `Branch NN`, `region_code` |
| `src.contracts` | Договоры | Основная таблица, зерно — один договор. 5000 сгенерированных строк + намеренная orphan-запись (`contract_id` 900001, `client_id` 999999, которого нет в `src.clients`) |
| `src.contract_versions` | Версии договоров | У части договоров (`contract_id % 4 = 0`) две версии; материал для дедупликации по `version_date`/`load_date` (задача 12) |
| `src.payments` | Платежи | 30000 строк, зерно — один платёж; `payment_date`, `due_date`, `payment_status` |
| `src.daily_balances` | Ежедневные остатки | Две отчётные даты (2026-08-30 и 2026-08-31), зерно — договор × `balance_date` (задача 18), 5000 × 2 строк |
| `src.abs_balances` | Остатки по АБС (ABS) | Эталон сверки на 2026-08-31; намеренное расхождение +250 для `contract_id % 113 = 0` |
| `src.collections` | Взыскание | Только часть просроченных договоров (`contract_id % 4 <> 0`), 1551 строка; стадия, обещания платежа, результат контакта |
| `src.gl_balances` | Главная книга (GL) | Проводки на 2026-08-31, счета 30101/30102; расхождения для трёхсторонней сверки (задача 31) |
| `dds.dim_client` | Измерение «Клиент» (SCD2) | 1000 клиентов, у каждого 10-го — две версии (`valid_from`/`valid_to`/`is_current`), суррогатный ключ `customer_sk` |
| `dds.dim_product` | Измерение «Продукт» | Копия `src.products`: в DDL `CREATE TABLE ... AS TABLE src.products WITH NO DATA`, затем `INSERT` и `ALTER TABLE ... ADD PRIMARY KEY` |
| `dds.dim_branch` | Измерение «Филиал» | Копия `src.branches` по той же схеме, PK `branch_id` |
| `dds.dim_contract` | Измерение «Договор» | `contract_sk` = PK, `contract_id` тоже хранится; в генерации одна версия на договор (`is_current = true`) |
| `dm.loan_daily` | Витрина ежедневных остатков | Создана `CREATE TABLE ... AS SELECT` из `src.daily_balances` (только 2026-08-31) JOIN `src.contracts`, **минуя `dds`**; намеренно удалены строки (`contract_id % 257 = 0`) и продублированы (`contract_id % 503 = 0`) |

## 2. Поля (атрибуты)

| Английский | Русский | Зачем / где |
|---|---|---|
| `contract_id` | Идентификатор договора | PK `src.contracts`; в `dds.dim_contract` и `dm.loan_daily` — обычная колонка (PK там `contract_sk`, у витрины PK нет вовсе); логическая ссылка из `payments`, `daily_balances`, `abs_balances`, `gl_balances`, `collections`, `contract_versions`. FK в БД не объявлен |
| `contract_number` | Номер договора | Формат `CR-2026-NNNNNN`; `UNIQUE` в БД не объявлен |
| `client_id` | Идентификатор клиента | PK `src.clients`; логическая ссылка из `contracts` и `dim_contract`. Может быть orphan (учебный сценарий) |
| `product_id` | Идентификатор продукта | PK `src.products`; ссылка из `contracts`, `dim_contract`, `dm.loan_daily` |
| `branch_id` | Идентификатор филиала | PK `src.branches`; ссылка из `contracts`, `dim_contract`, `dm.loan_daily` |
| `issue_date` | Дата выдачи договора | `date`, от 2024-01-01 со сдвигом по `contract_id`; фильтр «выдан в 2026» (задача 2) |
| `status` | Статус договора | Допустимые значения по генерации: `active`, `closed`, `defaulted` (`g % 10`: 0 → closed, 1 → defaulted, иначе active). **`CHECK` в БД нет** — значения держатся только на генерации `01_init_bank_dwh.sql`. Есть также в `contract_versions` и `dim_contract` |
| `loan_amount` | Сумма выдачи | `numeric(18,2)`, в валюте договора (в `SPEC.md` упоминается как `amount`) |
| `amount` | Сумма платежа | `numeric(18,2)`, только в `src.payments` |
| `currency_code` | Код валюты | `RUB` или `USD` (`g % 5 = 0` → USD) в `products` и `contracts`. `CHECK` нет |
| `updated_at` | Время обновления записи в источнике | `clients`, `contracts`, `collections`; `timestamp NOT NULL` |
| `payment_id` | Идентификатор платежа | PK `src.payments` |
| `payment_date` | Фактическая дата платежа | `date`; по нему «последний платёж» (задача 13) и просроченные обещания (задача 33) |
| `due_date` | Плановая дата платежа | Если `payment_date > due_date`, платёж просрочен (`g % 7 = 0` → `due_date` на 35 дней раньше) |
| `payment_status` | Статус платежа | Допустимые значения по генерации: `processed`, `pending`, `reversed` (`g % 12`: 0 → reversed, 1 → pending, иначе processed). **`CHECK` в БД нет** |
| `balance_date` | Отчётная дата остатка | `daily_balances` и `abs_balances`; значения 2026-08-30 и 2026-08-31 |
| `balance_amount` | Остаток основного долга | `numeric(18,2)`; в `dm.loan_daily` — заглавная измеряемая метрика (в `SPEC.md` упомянута как `total_amount`) |
| `overdue_days` | Дни просрочки (DPD) | `int`; в генерации 0 / 12 / 35 / 65 / 120 по `contract_id % 5 / 7 / 11 / 17` |
| `overdue_amount` | Сумма просроченной задолженности | 0 / 3 % / 10 % / 15 % / 25 % от `loan_amount` по тем же остаткам |
| `interest_rate` | Процентная ставка, % годовых | `numeric(7,4)` в `daily_balances` (и в `dm.loan_daily`); для средневзвешенной ставки (задача 22) |
| `report_date` | Отчётная дата среза | Только `dm.loan_daily`; соответствует `src.abs_balances.balance_date`. NULL запрещён по смыслу, но `NOT NULL` не объявлен (таблица создана CTAS) |
| `stage` | Стадия взыскания | Допустимые значения по генерации: `soft` (0–29 дней), `hard` (30–89), `legal` (90+). **`CHECK` в БД нет** |
| `overdue_days_at_stage` | Дни просрочки на момент фиксации стадии | В генерации равен `overdue_days` из `daily_balances` |
| `promise_to_pay_date` | Обещанная дата платежа (promise to pay) | Может быть NULL, в прошлом (2026-08-20, 2026-08-25 — просрочено) или в будущем (2026-09-10). Задача 33 |
| `promise_amount` | Обещанная сумма платежа | 50 % (`% 13`) или 30 % (`% 17`) от `overdue_amount`, иначе NULL |
| `contact_result` | Результат контакта с клиентом | `promise_to_pay`, `partial_payment`, `refused`, `no_contact`, `in_progress`. `CHECK` нет |
| `gl_date` | Дата проводки в главной книге | `src.gl_balances`, только 2026-08-31 |
| `gl_account` | Счёт главной книги | `30101` — основной долг (`overdue_days = 0`), `30102` — просроченный основной долг (`overdue_days > 0`) |
| `customer_sk` | Суррогатный ключ клиента | PK `dds.dim_client`: `client_id * 10` (+1 / +2 для двух версий каждого 10-го клиента) |
| `customer_bk` | Бизнес-ключ клиента | `C-NNNNN` (`lpad(client_id, 5, '0')`), одинаков для всех версий клиента |
| `source_system` | Система-источник | `CRM`, `ABS`, `LOAN` (`g % 3`) в `src.clients` и `dds.dim_client`. `CHECK` нет |
| `source_client_id` | Идентификатор клиента в источнике | Логическая ссылка на `src.clients.client_id` |
| `valid_from` | Действует с | `dim_client`: 2024-01-01 (первая версия) или 2026-06-01 (вторая); `dim_contract`: 2024-01-01 |
| `valid_to` | Действует по | `9999-12-31` у текущей версии, `2026-05-31` у исторической |
| `is_current` | Признак текущей версии | `boolean NOT NULL`; `true` для актуальной версии SCD2 |
| `segment` | Сегмент клиента | `RETAIL`, `MASS`, `AFFLUENT`, `SME` (`g % 4`). `CHECK` нет |
| `region_code` | Код региона | `R01`–`R08` в `clients` и `branches` (у второй версии клиента — `R99`) |
| `product_group` | Группа продуктов | `MORTGAGE`, `CONSUMER`, `CARD`, `SME_LOAN` (`g % 4`). `CHECK` нет |
| `base_rate` | Базовая ставка продукта | `numeric(6,3)`: `round(8 + (g % 12) * 0.45, 3)` |
| `contract_sk` | Суррогатный ключ договора | PK `dds.dim_contract`; в генерации совпадает с `contract_id` |
| `full_name` | Имя клиента | `Client NNNNN`; у исторической версии добавляется ` Old` / ` New` |
| `version_date`, `load_date` | Дата версии и дата загрузки | `src.contract_versions`; дедупликация: `ROW_NUMBER() OVER (PARTITION BY contract_id ORDER BY version_date DESC, load_date DESC)` |

## 3. Слои и архитектура DWH

| Английский | Русский | Зачем / где |
|---|---|---|
| `src` | Слой источников (staging) | Сырые данные CRM, ABS, кредитной системы, взыскания и главной книги (`COMMENT ON SCHEMA src` в `Bases/04_metadata.sql`) |
| `dds` | Детальный согласованный слой (DDS) | Измерения, включая SCD2 клиентов и договоров |
| `dm` | Слой витрин (Data Marts) | Аналитика и отчётность; сейчас одна витрина `dm.loan_daily` |
| Staging | Промежуточный слой загрузки | В проекте роль staging играет схема `src` |
| DWH | Хранилище данных | Согласованные, историчные данные под отчётность (`dds` + `dm` в этом проекте) |
| Data Mart / витрина | Витрина данных | Таблица под конкретного потребителя; здесь `dm.loan_daily` |
| Grain / зерно | Минимальная гранулярность строки | У `dm.loan_daily` и `src.daily_balances` — договор × отчётная дата; у `src.contracts` — один договор. Проговаривается вслух перед каждым SQL (правило из `README.md`) |
| Fact | Факт | Таблица измеримых событий/показателей; по смыслу витрина `dm.loan_daily` — факт остатков |
| Dimension | Измерение | Контекст факта; здесь `dds.dim_client`, `dds.dim_product`, `dds.dim_branch`, `dds.dim_contract` |
| SCD1 | Медленно меняющееся измерение без истории | Тип 1 — перезапись атрибута без сохранения прошлого; в проекте явно не реализован, `dim_product`/`dim_branch` — простые копии справочников |
| SCD2 | Медленно меняющееся измерение с историей | Тип 2 — новая строка версии с `valid_from`/`valid_to`/`is_current`; реализован в `dds.dim_client` (задачи 23–25) |
| Surrogate Key / суррогатный ключ | Технический ключ измерения | `customer_sk`, `contract_sk` — не из источника, а присвоенный в DDS |
| Business Key / бизнес-ключ | Естественный ключ из предметной области | `client_id`, `contract_id`, `customer_bk`, `contract_number` |
| ETL / ELT | Извлечение, преобразование, загрузка | Как данные попадают в слой; в тренажёре всё делает один скрипт `Bases/01_init_bank_dwh.sql` |
| CDC | Change Data Capture | Захват изменений источника; в проекте не используется, история договоров подана таблицей `src.contract_versions` |
| S2T (Source-to-Target) | Соответствие полей источника и приёмника | Например, `daily_balances.balance_date` → `dm.loan_daily.report_date` |
| Data Lineage | Прослеживаемость данных от источника до витрины | Вкладка Lineage в OpenMetadata; реализовано: `openmetadata/ingestion/dbt_metadata.yaml` (dbt-модели `stg_contracts`, `stg_payments`, `dm_loan_daily`) и `scripts/enrich_metadata.py`; не проверено на Docker (TODO в `openmetadata/README.md`) |
| Data Catalog | Каталог данных и метаданных | Здесь — OpenMetadata (`docker-compose.openmetadata.yml`) |
| Архитектурное упрощение | Витрина строится из `src`, минуя `dds` | `dm.loan_daily` = `src.daily_balances` JOIN `src.contracts`; в реальном проекте витрину строят из `dds` (см. `Bases/ER_DIAGRAM.md`) |

## 4. Ключи и ограничения

| Английский | Русский | Зачем / где |
|---|---|---|
| `PK` (Primary Key) | Первичный ключ | Объявлен у `src.clients`, `src.products`, `src.branches`, `src.contracts`, `src.payments`, `dds.dim_client`, `dds.dim_product`, `dds.dim_branch`, `dds.dim_contract` |
| `FK` (Foreign Key) | Внешний ключ | **Не объявлен нигде** — сделано намеренно, чтобы в базе жили orphan-записи (задача 16) |
| Логический FK (`FK*`) | Связь по смыслу, без констрейнта | Все связи в `Bases/ER_DIAGRAM.md` помечены `FK*`; констрейнт (FK) физически запретил бы orphan-договор 900001 |
| `UNIQUE` | Ограничение уникальности | В DDL не используется: даже `contract_number` не объявлен уникальным |
| `NOT NULL` | Обязательность значения | Есть у всех колонок `src`, кроме `src.clients.birth_date` и nullable-полей `collections` (`promise_to_pay_date`, `promise_amount`); у `dm.loan_daily` не объявлен вообще |
| `CHECK` | Проверка допустимых значений | В DDL нет ни одного `CHECK`; допустимые значения (`status`, `payment_status`, `stage`, `contact_result`, `gl_account`, `currency_code`) заданы только генерацией |
| `CTAS` | Создание таблицы через `CREATE TABLE ... AS SELECT` | Так создана `dm.loan_daily` — поэтому у неё **нет ни PK, ни NOT NULL**, ни ограничений: PostgreSQL не переносит констрейнты из `SELECT` |
| `CREATE TABLE ... AS TABLE ... WITH NO DATA` | Копирование структуры без данных | Так созданы `dds.dim_product` и `dds.dim_branch`; PK добавлен отдельным `ALTER TABLE ... ADD PRIMARY KEY` |
| `INDEX` | Индекс | `idx_contracts_client`, `idx_contracts_issue_date`, `idx_payments_contract_date`, `idx_balances_date_contract`, `idx_mart_contract`, `idx_collections_contract`, `idx_gl_balances_contract` |
| `DROP SCHEMA ... CASCADE` | Пересоздание схем при инициализации | Первые строки `01_init_bank_dwh.sql`; поэтому `down -v` и повторный init дают чистую базу |
| `ANALYZE` | Сбор статистики для планировщика | В конце `01_init_bank_dwh.sql`, перед задачами про `EXPLAIN ANALYZE` |
| `COMMENT ON` | Комментарии к объектам БД | `Bases/04_metadata.sql` — только комментарии, попадают в каталог как Description |

## 5. SQL-термины из задач

| Английский | Русский | Зачем / где |
|---|---|---|
| `JOIN` | Соединение таблиц | Задача 5; правило: перед JOIN проверяй уникальность правой стороны |
| `INNER JOIN` | Внутреннее соединение | Только совпавшие строки; `dm.loan_daily` собран через INNER JOIN, поэтому orphan-договор 900001 в витрину не попал |
| `LEFT JOIN` | Левое внешнее соединение | Сохраняет все строки слева; задача 32 — текущий этап взыскания для всех договоров |
| `RIGHT JOIN` | Правое внешнее соединение | Зеркало LEFT JOIN: сохраняет правую таблицу, порядок таблиц в запросе обратный |
| `FULL JOIN` / `FULL OUTER JOIN` | Полное внешнее соединение | Задача 15 — расхождения `abs_balances` и `loan_daily` с двух сторон; на нём же построен кастомный DQ-тест в `loan_daily_tests.yaml` |
| `ANTI-JOIN` | Анти-соединение (поиск отсутствующих) | Задача 14: договоры, которых нет в витрине; варианты — `LEFT JOIN ... IS NULL`, `NOT EXISTS`, `EXCEPT` |
| `SELF JOIN` | Соединение таблицы с самой собой | Сравнение версий/строк одной таблицы; в проекте применимо к `contract_versions` |
| `CROSS JOIN LATERAL` | Боковое соединение с функцией | `generate_series` в генерации `src.contract_versions` |
| `GROUP BY` | Группировка | Задачи 3, 21; агрегаты до JOIN, чтобы не было фан-аута (задача 28) |
| `HAVING` | Фильтр по агрегату | Задача 4 — филиалы с суммой выдач > 300 млн |
| `CASE` | Условное выражение | Задача 6 — категории просрочки CURRENT / 1_29 / 30_59 / 60_89 / 90+ |
| `CTE` (`WITH`) | Общее табличное выражение | Задача 7; читаемость и повторное использование подзапроса |
| Оконные функции | `ROW_NUMBER`, `RANK`, `LAG`, `LEAD`, `SUM() OVER` | Задачи 8, 9, 10, 11, 30, 35, 36: ранжирование филиалов, предыдущий месяц, накопительный итог, скользящее среднее, дедупликация |
| `TOP-N` | Топ-N на группу | Задача 9 — топ-3 филиала в каждом месяце (оконный `RANK`/`ROW_NUMBER` + фильтр) |
| `ROWS BETWEEN 2 PRECEDING AND CURRENT ROW` | Рамка окна для скользящего среднего | Задача 35 |
| `EXPLAIN ANALYZE` | План запроса с фактическими замерами | Задачи 29, 34: план до/после индекса, `Seq Scan` vs `Index Scan`, неявное приведение типов |
| Гранулярность (grain) | Зерно строки результата | Задача 18 — не более одной строки на `balance_date + contract_id`; контроль в чек-листе `02_tasks.md` |
| Фан-аут (fan-out) | Размножение строк при JOIN | Задача 28: JOIN `src.payments` к `dm.loan_daily` завышает сумму остатков |
| Дедупликация | Удаление дублей | Задача 12 — последняя версия договора из `src.contract_versions` |
| As-of join | Соединение «на дату» | Задача 23/25 — версия SCD2, действовавшая на дату (`valid_from <= d AND valid_to > d` / `is_current`) |
| `NULL` и трёхзначная логика | Неизвестность и логика `TRUE/FALSE/NULL` | `NULL = NULL` не истина; в `WHERE`, `COALESCE`, `IS NULL` — источник ошибок в DQ-запросах |
| `NOT IN` с NULL | Ловушка `NOT IN (подзапрос с NULL)` | Возвращает пустой результат: `x <> NULL` = NULL; безопаснее `NOT EXISTS` или `ANTI-JOIN` |
| `generate_series` | Генератор последовательности | `generate_series(1, 1000)` — генерация `src.clients`, дат и версий в `01_init_bank_dwh.sql` |
| `date '...'` | Литерал типа `date` | `date '2026-08-31'` — отчётная дата в `WHERE ... balance_date = date '2026-08-31'` |
| `::numeric`, `::interval`, `::int` | Приведение типа | В генерации, например `((g % 30) || ' days')::interval`; в задачах — явный каст против неявного (задача 34) |
| `COALESCE` | Первое не-NULL значение | DQ-запросы и сверки: `COALESCE(m.mart_amount, 0) - COALESCE(a.abs_amount, 0)` |

## 6. Data Quality

| Английский | Русский | Зачем / где |
|---|---|---|
| `DQ` (Data Quality) | Качество данных | Суммарное понятие: соответствие данных ожидаемым правилам; задачи 16–20, 28 |
| Data Quality dimension | Измерение качества данных | Группа характеристик: полнота, валидность, уникальность, согласованность, своевременность, точность |
| Completeness | Полнота | Все ли нужные строки/значения есть: пропущенные договоры в `dm.loan_daily` (`contract_id % 257 = 0`), NULL в `report_date` |
| Validity | Валидность | Значение в допустимом домене: `balance_amount >= 0`, `status` из active/closed/defaulted (проверяется только тестом, не БД) |
| Uniqueness | Уникальность | Нет дублей по зерну: дубли в `dm.loan_daily` (`contract_id % 503 = 0`), задача 17 |
| Consistency | Согласованность | Суммы сходятся между собой: `dm.loan_daily` против `src.abs_balances` (задача 19), `GL` против `ABS` |
| Timeliness | Своевременность | Данные за нужную отчётную дату и не устарели: в витрине только 2026-08-31 |
| Integrity / Referential Integrity | Ссылочная целостность | Нет ссылок в никуда: договор 900001 ссылается на несуществующего клиента 999999 |
| Accuracy | Точность | Значение совпадает с эталоном: расхождение +250 в `src.abs_balances`, −500 и +300 в `src.gl_balances` |
| Orphan record | Запись-«сирота» | Строка без родителя; в проекте — `src.contracts` с `contract_id = 900001`, `client_id = 999999` (задача 16) |
| Duplicate | Дубль | Повтор строки по зерну; в проекте намеренные дубли в `dm.loan_daily` |
| Reconciliation / сверка | Сверка данных | Задача 19 (агрегаты ABS vs mart), задача 31 (трёхсторонняя), кастомный SQL-тест `loan_daily_vs_abs_reconciliation` |
| Трёхсторонняя сверка | ABS ↔ GL ↔ витрина | Задача 31: `src.gl_balances` ↔ `src.abs_balances` ↔ `dm.loan_daily` за 2026-08-31, с указанием источника расхождения |
| DQ-отчёт | Сводка метрик качества | Задача 20: число строк, NULL в ключе, дубли, отрицательные суммы, orphan records — одним SQL |
| Учебный дефект | Намеренно внесённая ошибка | Зафиксированы в `01_init_bank_dwh.sql` и описаны в `openmetadata/tests/loan_daily_tests.yaml`; DQ-тесты row count и сверки должны падать |
| Data Contract | Контракт на данные | Соглашение о структуре, смысле, качестве и SLA набора данных; в проекте как формальный файл — см. `DATA_GOVERNANCE.md` |
| Threshold / threshold value | Порог прохождения теста | В `loan_daily_tests.yaml`: `strategy: ROWS`, `operator: "<="`, `threshold: "0"` — тест проходит, если нарушений не больше порога |
| Sensitivity (порог чувствительности) | Допустимое отклонение | В текущих тестах проекта не задан: порог 0 строк, любое расхождение считается дефектом. TODO: нужен ли допустимый процент расхождения для сверки ABS/GL — вопрос к `DATA_QUALITY.md` |
| `COMMENT ON` как источник DQ-описаний | Описание ожиданий в БД | `Bases/04_metadata.sql` фиксирует зерно и учебные дефекты прямо в комментариях таблиц |

## 7. OpenMetadata

| Английский | Русский | Зачем / где |
|---|---|---|
| OpenMetadata | Каталог метаданных | Слой метаданных проекта: каталог таблиц/колонок, ingestion, DQ-тесты, lineage. Стек — `docker-compose.openmetadata.yml` (версии 1.10.0) |
| Ingestion | Загрузка метаданных в каталог | `openmetadata/ingestion/postgres_metadata.yaml`; запуск `metadata ingest -c /ingestion/postgres_metadata.yaml` |
| `metadata ingest` | CLI-команда ingestion | Запускается из контейнера `openmetadata-ingestion` через `docker compose exec` (см. `openmetadata/README.md` §4) |
| `metadata test` | CLI-команда запуска DQ-тестов | `metadata test -c /tests/loan_daily_tests.yaml` (`openmetadata/README.md` §5) |
| Connector | Коннектор-источник | `type: postgres` (`postgres_metadata.yaml`), подключение `hostPort: postgres:5432`, `database: bank_dwh_training`, `username: trainee` |
| Service | Сервис в каталоге | `serviceName: bank_dwh_training` — верхний уровень каталога, под ним база, схемы `src`, `dds`, `dm` |
| `FQN` (Fully Qualified Name) | Полное имя объекта в каталоге | Формат `service.database.schema.table`; для нашей витрины — `bank_dwh_training.bank_dwh_training.dm.loan_daily` (`entityFullyQualifiedName` в `loan_daily_tests.yaml`) |
| `schemaFilterPattern` | Фильтр схем при ingestion | `includes`: `src`, `dds`, `dm` и полные варианты `bank_dwh_training.src`/`dds`/`dm`; `excludes`: `information_schema.*`, `pg_catalog.*`, `public.*` |
| `sink: metadata-rest` | Приёмник публикации метаданных | REST API OpenMetadata; `hostPort: http://openmetadata-server:8585/api` |
| `sourceConfig.type: DatabaseMetadata` | Тип пайплайна ingestion | Забирает схемы, таблицы, колонки, типы и комментарии (`includeTables`, `includeViews`, `markDeletedTables`) |
| `TestSuite` | Набор DQ-тестов | `source.type: TestSuite` в `loan_daily_tests.yaml`; привязан к таблице через её FQN |
| `TestCase` | Отдельный DQ-тест | Четыре теста: `loan_daily_row_count_min_1`, `loan_daily_report_date_not_null`, `loan_daily_balance_amount_non_negative`, `loan_daily_vs_abs_reconciliation` |
| `orm-test-runner` | Процессор запуска тестов | `processor.type: orm-test-runner` — встроенный раннер, Airflow не нужен |
| `testDefinitionName` | Тип тестового определения | `tableRowCountToBeBetween` (число строк), `columnValuesToBeNotNull` (NULL), `columnValuesToBeBetween` (границы суммы), `tableCustomSQLQuery` (кастомный SQL) |
| `parameterValues` | Параметры теста | `minValue`, а для SQL-теста — `strategy`, `operator`, `threshold`, `sqlExpression` |
| `strategy: ROWS` | Стратегия сравнения по строкам | В `tableCustomSQLQuery`: запрос возвращает нарушения, тест проходит при `operator: "<="` и `threshold: "0"` |
| `lineage` | Прослеживаемость | Вкладка Lineage в карточке таблицы; реализовано: `openmetadata/ingestion/dbt_metadata.yaml` (dbt-коннектор) и `scripts/enrich_metadata.py`; не проверено на Docker (TODO в `openmetadata/README.md`) |
| `glossary` (как сущность каталога) | Глоссарий в OpenMetadata | Сущность каталога для бизнес-терминов и их определений, связанных с колонками. TODO: в этом проекте через CLI/YAML не заводился — в `openmetadata/README.md` описания нет; источник терминов — этот файл |
| Classification / Tag | Классификация и тег | Механизм разметки колонок (например, тип данных, чувствительность) в каталоге. Реализовано: домены/владельцы/тиры из `dbt meta` (`openmetadata/ingestion/dbt_metadata.yaml`) и тег `PII` на `src.clients` через `scripts/enrich_metadata.py`; не проверено на Docker (TODO в `openmetadata/README.md`) |
| `JWT` (JSON Web Token) | Токен доступа к API | Ingestion и DQ-тесты ходят в API OpenMetadata по JWT; в YAML подставляется как `jwtToken: ${OM_JWT_TOKEN}` |
| `OM_JWT_TOKEN` | Переменная окружения с токеном | Берётся через `export` (bash) или `$env:OM_JWT_TOKEN` (PowerShell); при 401 получить новый (`openmetadata/README.md` §3) |
| `bot` / `ingestion-bot` | Служебный аккаунт для ingestion | Токен можно выпустить в UI: Settings → Bots → ingestion-bot → Generate Token; в compose — `AUTHORIZER_INGESTION_PRINCIPALS: [ingestion-bot]` |
| Elasticsearch | Поисковый движок | `openmetadata-elasticsearch` (`elasticsearch:8.11.4`, `SEARCH_TYPE: elasticsearch`), нужен для поиска в каталоге |
| `openmetadata-migrate` | One-shot миграция схемы каталога | Сервис `openmetadata-migrate`, команда `./bootstrap/openmetadata-ops.sh migrate`, завершается с кодом 0 |
| `healthcheck` | Проверка готовности сервиса | `openmetadata-server` проверяется по `http://localhost:8586/healthcheck`; каталог считается готовым при `healthy` |
| Description | Описание объекта в каталоге | Берётся из `COMMENT ON` (`Bases/04_metadata.sql`) при ingestion |
| `openmetadata-ingestion` | Контейнер для CLI | Держится «спящим» (`sleep infinity`), потому что Airflow в тренировочный стек не входит; пайплайны из UI не работают |

## 8. Банковская предметная область

| Английский | Русский | Зачем / где |
|---|---|---|
| Loan | Кредит (заём) | Продукты `MORTGAGE`, `CONSUMER`, `CARD`, `SME_LOAN` в `src.products` |
| Contract | Кредитный договор | Одна сделка в `src.contracts`; зерно `dm.loan_daily` — договор × отчётная дата |
| ABS (Автоматизированная банковская система) | АБС | Источник остатков `src.abs_balances` (эталон сверки); также одна из систем-источников в `src.clients.source_system` |
| GL (General Ledger) | Главная книга | Бухгалтерские остатки `src.gl_balances`; счета `30101` (основной долг) и `30102` (просроченный основной долг) |
| Principal | Основной долг | `balance_amount` — остаток основного долга; `gl_account = 30101/30102` делит его по факту просрочки |
| Interest rate | Процентная ставка | `interest_rate` в `daily_balances`/`dm.loan_daily`, % годовых; `base_rate` — базовая ставка продукта |
| NPL (Non-Performing Loans) | Необслуживаемые (проблемные) кредиты | Задачи 26–27: NPL-витрина с `npl_category` и долей `NPL_90+` по филиалам |
| DPD / `overdue_days` | Days Past Due — дни просрочки | `overdue_days` в `daily_balances` и `dm.loan_daily`; категории задачи 6: CURRENT, 1_29, 30_59, 60_89, 90+ |
| Просроченная задолженность | Сумма просрочки | `overdue_amount`; в генерации — доля от `loan_amount` (3 / 10 / 15 / 25 %) |
| Collections | Взыскание задолженности | `src.collections`; стадия `stage`, обещание платежа, результат контакта |
| Стадии `soft` / `hard` / `legal` | Мягкое / жёсткое / юридическое взыскание | 0–29 дней → `soft`, 30–89 → `hard`, 90+ → `legal` (комментарий и генерация `01_init_bank_dwh.sql`) |
| Promise to pay | Обещание платежа | `promise_to_pay_date` + `promise_amount`; просроченные обещания — задача 33 |
| `contact_result` | Результат контакта | `promise_to_pay`, `partial_payment`, `refused`, `no_contact`, `in_progress` |
| Default / `defaulted` | Дефолт по договору | Статус договора в `src.contracts.status` (наряду с `active` и `closed`) |
| Healthy / Active | Действующий договор | `status = 'active'`; текущий остаток и отсутствие просрочки |
| Closed | Закрытый договор | `status = 'closed'`; в `contract_versions` вторая версия переводит `active` в `closed` |
| Платёж / рассрочка | `src.payments` | Один платёж = одна строка: `payment_date`, `due_date`, `amount`, `payment_status` |
| Отчётная дата | Дата среза данных | 2026-08-31 (и 2026-08-30 в `daily_balances`); в витрине — `report_date` |
| Срез данных | Состояние на дату | Остатки на отчётную дату; фильтр `balance_date = date '2026-08-31'` |
| Сегмент клиента | `segment` | `RETAIL`, `MASS`, `AFFLUENT`, `SME`; задачи 21, 22, 36 |
| Филиал | `branch` | Канал/точка оформления; `branch_id`, `region_code`; задачи 4, 9, 27, 30 |
| `total_amount` (из SPEC.md) | Синоним суммы остатка | В реальной схеме такой колонки нет — используются `balance_amount` (см. предупреждения в `Bases/04_metadata.sql` и `loan_daily_tests.yaml`) |

## 9. Инфраструктура

| Английский | Русский | Зачем / где |
|---|---|---|
| Docker | Контейнеризация | Вся среда поднимается в контейнерах; правила — `AGENTS.md` |
| `docker compose` | Оркестрация контейнеров | `docker compose -f docker-compose.training.yml up -d --build` — основной стек; отдельный файл `docker-compose.openmetadata.yml` — каталог метаданных |
| Service | Сервис compose-файла | `postgres`, `superset`, `openmetadata-postgres`, `openmetadata-elasticsearch`, `openmetadata-migrate`, `openmetadata-server`, `openmetadata-ingestion` |
| `container_name` | Имя контейнера | `bank-dwh-training`, `bank-dwh-superset`, `openmetadata-postgres`, `openmetadata-elasticsearch`, `openmetadata-migrate`, `openmetadata-server`, `openmetadata-ingestion` |
| Volume | Том с данными | `bank_dwh_training_data` (тренировочная БД), `om_pg_data` и `om_es_data` (метаданные и поиск OpenMetadata); `down -v` соответствующего compose-файла удаляет его тома |
| Bind mount | Монтирование каталога с хоста | `./Bases/01_init_bank_dwh.sql` → `/docker-entrypoint-initdb.d/...`, `./Superset/superset_data`, `./Superset/superset_logs`, `./openmetadata/ingestion`, `./openmetadata/tests` (только чтение) |
| Network | Сеть Docker | `bank_dwh_training_default` — default-сеть тренировочного стека; в `docker-compose.openmetadata.yml` подключена как external-сеть `bank-dwh-net` |
| `healthcheck` | Проверка готовности | `pg_isready -U trainee -d bank_dwh_training` у `postgres`, проверка кластера Elasticsearch, `/healthcheck` у `openmetadata-server` |
| `depends_on` | Порядок запуска сервисов | Условия `service_healthy` (postgres, elasticsearch, openmetadata-server) и `service_completed_successfully` (миграция перед сервером) |
| One-shot сервис | Сервис, отрабатывающий один раз | `openmetadata-migrate` (`restart: "no"`): мигрирует схему и завершается с кодом 0 |
| Пиннинг версии образа | Явный тег вместо `latest` | Правило проекта: `postgres:15`, `postgres:16-alpine`, `elasticsearch:8.11.4`, `openmetadata/server:1.10.0`, `openmetadata/ingestion:1.10.0` |
| `psql` | Клиент PostgreSQL | `docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training` — заливка `Bases/04_metadata.sql` |
| DBeaver | SQL-клиент с хоста | Подключение: host `localhost`, port `55432`, БД `bank_dwh_training`, user/password `trainee` |
| Superset | BI-инструмент | `http://localhost:8088`, admin/admin; SQLAlchemy URI `postgresql+psycopg2://trainee:trainee@postgres:5432/bank_dwh_training` (хост `postgres`, не `localhost`) |
| Порт 55432 | PostgreSQL с хоста | Проброс `55432:5432` в `docker-compose.training.yml` |
| Порт 8585 | UI/API OpenMetadata | `openmetadata-server`, `http://localhost:8585`; вход `admin@open-metadata.org` / `admin` |
| Порт 8088 | UI Superset | Проброс `8088:8088`; внутри Docker Compose порт PostgreSQL — `5432` |
| `/docker-entrypoint-initdb.d` | Автоинициализация БД | Только `01_init_bank_dwh.sql`; `04_metadata.sql` туда не подключён (запрещено менять compose-файл) |

## 10. Роли и процессы управления данными

| Английский | Русский | Зачем / где |
|---|---|---|
| Data Governance | Управление данными | Роли, правила, качество, каталог, контракты; в проекте — `DATA_GOVERNANCE.md` |
| Data Owner | Владелец домена данных | Отвечает за смысл, качество и использование набора данных (например, витрины `dm.loan_daily`) |
| Data Steward | Сопровождающий данных | Определения терминов, правила качества, словарь, контракты; для проекта — этот глоссарий и `DATA_QUALITY.md` |
| Data Custodian | Технический хранитель данных | Хранение, доступ, резервные копии, инфраструктура (volumes, пользователи `trainee`) |
| Data Contract | Контракт на данные | Зафиксированные структура, смысл, качество и SLA набора данных; в проекте — `DATA_GOVERNANCE.md` и DQ-тесты в `openmetadata/tests/` |
| `SPEC.md` | Техническое задание проекта | Главный документ решений: стек, имена, ограничения (там же зафиксированы расхождения `total_amount`/`report_date` против реальной схемы) |
| `ADR` (Architecture Decision Record) | Запись архитектурного решения | В этом проекте ADR-файлов **нет**: решения фиксируются в `SPEC.md` и комментариях в коде/SQL (`Bases/01_init_bank_dwh.sql`, `Bases/04_metadata.sql`, compose-файлы) |
| `TODO` | Открытый вопрос / незакрытое решение | Единый способ фиксировать сомнения: `TODO` в `README.md`, `openmetadata/README.md`, `Bases/04_metadata.sql`, YAML и compose. Если факта нет — пишем `TODO: ...` и не угадываем (`AGENTS.md`) |
| `AGENTS.md` | Правила работы агента в репозитории | Что можно и нельзя менять, стиль комментариев (русский), запрет `latest` и запуска `docker`/`psql`/`python` при подготовке правок |
| `DATA_QUALITY.md` | Документ о качестве данных | Измерения DQ, правила, учебные дефекты и пороги (создаётся параллельно) |
| `DATA_GOVERNANCE.md` | Документ об управлении данными | Роли, Data Contract, процессы, lineage (создаётся параллельно) |

## Ссылки

- [README.md](../README.md) — описание проекта, подключения, Superset, команды DQ-тестов
- [Bases/ER_DIAGRAM.md](../Bases/ER_DIAGRAM.md) — связи таблиц (логические FK) и русские названия
- [Bases/01_init_bank_dwh.sql](../Bases/01_init_bank_dwh.sql) — реальная схема и генерация данных
- [Bases/02_tasks.md](../Bases/02_tasks.md) — 36 задач по пяти уровням
- [Bases/04_metadata.sql](../Bases/04_metadata.sql) — `COMMENT ON` для каталога метаданных
- [openmetadata/README.md](../openmetadata/README.md) — OpenMetadata: ingestion, JWT, DQ-тесты, диагностика
- [DATA_QUALITY.md](DATA_QUALITY.md) — качество данных
- [DATA_GOVERNANCE.md](DATA_GOVERNANCE.md) — управление данными
