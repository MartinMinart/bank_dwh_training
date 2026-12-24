select
    contract_id,
    contract_number,
    client_id,
    product_id,
    branch_id,
    issue_date,
    status,
    loan_amount,
    currency_code,
    updated_at
from {{ source('src', 'contracts') }}
