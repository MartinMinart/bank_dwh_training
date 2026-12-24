-- ============================================================
-- 05_dq_checks.sql — единый отчёт DQ-проверок bank_dwh_training
-- ============================================================
-- Назначение:
--   Один SELECT возвращает таблицу проверок:
--     check_category | check_name | violations | expected | status
--   status считается сравнением violations = expected:
--     OK           — violations = expected = 0 (правило выполнено);
--     KNOWN_DEFECT — violations = expected > 0 (намеренный учебный дефект);
--     UNEXPECTED   — violations <> expected (новая проблема или сбой загрузки).
--   Правила и обоснование — docs/DATA_QUALITY.md (разделы 7-9);
--   реестр требований — docs/DQ_REGISTRY.md; контракт витрины —
--   contracts/dm_loan_daily.yaml; действия при UNEXPECTED —
--   docs/INCIDENT_PLAYBOOK.md.
--
-- Запуск (вручную, после инициализации базы):
--   docker exec -i bank-dwh-training psql -U trainee -d bank_dwh_training < Bases/05_dq_checks.sql
--   (можно также \i Bases/05_dq_checks.sql в psql)
--
-- Правила проекта:
--   - только SELECT, данные не изменяются;
--   - Bases/01_init_bank_dwh.sql не требуется менять;
--   - expected — точные числа (расчёт по коду генерации), подтвердить
--     запросами при первом реальном запуске (Docker не запускался).
--
-- TODO (требует Docker): при первом запуске сверить фактические violations с expected:
--   * KNOWN_DEFECT: orphan 900001 (contracts.client_id_orphans = 1,
--     dim_contract.client_id_orphans = 1), дубли витрины = 9, пропуски витрины = 19,
--     ABS vs daily = 44, mart vs ABS = 72 (19 + 9 + 44),
--     GL vs ABS = 45, GL vs daily = 89 (44 + 25 + 20);
--   * все остальные проверки должны вернуть 0 (OK).
-- ============================================================

WITH checks AS (

    -- --------------------------------------------------------
    -- 0. Защита от пустых таблиц: пустой ABS/mart/daily не должен
    --    давать ложный PASS в сверках и проверках диапазонов.
    -- --------------------------------------------------------
    SELECT 'completeness' AS check_category, 'abs_balances.not_empty' AS check_name,
           CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END AS violations, 0 AS expected
    FROM src.abs_balances

    UNION ALL
    SELECT 'completeness', 'daily_balances.not_empty',
           CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END, 0
    FROM src.daily_balances

    UNION ALL
    SELECT 'completeness', 'dm.loan_daily.not_empty',
           CASE WHEN COUNT(*) = 0 THEN 1 ELSE 0 END, 0
    FROM dm.loan_daily

    -- --------------------------------------------------------
    -- 1. Валидность кодов и справочных значений
    -- --------------------------------------------------------
    UNION ALL
    SELECT 'validity', 'contracts.status', COUNT(*), 0
    FROM src.contracts
    WHERE status NOT IN ('active', 'closed', 'defaulted')

    UNION ALL
    SELECT 'validity', 'contracts.currency_code', COUNT(*), 0
    FROM src.contracts
    WHERE currency_code NOT IN ('RUB', 'USD')

    UNION ALL
    SELECT 'validity', 'products.currency_code', COUNT(*), 0
    FROM src.products
    WHERE currency_code NOT IN ('RUB', 'USD')

    UNION ALL
    SELECT 'validity', 'products.product_group', COUNT(*), 0
    FROM src.products
    WHERE product_group NOT IN ('MORTGAGE', 'CONSUMER', 'CARD', 'SME_LOAN')

    UNION ALL
    SELECT 'validity', 'payments.payment_status', COUNT(*), 0
    FROM src.payments
    WHERE payment_status NOT IN ('processed', 'pending', 'reversed')

    UNION ALL
    SELECT 'validity', 'collections.stage', COUNT(*), 0
    FROM src.collections
    WHERE stage NOT IN ('soft', 'hard', 'legal')

    UNION ALL
    SELECT 'validity', 'collections.contact_result', COUNT(*), 0
    FROM src.collections
    WHERE contact_result NOT IN ('promise_to_pay', 'partial_payment',
                                 'refused', 'no_contact', 'in_progress')

    UNION ALL
    SELECT 'validity', 'gl_balances.gl_account', COUNT(*), 0
    FROM src.gl_balances
    WHERE gl_account NOT IN ('30101', '30102')

    UNION ALL
    SELECT 'validity', 'clients.source_system', COUNT(*), 0
    FROM src.clients
    WHERE source_system NOT IN ('CRM', 'ABS', 'LOAN')

    UNION ALL
    SELECT 'validity', 'clients.segment', COUNT(*), 0
    FROM src.clients
    WHERE segment NOT IN ('RETAIL', 'MASS', 'AFFLUENT', 'SME')

    UNION ALL
    SELECT 'validity', 'dim_client.customer_bk_format', COUNT(*), 0
    FROM dds.dim_client
    WHERE customer_bk !~ '^C-[0-9]{5}$'

    UNION ALL
    SELECT 'validity', 'dim_product.vs_src_products', COUNT(*), 0
    FROM src.products p
    FULL OUTER JOIN dds.dim_product d ON d.product_id = p.product_id
    WHERE p.product_id IS NULL
       OR d.product_id IS NULL
       OR p.product_name  IS DISTINCT FROM d.product_name
       OR p.product_group IS DISTINCT FROM d.product_group
       OR p.currency_code IS DISTINCT FROM d.currency_code
       OR p.base_rate     IS DISTINCT FROM d.base_rate

    UNION ALL
    SELECT 'validity', 'dim_branch.vs_src_branches', COUNT(*), 0
    FROM src.branches b
    FULL OUTER JOIN dds.dim_branch d ON d.branch_id = b.branch_id
    WHERE b.branch_id IS NULL
       OR d.branch_id IS NULL
       OR b.branch_name IS DISTINCT FROM d.branch_name
       OR b.region_code IS DISTINCT FROM d.region_code

    UNION ALL
    SELECT 'validity', 'dim_contract.vs_src_contracts', COUNT(*), 0
    FROM src.contracts c
    FULL OUTER JOIN dds.dim_contract d ON d.contract_id = c.contract_id
    WHERE c.contract_id IS NULL
       OR d.contract_id IS NULL
       OR c.contract_number IS DISTINCT FROM d.contract_number
       OR c.client_id       IS DISTINCT FROM d.client_id
       OR c.status          IS DISTINCT FROM d.status
       OR c.loan_amount     IS DISTINCT FROM d.loan_amount

    -- --------------------------------------------------------
    -- 2. Полнота обязательных полей витрины
    -- --------------------------------------------------------
    UNION ALL
    SELECT 'completeness', 'dm.loan_daily.key_nulls', COUNT(*), 0
    FROM dm.loan_daily
    WHERE report_date IS NULL
       OR contract_id IS NULL
       OR client_id IS NULL
       OR product_id IS NULL
       OR branch_id IS NULL
       OR balance_amount IS NULL

    UNION ALL
    SELECT 'completeness', 'dim_client.without_current_version', COUNT(*), 0
    FROM (
        SELECT customer_bk
        FROM dds.dim_client
        GROUP BY customer_bk
        HAVING COUNT(*) FILTER (WHERE is_current) <> 1
    ) t

    -- --------------------------------------------------------
    -- 3. Диапазоны и неотрицательные суммы
    -- --------------------------------------------------------
    UNION ALL
    SELECT 'range', 'daily_balances.balance_amount_negative', COUNT(*), 0
    FROM src.daily_balances
    WHERE balance_amount < 0

    UNION ALL
    SELECT 'range', 'abs_balances.balance_amount_negative', COUNT(*), 0
    FROM src.abs_balances
    WHERE balance_amount < 0

    UNION ALL
    SELECT 'range', 'dm.loan_daily.balance_amount_negative', COUNT(*), 0
    FROM dm.loan_daily
    WHERE balance_amount < 0

    UNION ALL
    SELECT 'range', 'contracts.loan_amount_non_positive', COUNT(*), 0
    FROM src.contracts
    WHERE loan_amount <= 0

    UNION ALL
    SELECT 'range', 'payments.amount_non_positive', COUNT(*), 0
    FROM src.payments
    WHERE amount <= 0

    UNION ALL
    SELECT 'range', 'daily_balances.overdue_negative', COUNT(*), 0
    FROM src.daily_balances
    WHERE overdue_days < 0 OR overdue_amount < 0

    UNION ALL
    SELECT 'range', 'dm.loan_daily.overdue_negative', COUNT(*), 0
    FROM dm.loan_daily
    WHERE overdue_days < 0 OR overdue_amount < 0

    UNION ALL
    SELECT 'range', 'daily_balances.interest_rate_out_of_range', COUNT(*), 0
    FROM src.daily_balances
    WHERE interest_rate < 10 OR interest_rate > 20

    UNION ALL
    SELECT 'range', 'contracts.issue_date_in_future', COUNT(*), 0
    FROM src.contracts
    WHERE issue_date > DATE '2026-08-31'

    -- --------------------------------------------------------
    -- 4. Уникальность зерна и ключей
    -- --------------------------------------------------------
    UNION ALL
    SELECT 'uniqueness', 'daily_balances.grain_duplicates', COUNT(*), 0
    FROM (
        SELECT balance_date, contract_id
        FROM src.daily_balances
        GROUP BY balance_date, contract_id
        HAVING COUNT(*) > 1
    ) t

    UNION ALL
    SELECT 'uniqueness', 'abs_balances.grain_duplicates', COUNT(*), 0
    FROM (
        SELECT balance_date, contract_id
        FROM src.abs_balances
        GROUP BY balance_date, contract_id
        HAVING COUNT(*) > 1
    ) t

    UNION ALL
    SELECT 'uniqueness', 'collections.contract_duplicates', COUNT(*), 0
    FROM (
        SELECT contract_id
        FROM src.collections
        GROUP BY contract_id
        HAVING COUNT(*) > 1
    ) t

    UNION ALL
    SELECT 'uniqueness', 'gl_balances.grain_duplicates', COUNT(*), 0
    FROM (
        SELECT gl_date, contract_id, gl_account
        FROM src.gl_balances
        GROUP BY gl_date, contract_id, gl_account
        HAVING COUNT(*) > 1
    ) t

    UNION ALL
    SELECT 'uniqueness', 'contracts.contract_number_duplicates', COUNT(*), 0
    FROM (
        SELECT contract_number
        FROM src.contracts
        GROUP BY contract_number
        HAVING COUNT(*) > 1
    ) t

    UNION ALL
    SELECT 'uniqueness', 'dim_client.multiple_current_versions', COUNT(*), 0
    FROM (
        SELECT customer_bk
        FROM dds.dim_client
        WHERE is_current
        GROUP BY customer_bk
        HAVING COUNT(*) > 1
    ) t

    -- Учебный дефект: дубли contract_id % 503 = 0 -> 9 contract_id.
    UNION ALL
    SELECT 'uniqueness', 'dm.loan_daily.grain_duplicates', COUNT(*), 9
    FROM (
        SELECT report_date, contract_id
        FROM dm.loan_daily
        GROUP BY report_date, contract_id
        HAVING COUNT(*) > 1
    ) t

    -- --------------------------------------------------------
    -- 5. Ссылочная целостность (orphan-записи; FK в DDL нет)
    -- --------------------------------------------------------
    -- Учебный orphan: contract_id = 900001 -> client_id = 999999.
    UNION ALL
    SELECT 'referential', 'contracts.client_id_orphans', COUNT(*), 1
    FROM src.contracts c
    LEFT JOIN src.clients cl ON cl.client_id = c.client_id
    WHERE cl.client_id IS NULL

    UNION ALL
    SELECT 'referential', 'contracts.product_id_orphans', COUNT(*), 0
    FROM src.contracts c
    LEFT JOIN src.products p ON p.product_id = c.product_id
    WHERE p.product_id IS NULL

    UNION ALL
    SELECT 'referential', 'contracts.branch_id_orphans', COUNT(*), 0
    FROM src.contracts c
    LEFT JOIN src.branches b ON b.branch_id = c.branch_id
    WHERE b.branch_id IS NULL

    UNION ALL
    SELECT 'referential', 'payments.contract_id_orphans', COUNT(*), 0
    FROM src.payments p
    LEFT JOIN src.contracts c ON c.contract_id = p.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'daily_balances.contract_id_orphans', COUNT(*), 0
    FROM src.daily_balances d
    LEFT JOIN src.contracts c ON c.contract_id = d.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'abs_balances.contract_id_orphans', COUNT(*), 0
    FROM src.abs_balances a
    LEFT JOIN src.contracts c ON c.contract_id = a.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'collections.contract_id_orphans', COUNT(*), 0
    FROM src.collections cl
    LEFT JOIN src.contracts c ON c.contract_id = cl.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'gl_balances.contract_id_orphans', COUNT(*), 0
    FROM src.gl_balances g
    LEFT JOIN src.contracts c ON c.contract_id = g.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'contract_versions.contract_id_orphans', COUNT(*), 0
    FROM src.contract_versions v
    LEFT JOIN src.contracts c ON c.contract_id = v.contract_id
    WHERE c.contract_id IS NULL

    UNION ALL
    SELECT 'referential', 'dim_client.source_client_id_orphans', COUNT(*), 0
    FROM dds.dim_client dc
    LEFT JOIN src.clients cl ON cl.client_id = dc.source_client_id
    WHERE cl.client_id IS NULL

    UNION ALL
    SELECT 'referential', 'dim_contract.contract_id_orphans', COUNT(*), 0
    FROM dds.dim_contract dc
    LEFT JOIN src.contracts c ON c.contract_id = dc.contract_id
    WHERE c.contract_id IS NULL

    -- Учебный orphan: contract_id = 900001 проброшен в DDS.
    UNION ALL
    SELECT 'referential', 'dim_contract.client_id_orphans', COUNT(*), 1
    FROM dds.dim_contract dc
    LEFT JOIN src.clients cl ON cl.client_id = dc.client_id
    WHERE cl.client_id IS NULL

    -- --------------------------------------------------------
    -- 6. Согласованность слоёв и сверки (2026-08-31)
    -- --------------------------------------------------------
    -- Учебный дефект: удалены строки contract_id % 257 = 0 -> 19 пропусков.
    UNION ALL
    SELECT 'consistency', 'mart_missing_vs_daily_balances', COUNT(*), 19
    FROM src.daily_balances d
    WHERE d.balance_date = DATE '2026-08-31'
      AND NOT EXISTS (
          SELECT 1
          FROM dm.loan_daily m
          WHERE m.report_date = DATE '2026-08-31'
            AND m.contract_id = d.contract_id
      )

    UNION ALL
    SELECT 'consistency', 'mart_extra_vs_daily_balances', COUNT(*), 0
    FROM dm.loan_daily m
    WHERE m.report_date = DATE '2026-08-31'
      AND NOT EXISTS (
          SELECT 1
          FROM src.daily_balances d
          WHERE d.balance_date = DATE '2026-08-31'
            AND d.contract_id = m.contract_id
      )

    -- Учебный дефект: +250 для contract_id % 113 = 0 -> 44 договора.
    UNION ALL
    SELECT 'consistency', 'abs_vs_daily_balance_mismatch', COUNT(*), 44
    FROM src.daily_balances d
    JOIN src.abs_balances a
      ON a.contract_id = d.contract_id
     AND a.balance_date = DATE '2026-08-31'
    WHERE d.balance_date = DATE '2026-08-31'
      AND a.balance_amount <> d.balance_amount

    -- Учебные дефекты: 19 пропусков + 9 дублей + 44 расхождения ABS = 72.
    -- (TODO: подтвердить 72 при первом запуске Docker.)
    UNION ALL
    SELECT 'consistency', 'mart_vs_abs_reconciliation', COUNT(*), 72
    FROM (
        WITH latest AS (
            SELECT MAX(balance_date) AS d FROM src.abs_balances
        ),
        mart AS (
            SELECT m.contract_id,
                   COUNT(*)            AS rows_cnt,
                   MAX(m.balance_amount) AS mart_amount
            FROM dm.loan_daily m
            CROSS JOIN latest l
            WHERE m.report_date = l.d
            GROUP BY m.contract_id
        ),
        abs AS (
            SELECT a.contract_id, a.balance_amount AS abs_amount
            FROM src.abs_balances a
            CROSS JOIN latest l
            WHERE a.balance_date = l.d
        )
        SELECT COALESCE(m.contract_id, a.contract_id) AS contract_id
        FROM mart m
        FULL OUTER JOIN abs a ON a.contract_id = m.contract_id
        WHERE m.contract_id IS NULL
           OR a.contract_id IS NULL
           OR m.rows_cnt <> 1
           OR m.mart_amount <> a.abs_amount
    ) t

    -- Учебный дефект: GL vs ABS = 45 (25 договоров % 197 + 20 договоров % 241).
    UNION ALL
    SELECT 'consistency', 'gl_vs_abs_mismatch', COUNT(*), 45
    FROM src.gl_balances g
    JOIN src.abs_balances a
      ON a.contract_id = g.contract_id
     AND a.balance_date = DATE '2026-08-31'
    WHERE g.gl_date = DATE '2026-08-31'
      AND g.balance_amount <> a.balance_amount

    -- Учебный дефект: GL vs daily = 89 = 44 (% 113) + 25 (% 197) + 20 (% 241).
    UNION ALL
    SELECT 'consistency', 'gl_vs_daily_mismatch', COUNT(*), 89
    FROM src.gl_balances g
    JOIN src.daily_balances d
      ON d.contract_id = g.contract_id
     AND d.balance_date = DATE '2026-08-31'
    WHERE g.gl_date = DATE '2026-08-31'
      AND g.balance_amount <> d.balance_amount

    UNION ALL
    SELECT 'consistency', 'dm.loan_daily.unexpected_report_date', COUNT(*), 0
    FROM dm.loan_daily
    WHERE report_date <> DATE '2026-08-31'

    UNION ALL
    SELECT 'consistency', 'dim_client.scd2_invalid', COUNT(*), 0
    FROM dds.dim_client
    WHERE valid_to < valid_from
       OR is_current <> (valid_to = DATE '9999-12-31')

    UNION ALL
    SELECT 'consistency', 'dim_contract.scd2_invalid', COUNT(*), 0
    FROM dds.dim_contract
    WHERE valid_to < valid_from
       OR is_current <> (valid_to = DATE '9999-12-31')
)
SELECT check_category,
       check_name,
       violations,
       expected,
       CASE
           WHEN violations = expected AND violations = 0 THEN 'OK'
           WHEN violations = expected THEN 'KNOWN_DEFECT'
           ELSE 'UNEXPECTED'
       END AS status
FROM checks
ORDER BY check_category, check_name;
