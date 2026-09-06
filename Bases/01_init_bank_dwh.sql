-- ============================================================
-- BANK DWH TRAINING DATABASE
-- PostgreSQL 15+
-- Purpose: live-coding practice for DWH / SQL interview.
-- ============================================================

DROP SCHEMA IF EXISTS dm CASCADE;
DROP SCHEMA IF EXISTS dds CASCADE;
DROP SCHEMA IF EXISTS src CASCADE;

CREATE SCHEMA src;
CREATE SCHEMA dds;
CREATE SCHEMA dm;

-- -------------------------
-- SOURCE SYSTEMS
-- -------------------------
CREATE TABLE src.clients (
    client_id       bigint PRIMARY KEY,
    source_system   text NOT NULL,
    full_name       text NOT NULL,
    segment         text NOT NULL,
    birth_date      date,
    region_code     text NOT NULL,
    updated_at      timestamp NOT NULL
);

CREATE TABLE src.products (
    product_id      int PRIMARY KEY,
    product_name    text NOT NULL,
    product_group   text NOT NULL,
    currency_code   text NOT NULL,
    base_rate       numeric(6,3) NOT NULL
);

CREATE TABLE src.branches (
    branch_id       int PRIMARY KEY,
    branch_name     text NOT NULL,
    region_code     text NOT NULL
);

CREATE TABLE src.contracts (
    contract_id     bigint PRIMARY KEY,
    contract_number text NOT NULL,
    client_id       bigint NOT NULL,
    product_id      int NOT NULL,
    branch_id       int NOT NULL,
    issue_date      date NOT NULL,
    status          text NOT NULL,
    loan_amount     numeric(18,2) NOT NULL,
    currency_code   text NOT NULL,
    updated_at      timestamp NOT NULL
);

CREATE TABLE src.contract_versions (
    contract_id     bigint NOT NULL,
    contract_number text NOT NULL,
    client_id       bigint NOT NULL,
    status          text NOT NULL,
    loan_amount     numeric(18,2) NOT NULL,
    version_date    timestamp NOT NULL,
    load_date       timestamp NOT NULL
);

CREATE TABLE src.payments (
    payment_id      bigint PRIMARY KEY,
    contract_id     bigint NOT NULL,
    payment_date    date NOT NULL,
    due_date        date NOT NULL,
    amount          numeric(18,2) NOT NULL,
    payment_status  text NOT NULL
);

CREATE TABLE src.daily_balances (
    balance_date    date NOT NULL,
    contract_id     bigint NOT NULL,
    balance_amount  numeric(18,2) NOT NULL,
    overdue_days    int NOT NULL,
    overdue_amount  numeric(18,2) NOT NULL,
    interest_rate   numeric(7,4) NOT NULL
);

CREATE TABLE src.abs_balances (
    balance_date    date NOT NULL,
    contract_id     bigint NOT NULL,
    balance_amount  numeric(18,2) NOT NULL
);

CREATE TABLE src.collections (
    contract_id           bigint NOT NULL,
    stage                 text NOT NULL,
    overdue_days_at_stage int NOT NULL,
    promise_to_pay_date   date,
    promise_amount        numeric(18,2),
    contact_result        text NOT NULL,
    updated_at            timestamp NOT NULL
);

CREATE TABLE src.gl_balances (
    gl_date       date NOT NULL,
    contract_id   bigint NOT NULL,
    gl_account    text NOT NULL,
    balance_amount numeric(18,2) NOT NULL
);

-- -------------------------
-- DDS
-- -------------------------
CREATE TABLE dds.dim_client (
    customer_sk     bigint PRIMARY KEY,
    customer_bk     text NOT NULL,
    source_system   text NOT NULL,
    source_client_id bigint NOT NULL,
    full_name       text NOT NULL,
    segment         text NOT NULL,
    region_code     text NOT NULL,
    valid_from      date NOT NULL,
    valid_to        date NOT NULL,
    is_current      boolean NOT NULL
);

CREATE TABLE dds.dim_product AS TABLE src.products WITH NO DATA;
ALTER TABLE dds.dim_product ADD PRIMARY KEY (product_id);

CREATE TABLE dds.dim_branch AS TABLE src.branches WITH NO DATA;
ALTER TABLE dds.dim_branch ADD PRIMARY KEY (branch_id);

CREATE TABLE dds.dim_contract (
    contract_sk     bigint PRIMARY KEY,
    contract_id     bigint NOT NULL,
    contract_number text NOT NULL,
    client_id       bigint NOT NULL,
    product_id      int NOT NULL,
    branch_id       int NOT NULL,
    issue_date      date NOT NULL,
    status          text NOT NULL,
    loan_amount     numeric(18,2) NOT NULL,
    valid_from      date NOT NULL,
    valid_to        date NOT NULL,
    is_current      boolean NOT NULL
);

-- -------------------------
-- DATA GENERATION
-- -------------------------

INSERT INTO src.clients
SELECT
    g,
    CASE WHEN g % 3 = 0 THEN 'CRM' WHEN g % 3 = 1 THEN 'ABS' ELSE 'LOAN' END,
    'Client ' || lpad(g::text, 5, '0'),
    CASE g % 4 WHEN 0 THEN 'RETAIL' WHEN 1 THEN 'MASS' WHEN 2 THEN 'AFFLUENT' ELSE 'SME' END,
    date '1965-01-01' + ((g * 17) % 15000),
    'R' || lpad(((g % 8) + 1)::text, 2, '0'),
    timestamp '2026-08-31 10:00:00' - ((g % 30) || ' days')::interval
FROM generate_series(1,1000) AS gs(g);

INSERT INTO src.products
SELECT
    g,
    'Product ' || g,
    CASE g % 4 WHEN 0 THEN 'MORTGAGE' WHEN 1 THEN 'CONSUMER' WHEN 2 THEN 'CARD' ELSE 'SME_LOAN' END,
    CASE WHEN g % 5 = 0 THEN 'USD' ELSE 'RUB' END,
    round((8 + (g % 12) * 0.45)::numeric, 3)
FROM generate_series(1,20) AS gs(g);

INSERT INTO src.branches
SELECT
    g,
    'Branch ' || lpad(g::text,2,'0'),
    'R' || lpad(((g-1) % 8 + 1)::text,2,'0')
FROM generate_series(1,12) AS gs(g);

INSERT INTO src.contracts
SELECT
    g,
    'CR-2026-' || lpad(g::text,6,'0'),
    ((g-1) % 1000) + 1,
    ((g-1) % 20) + 1,
    ((g-1) % 12) + 1,
    date '2024-01-01' + ((g * 7) % 900),
    CASE g % 10
        WHEN 0 THEN 'closed'
        WHEN 1 THEN 'defaulted'
        ELSE 'active'
    END,
    round((50000 + ((g * 7919) % 1950000))::numeric, 2),
    CASE WHEN g % 5 = 0 THEN 'USD' ELSE 'RUB' END,
    timestamp '2026-08-31 09:00:00' - ((g % 60) || ' hours')::interval
FROM generate_series(1,5000) AS gs(g);

-- Multiple versions: useful for ROW_NUMBER / deduplication.
INSERT INTO src.contract_versions
SELECT
    c.contract_id,
    c.contract_number,
    c.client_id,
    CASE
        WHEN v = 1 THEN c.status
        WHEN v = 2 THEN CASE WHEN c.status = 'active' THEN 'closed' ELSE c.status END
        ELSE c.status
    END,
    c.loan_amount + CASE WHEN v = 2 THEN 1000 ELSE 0 END,
    c.updated_at - ((2-v) || ' days')::interval,
    c.updated_at - ((2-v) || ' hours')::interval
FROM src.contracts c
CROSS JOIN LATERAL generate_series(1, CASE WHEN c.contract_id % 4 = 0 THEN 2 ELSE 1 END) AS x(v);

INSERT INTO src.payments
SELECT
    g,
    ((g-1) % 5000) + 1,
    date '2025-01-01' + ((g * 3) % 610),
    date '2025-01-01' + ((g * 3) % 610) - CASE WHEN g % 7 = 0 THEN 35 ELSE 0 END,
    round((100 + ((g * 97) % 25000))::numeric, 2),
    CASE g % 12 WHEN 0 THEN 'reversed' WHEN 1 THEN 'pending' ELSE 'processed' END
FROM generate_series(1,30000) AS gs(g);

-- Two reporting dates. Grain = contract x balance_date.
INSERT INTO src.daily_balances
SELECT
    d.balance_date,
    c.contract_id,
    round(GREATEST(
        0,
        c.loan_amount - (((d.balance_date - DATE '2025-01-01') * 137 + c.contract_id * 17) % greatest(c.loan_amount::int, 1))
    )::numeric, 2),
    CASE
        WHEN c.contract_id % 17 = 0 THEN 120
        WHEN c.contract_id % 11 = 0 THEN 65
        WHEN c.contract_id % 7 = 0 THEN 35
        WHEN c.contract_id % 5 = 0 THEN 12
        ELSE 0
    END,
    round(
        CASE
            WHEN c.contract_id % 17 = 0 THEN c.loan_amount * 0.25
            WHEN c.contract_id % 11 = 0 THEN c.loan_amount * 0.15
            WHEN c.contract_id % 7 = 0 THEN c.loan_amount * 0.10
            WHEN c.contract_id % 5 = 0 THEN c.loan_amount * 0.03
            ELSE 0
        END
    , 2),
    round((10 + (c.loan_amount::numeric % 1000) / 100), 4)
FROM (VALUES (date '2026-08-30'), (date '2026-08-31')) d(balance_date)
CROSS JOIN src.contracts c;

-- Reference balances. Deliberate small differences for reconciliation practice.
INSERT INTO src.abs_balances
SELECT
    date '2026-08-31',
    contract_id,
    balance_amount + CASE WHEN contract_id % 113 = 0 THEN 250 ELSE 0 END
FROM src.daily_balances
WHERE balance_date = date '2026-08-31';

-- Collections: only for some overdue contracts (anti-join / LEFT JOIN practice).
-- stage: soft (0-29 days), hard (30-89), legal (90+).
INSERT INTO src.collections
SELECT
    c.contract_id,
    CASE
        WHEN b.overdue_days < 30 THEN 'soft'
        WHEN b.overdue_days < 90 THEN 'hard'
        ELSE 'legal'
    END AS stage,
    b.overdue_days AS overdue_days_at_stage,
    CASE
        WHEN c.contract_id % 13 = 0 THEN date '2026-08-20'  -- просрочено
        WHEN c.contract_id % 17 = 0 THEN date '2026-09-10'  -- ещё не наступило
        WHEN c.contract_id % 19 = 0 THEN date '2026-08-25'  -- просрочено
        ELSE NULL
    END AS promise_to_pay_date,
    CASE
        WHEN c.contract_id % 13 = 0 THEN round(b.overdue_amount * 0.5, 2)
        WHEN c.contract_id % 17 = 0 THEN round(b.overdue_amount * 0.3, 2)
        ELSE NULL
    END AS promise_amount,
    CASE
        WHEN c.contract_id % 13 = 0 THEN 'promise_to_pay'
        WHEN c.contract_id % 17 = 0 THEN 'partial_payment'
        WHEN c.contract_id % 19 = 0 THEN 'refused'
        WHEN c.contract_id % 23 = 0 THEN 'no_contact'
        ELSE 'in_progress'
    END AS contact_result,
    timestamp '2026-08-31 14:00:00' - ((c.contract_id % 24) || ' hours')::interval AS updated_at
FROM src.daily_balances b
JOIN src.contracts c ON c.contract_id = b.contract_id
WHERE b.balance_date = date '2026-08-31'
  AND b.overdue_days > 0
  AND c.contract_id % 4 <> 0;  -- only ~75% of overdue contracts have a collection record

-- GL balances for 2026-08-31. Deliberate discrepancies vs ABS and mart for 3-way reconciliation.
-- gl_account: 30101 - loan principal, 30102 - overdue principal.
INSERT INTO src.gl_balances
SELECT
    date '2026-08-31',
    b.contract_id,
    CASE
        WHEN b.overdue_days > 0 THEN '30102'
        ELSE '30101'
    END AS gl_account,
    b.balance_amount
    + CASE WHEN b.contract_id % 113 = 0 THEN 250 ELSE 0 END   -- same offset as ABS for most
    + CASE WHEN b.contract_id % 197 = 0 THEN -500 ELSE 0 END  -- unique GL discrepancy (~0.5%)
    + CASE WHEN b.contract_id % 241 = 0 THEN 300 ELSE 0 END   -- another unique GL discrepancy
FROM src.daily_balances b
WHERE b.balance_date = date '2026-08-31';

-- Deliberate orphan for DQ practice: source record with no matching client.
INSERT INTO src.contracts
VALUES
(900001, 'CR-2026-900001', 999999, 1, 1, date '2026-08-20',
 'active', 125000, 'RUB', timestamp '2026-08-31 12:00:00');

-- -------------------------
-- BUILD DDS
-- -------------------------

INSERT INTO dds.dim_product SELECT * FROM src.products;
INSERT INTO dds.dim_branch SELECT * FROM src.branches;

-- SCD2: most clients have one version; every 10th client has a historical version.
INSERT INTO dds.dim_client
SELECT
    client_id * 10 + CASE WHEN client_id % 10 = 0 THEN 1 ELSE 0 END,
    'C-' || lpad(client_id::text,5,'0'),
    source_system,
    client_id,
    CASE WHEN client_id % 10 = 0 THEN full_name || ' Old' ELSE full_name END,
    segment,
    region_code,
    date '2024-01-01',
    CASE WHEN client_id % 10 = 0 THEN date '2026-05-31' ELSE date '9999-12-31' END,
    CASE WHEN client_id % 10 <> 0 THEN true ELSE false END
FROM src.clients
UNION ALL
SELECT
    client_id * 10 + 2,
    'C-' || lpad(client_id::text,5,'0'),
    source_system,
    client_id,
    full_name || CASE WHEN client_id % 10 = 0 THEN ' New' ELSE '' END,
    segment,
    CASE WHEN client_id % 10 = 0 THEN 'R99' ELSE region_code END,
    date '2026-06-01',
    date '9999-12-31',
    true
FROM src.clients
WHERE client_id % 10 = 0;

INSERT INTO dds.dim_contract
SELECT
    contract_id,
    contract_id,
    contract_number,
    client_id,
    product_id,
    branch_id,
    issue_date,
    status,
    loan_amount,
    date '2024-01-01',
    date '9999-12-31',
    true
FROM src.contracts;

-- -------------------------
-- DATA MARTS
-- -------------------------

CREATE TABLE dm.loan_daily AS
SELECT
    b.balance_date AS report_date,
    b.contract_id,
    c.client_id,
    c.product_id,
    c.branch_id,
    b.balance_amount,
    b.overdue_days,
    b.overdue_amount,
    b.interest_rate
FROM src.daily_balances b
JOIN src.contracts c ON c.contract_id = b.contract_id
WHERE b.balance_date = date '2026-08-31';

-- Deliberately remove some rows from the mart: anti-join practice.
DELETE FROM dm.loan_daily
WHERE contract_id % 257 = 0;

-- Deliberately duplicate a few rows: fan-out / DQ practice.
INSERT INTO dm.loan_daily
SELECT * FROM dm.loan_daily
WHERE contract_id % 503 = 0;

CREATE INDEX idx_contracts_client ON src.contracts(client_id);
CREATE INDEX idx_contracts_issue_date ON src.contracts(issue_date);
CREATE INDEX idx_payments_contract_date ON src.payments(contract_id, payment_date);
CREATE INDEX idx_balances_date_contract ON src.daily_balances(balance_date, contract_id);
CREATE INDEX idx_mart_contract ON dm.loan_daily(contract_id);
CREATE INDEX idx_collections_contract ON src.collections(contract_id);
CREATE INDEX idx_gl_balances_contract ON src.gl_balances(contract_id);

ANALYZE;

-- Quick orientation
SELECT 'src.clients' AS table_name, count(*) FROM src.clients
UNION ALL SELECT 'src.contracts', count(*) FROM src.contracts
UNION ALL SELECT 'src.payments', count(*) FROM src.payments
UNION ALL SELECT 'src.daily_balances', count(*) FROM src.daily_balances
UNION ALL SELECT 'src.collections', count(*) FROM src.collections
UNION ALL SELECT 'src.gl_balances', count(*) FROM src.gl_balances
UNION ALL SELECT 'dm.loan_daily', count(*) FROM dm.loan_daily;
