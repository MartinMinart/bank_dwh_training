select *
from {{ ref('dm_loan_daily') }}
where balance_amount < 0
