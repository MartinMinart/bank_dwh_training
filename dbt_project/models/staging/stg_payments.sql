select
    payment_id,
    contract_id,
    payment_date,
    due_date,
    amount,
    payment_status
from {{ source('src', 'payments') }}
