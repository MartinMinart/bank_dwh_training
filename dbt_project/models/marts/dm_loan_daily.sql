select
    -- В DDL dm.loan_daily (Bases/01_init_bank_dwh.sql) колонка называется report_date.
    -- Исторически здесь был алиас report_date as balance_date; возвращено
    -- исходное имя, чтобы модель совпадала с dm.loan_daily, контрактом
    -- contracts/dm_loan_daily.yaml и docs/DQ_REGISTRY.md.
    report_date,
    contract_id,
    balance_amount
from {{ source('dm', 'loan_daily') }}
