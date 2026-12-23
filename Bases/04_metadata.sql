-- ============================================================
-- 04_metadata.sql — комментарии к объектам для OpenMetadata
-- ============================================================
-- Назначение:
--   Описания схем, таблиц и ключевых колонок. OpenMetadata читает их
--   при ingestion и показывает в каталоге как Description.
-- Запуск вручную (после инициализации базы):
--   docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/04_metadata.sql
-- Правила проекта:
--   - только COMMENT ON, данные не меняются;
--   - скрипт идемпотентен, его можно запускать повторно.
-- TODO: скрипт НЕ подключён к /docker-entrypoint-initdb.d, потому что
--   docker-compose.training.yml менять нельзя (правило задачи).
--   Если нужно применять комментарии при инициализации — это отдельное решение.
-- ============================================================

-- ------------------------------------------------------------
-- Схемы
-- ------------------------------------------------------------
COMMENT ON SCHEMA src IS
    'Слой источников (staging): сырые данные CRM, ABS, кредитной системы, взыскания и главной книги.';

COMMENT ON SCHEMA dds IS
    'Детальный согласованный слой (DDS): измерения, включая SCD2-измерения клиентов и договоров.';

COMMENT ON SCHEMA dm IS
    'Витрины данных (Data Marts) для аналитики и отчётности.';

-- ------------------------------------------------------------
-- src.contracts
-- ------------------------------------------------------------
COMMENT ON TABLE src.contracts IS
    'Договоры (кредитные сделки) из кредитной системы. Зерно: одна строка = один договор.';

COMMENT ON COLUMN src.contracts.contract_id IS
    'Бизнес-ключ договора (PK).';
COMMENT ON COLUMN src.contracts.contract_number IS
    'Номер договора для пользователей, формат CR-2026-NNNNNN.';
COMMENT ON COLUMN src.contracts.client_id IS
    'Клиент-заёмщик, ссылка на src.clients.client_id. Может быть orphan-записью (учебный сценарий).';
COMMENT ON COLUMN src.contracts.product_id IS
    'Продукт, ссылка на src.products.product_id.';
COMMENT ON COLUMN src.contracts.branch_id IS
    'Филиал оформления, ссылка на src.branches.branch_id.';
COMMENT ON COLUMN src.contracts.issue_date IS
    'Дата выдачи договора.';
COMMENT ON COLUMN src.contracts.status IS
    'Статус договора: active, closed, defaulted.';
-- ВНИМАНИЕ: в SPEC.md колонка названа `amount`, в схеме она называется `loan_amount`.
COMMENT ON COLUMN src.contracts.loan_amount IS
    'Сумма выдачи по договору в валюте договора (в SPEC.md упомянута как amount).';
COMMENT ON COLUMN src.contracts.currency_code IS
    'Валюта договора: RUB, USD.';
COMMENT ON COLUMN src.contracts.updated_at IS
    'Время последнего обновления записи в источнике.';

-- ------------------------------------------------------------
-- src.payments
-- ------------------------------------------------------------
COMMENT ON TABLE src.payments IS
    'Платежи по договорам. Зерно: одна строка = один платёж.';

COMMENT ON COLUMN src.payments.payment_id IS
    'Идентификатор платежа (PK).';
COMMENT ON COLUMN src.payments.contract_id IS
    'Договор платежа, ссылка на src.contracts.contract_id.';
COMMENT ON COLUMN src.payments.payment_date IS
    'Фактическая дата платежа.';
COMMENT ON COLUMN src.payments.due_date IS
    'Плановая дата платежа. Если payment_date > due_date, платёж просрочен.';
COMMENT ON COLUMN src.payments.amount IS
    'Сумма платежа в валюте договора.';
COMMENT ON COLUMN src.payments.payment_status IS
    'Статус платежа: processed, pending, reversed.';

-- ------------------------------------------------------------
-- src.abs_balances
-- ------------------------------------------------------------
COMMENT ON TABLE src.abs_balances IS
    'Остатки из ABS на отчётную дату — эталон для сверки с витриной dm.loan_daily. '
    'Зерно: одна строка = договор x отчётная дата. Содержит намеренные расхождения (+250 для части договоров).';

-- ВНИМАНИЕ: в SPEC.md колонки названы `report_date` и `total_amount`,
-- в схеме они называются `balance_date` и `balance_amount`.
COMMENT ON COLUMN src.abs_balances.balance_date IS
    'Отчётная дата остатка (в SPEC.md упомянута как report_date).';
COMMENT ON COLUMN src.abs_balances.contract_id IS
    'Договор, ссылка на src.contracts.contract_id.';
COMMENT ON COLUMN src.abs_balances.balance_amount IS
    'Остаток основного долга по данным ABS (в SPEC.md упомянут как total_amount).';

-- ------------------------------------------------------------
-- dm.loan_daily
-- ------------------------------------------------------------
COMMENT ON TABLE dm.loan_daily IS
    'Витрина ежедневных остатков по договорам. Зерно: одна строка = договор x отчётная дата. '
    'Учебные дефекты: часть строк удалена (contract_id % 257 = 0) и часть продублирована (contract_id % 503 = 0).';

COMMENT ON COLUMN dm.loan_daily.report_date IS
    'Отчётная дата среза, соответствует src.abs_balances.balance_date.';
COMMENT ON COLUMN dm.loan_daily.contract_id IS
    'Договор, ссылка на src.contracts.contract_id.';
COMMENT ON COLUMN dm.loan_daily.client_id IS
    'Клиент договора, ссылка на src.clients.client_id.';
COMMENT ON COLUMN dm.loan_daily.product_id IS
    'Продукт договора, ссылка на src.products.product_id.';
COMMENT ON COLUMN dm.loan_daily.branch_id IS
    'Филиал договора, ссылка на src.branches.branch_id.';
-- ВНИМАНИЕ: в SPEC.md колонка названа `total_amount`, в схеме — `balance_amount`.
COMMENT ON COLUMN dm.loan_daily.balance_amount IS
    'Остаток основного долга на отчётную дату (в SPEC.md упомянут как total_amount). Не может быть отрицательным.';
COMMENT ON COLUMN dm.loan_daily.overdue_days IS
    'Количество дней просрочки на отчётную дату.';
COMMENT ON COLUMN dm.loan_daily.overdue_amount IS
    'Сумма просроченной задолженности на отчётную дату.';
COMMENT ON COLUMN dm.loan_daily.interest_rate IS
    'Процентная ставка по договору, % годовых.';

-- ------------------------------------------------------------
-- Прочие таблицы слоёв — кратко, для полноты каталога
-- ------------------------------------------------------------
COMMENT ON TABLE src.clients IS
    'Клиенты из CRM/ABS/кредитной системы. Зерно: одна строка = один клиент.';
COMMENT ON TABLE src.products IS
    'Справочник банковских продуктов.';
COMMENT ON TABLE src.branches IS
    'Справочник филиалов.';
COMMENT ON TABLE src.contract_versions IS
    'Версии договоров из источника: несколько версий на один договор — материал для дедупликации.';
COMMENT ON TABLE src.daily_balances IS
    'Ежедневные остатки по договорам за две отчётные даты. Зерно: договор x дата.';
COMMENT ON TABLE src.collections IS
    'Взыскание: стадия, обещания платежа, результат контакта.';
COMMENT ON TABLE src.gl_balances IS
    'Остатки главной книги (GL) для трёхсторонней сверки.';

COMMENT ON TABLE dds.dim_client IS
    'Измерение клиентов с SCD2 (valid_from / valid_to / is_current).';
COMMENT ON TABLE dds.dim_product IS
    'Измерение продуктов (копия src.products).';
COMMENT ON TABLE dds.dim_branch IS
    'Измерение филиалов (копия src.branches).';
COMMENT ON TABLE dds.dim_contract IS
    'Измерение договоров с SCD2-атрибутами.';
