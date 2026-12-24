select
    -- В исходном DDL dm.loan_daily колонка создана как report_date.
    report_date as balance_date,
    contract_id,
    balance_amount
from {{ source('dm', 'loan_daily') }}
