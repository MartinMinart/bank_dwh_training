select
    -- В DDL dm.loan_daily (Bases/01_init_bank_dwh.sql) колонка называется report_date.
    report_date,
    contract_id,
    balance_amount
from {{ source('dm', 'loan_daily') }}
