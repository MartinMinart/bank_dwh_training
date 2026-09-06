-- BANK DWH TRAINING — ANSWERS
-- Не открывай этот файл до самостоятельной попытки.

-- 1
SELECT contract_id, contract_number, loan_amount, status
FROM src.contracts
WHERE status = 'active';

-- 2
SELECT contract_id, contract_number, loan_amount
FROM src.contracts
WHERE issue_date >= DATE '2026-01-01'
  AND issue_date <  DATE '2027-01-01'
  AND loan_amount > 1000000;

-- 3
SELECT product_id, COUNT(*) AS contracts_count, SUM(loan_amount) AS total_amount
FROM src.contracts
GROUP BY product_id
ORDER BY total_amount DESC;

-- 4
SELECT branch_id, SUM(loan_amount) AS total_amount
FROM src.contracts
GROUP BY branch_id
HAVING SUM(loan_amount) > 300000000
ORDER BY total_amount DESC;

-- 5
SELECT c.contract_number, cl.full_name, p.product_name
FROM src.contracts c
JOIN src.clients cl ON cl.client_id = c.client_id
JOIN src.products p ON p.product_id = c.product_id;

-- 6
SELECT contract_id, overdue_days,
       CASE
         WHEN overdue_days = 0 THEN 'CURRENT'
         WHEN overdue_days < 30 THEN 'NPL_1_29'
         WHEN overdue_days < 60 THEN 'NPL_30_59'
         WHEN overdue_days < 90 THEN 'NPL_60_89'
         ELSE 'NPL_90+'
       END AS npl_category
FROM src.daily_balances
WHERE balance_date = DATE '2026-08-31';

-- 7
WITH monthly AS (
  SELECT date_trunc('month', issue_date)::date AS month,
         SUM(loan_amount) AS total_amount
  FROM src.contracts
  GROUP BY 1
),
avg_month AS (
  SELECT AVG(total_amount) AS avg_amount FROM monthly
)
SELECT m.*
FROM monthly m
CROSS JOIN avg_month a
WHERE m.total_amount > a.avg_amount
ORDER BY m.month;

-- 8
WITH monthly AS (
  SELECT date_trunc('month', issue_date)::date AS month,
         branch_id,
         SUM(loan_amount) AS total_amount
  FROM src.contracts
  GROUP BY 1,2
)
SELECT *,
       RANK() OVER (PARTITION BY month ORDER BY total_amount DESC) AS branch_rank
FROM monthly
ORDER BY month, branch_rank;

-- 9
WITH monthly AS (
  SELECT date_trunc('month', issue_date)::date AS month,
         branch_id,
         SUM(loan_amount) AS total_amount
  FROM src.contracts
  GROUP BY 1,2
),
ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY month ORDER BY total_amount DESC, branch_id) AS rn
  FROM monthly
)
SELECT *
FROM ranked
WHERE rn <= 3;

-- 10
WITH monthly AS (
  SELECT date_trunc('month', issue_date)::date AS month,
         branch_id,
         SUM(loan_amount) AS total_amount
  FROM src.contracts
  GROUP BY 1,2
)
SELECT *,
       LAG(total_amount) OVER (PARTITION BY branch_id ORDER BY month) AS prev_amount
FROM monthly;

-- 11
WITH monthly AS (
  SELECT date_trunc('month', issue_date)::date AS month,
         branch_id,
         SUM(loan_amount) AS total_amount
  FROM src.contracts
  GROUP BY 1,2
)
SELECT *,
       SUM(total_amount) OVER (PARTITION BY branch_id ORDER BY month) AS cumulative_amount
FROM monthly;

-- 12
WITH ranked AS (
  SELECT *,
         ROW_NUMBER() OVER (
           PARTITION BY contract_id
           ORDER BY version_date DESC, load_date DESC
         ) AS rn
  FROM src.contract_versions
)
SELECT contract_id, contract_number, client_id, status, loan_amount,
       version_date, load_date
FROM ranked
WHERE rn = 1;

-- 13
SELECT DISTINCT ON (contract_id)
       contract_id, payment_id, payment_date, amount
FROM src.payments
WHERE payment_status = 'processed'
ORDER BY contract_id, payment_date DESC, payment_id DESC;

-- 14
SELECT s.contract_id, s.contract_number
FROM src.contracts s
LEFT JOIN dm.loan_daily m
  ON m.contract_id = s.contract_id
 AND m.report_date = DATE '2026-08-31'
WHERE m.contract_id IS NULL;

-- 15
WITH mart AS (
  SELECT report_date, contract_id, SUM(balance_amount) AS balance_amount
  FROM dm.loan_daily
  GROUP BY 1,2
)
SELECT COALESCE(a.contract_id, m.contract_id) AS contract_id,
       a.balance_amount AS abs_balance,
       m.balance_amount AS mart_balance,
       COALESCE(a.balance_amount,0) - COALESCE(m.balance_amount,0) AS diff
FROM src.abs_balances a
FULL JOIN mart m
  ON m.contract_id = a.contract_id
 AND m.report_date = a.balance_date
WHERE COALESCE(a.balance_amount,0) <> COALESCE(m.balance_amount,0);

-- 16
SELECT c.contract_id, c.client_id
FROM src.contracts c
LEFT JOIN src.clients cl ON cl.client_id = c.client_id
WHERE cl.client_id IS NULL;

-- 17
SELECT report_date, contract_id, COUNT(*) AS cnt
FROM dm.loan_daily
GROUP BY 1,2
HAVING COUNT(*) > 1;

-- 18
SELECT balance_date, contract_id, COUNT(*) AS cnt
FROM src.daily_balances
GROUP BY 1,2
HAVING COUNT(*) > 1;

-- 19
SELECT
  (SELECT SUM(balance_amount) FROM src.abs_balances
   WHERE balance_date = DATE '2026-08-31') AS abs_total,
  (SELECT SUM(balance_amount) FROM dm.loan_daily
   WHERE report_date = DATE '2026-08-31') AS mart_total;

-- 20
WITH dq AS (
  SELECT
    COUNT(*) AS row_count,
    COUNT(*) FILTER (WHERE contract_id IS NULL) AS null_contract_id,
    COUNT(*) - COUNT(DISTINCT (report_date, contract_id)) AS duplicate_rows,
    COUNT(*) FILTER (WHERE balance_amount < 0) AS negative_balance
  FROM dm.loan_daily
),
orphans AS (
  SELECT COUNT(*) AS orphan_contracts
  FROM src.contracts c
  LEFT JOIN src.clients cl ON cl.client_id = c.client_id
  WHERE cl.client_id IS NULL
)
SELECT * FROM dq CROSS JOIN orphans;

-- 21
SELECT cl.segment,
       COUNT(DISTINCT cl.client_id) AS clients_count,
       SUM(b.balance_amount) AS active_balance
FROM src.daily_balances b
JOIN src.contracts c ON c.contract_id = b.contract_id
JOIN src.clients cl ON cl.client_id = c.client_id
WHERE b.balance_date = DATE '2026-08-31'
  AND c.status = 'active'
GROUP BY cl.segment
ORDER BY active_balance DESC;

-- 22
SELECT cl.segment,
       SUM(m.balance_amount * m.interest_rate)
       / NULLIF(SUM(m.balance_amount),0) AS weighted_avg_rate
FROM dm.loan_daily m
JOIN src.clients cl ON cl.client_id = m.client_id
GROUP BY cl.segment;

-- 23
SELECT customer_sk, customer_bk, full_name, segment, region_code
FROM dds.dim_client
WHERE valid_from <= DATE '2026-05-31'
  AND valid_to   >= DATE '2026-05-31'
ORDER BY customer_bk;

-- 24
SELECT *
FROM dds.dim_client
WHERE is_current;

-- 25
SELECT c.contract_id, c.issue_date, c.client_id,
       dc.customer_sk, dc.full_name, dc.valid_from, dc.valid_to
FROM src.contracts c
JOIN dds.dim_client dc
  ON dc.source_client_id = c.client_id
 AND c.issue_date >= dc.valid_from
 AND c.issue_date <= dc.valid_to;

-- 26
SELECT
  b.balance_date AS report_date,
  b.contract_id,
  c.client_id,
  c.product_id,
  c.branch_id,
  b.balance_amount,
  b.overdue_days,
  b.overdue_amount,
  CASE
    WHEN b.overdue_days = 0 THEN 'CURRENT'
    WHEN b.overdue_days < 30 THEN 'NPL_1_29'
    WHEN b.overdue_days < 60 THEN 'NPL_30_59'
    WHEN b.overdue_days < 90 THEN 'NPL_60_89'
    ELSE 'NPL_90+'
  END AS npl_category
FROM src.daily_balances b
JOIN src.contracts c ON c.contract_id = b.contract_id
WHERE b.balance_date = DATE '2026-08-31';

-- 27
WITH x AS (
  SELECT branch_id,
         COUNT(*) AS contracts_count,
         SUM(balance_amount) AS total_balance,
         SUM(overdue_amount) AS overdue_amount,
         SUM(balance_amount) FILTER (WHERE overdue_days >= 90) AS npl90_balance
  FROM src.daily_balances
  WHERE balance_date = DATE '2026-08-31'
  GROUP BY branch_id
)
SELECT *,
       100.0 * npl90_balance / NULLIF(total_balance,0) AS npl90_share_pct
FROM x
ORDER BY total_balance DESC;

-- 28
-- Wrong: direct JOIN multiplies one mart row by every matching payment.
SELECT SUM(m.balance_amount) AS WRONG_TOTAL
FROM dm.loan_daily m
JOIN src.payments p ON p.contract_id = m.contract_id
WHERE m.report_date = DATE '2026-08-31';

-- Correct: aggregate payments to contract grain first, or don't join if payments
-- are not needed for the metric.
WITH payments_by_contract AS (
  SELECT contract_id, SUM(amount) AS paid_amount
  FROM src.payments
  WHERE payment_status = 'processed'
  GROUP BY contract_id
)
SELECT SUM(m.balance_amount) AS balance_total,
       SUM(COALESCE(p.paid_amount,0)) AS paid_total
FROM dm.loan_daily m
LEFT JOIN payments_by_contract p ON p.contract_id = m.contract_id
WHERE m.report_date = DATE '2026-08-31';

-- 29
EXPLAIN (ANALYZE, BUFFERS)
SELECT contract_id, COUNT(*), SUM(amount)
FROM src.payments
WHERE payment_date >= DATE '2026-01-01'
  AND payment_date <  DATE '2026-09-01'
  AND payment_status = 'processed'
GROUP BY contract_id;

-- 30
WITH monthly AS (
  SELECT
    date_trunc('month', c.issue_date)::date AS month,
    c.branch_id,
    COUNT(*) AS contracts_count,
    SUM(c.loan_amount) AS total_amount
  FROM src.contracts c
  WHERE c.issue_date >= DATE '2026-01-01'
    AND c.issue_date <  DATE '2027-01-01'
    AND c.status IN ('active','closed')
  GROUP BY 1,2
),
calc AS (
  SELECT *,
         RANK() OVER (PARTITION BY month ORDER BY total_amount DESC) AS branch_rank,
         SUM(total_amount) OVER (PARTITION BY month) AS month_total,
         LAG(total_amount) OVER (PARTITION BY branch_id ORDER BY month) AS prev_amount
  FROM monthly
)
SELECT month, branch_id, contracts_count, total_amount, branch_rank,
       ROUND(100.0 * total_amount / NULLIF(month_total,0),2) AS share_pct,
       prev_amount,
       total_amount - prev_amount AS change_amount
FROM calc
ORDER BY month, branch_rank;

-- 31. Трёхсторонняя сверка: GL vs ABS vs dm.loan_daily на 2026-08-31
WITH gl AS (
  SELECT contract_id, SUM(balance_amount) AS gl_balance
  FROM src.gl_balances
  WHERE gl_date = DATE '2026-08-31'
  GROUP BY contract_id
),
abs AS (
  SELECT contract_id, balance_amount AS abs_balance
  FROM src.abs_balances
  WHERE balance_date = DATE '2026-08-31'
),
mart AS (
  SELECT contract_id, SUM(balance_amount) AS mart_balance
  FROM dm.loan_daily
  WHERE report_date = DATE '2026-08-31'
  GROUP BY contract_id
),
reconciled AS (
  SELECT
    COALESCE(g.contract_id, a.contract_id, m.contract_id) AS contract_id,
    g.gl_balance,
    a.abs_balance,
    m.mart_balance,
    COALESCE(g.gl_balance,0) - COALESCE(a.abs_balance,0) AS diff_gl_abs,
    COALESCE(g.gl_balance,0) - COALESCE(m.mart_balance,0) AS diff_gl_mart,
    COALESCE(a.abs_balance,0) - COALESCE(m.mart_balance,0) AS diff_abs_mart
  FROM gl g
  FULL JOIN abs a ON a.contract_id = g.contract_id
  FULL JOIN mart m ON m.contract_id = COALESCE(g.contract_id, a.contract_id)
)
SELECT
  contract_id,
  gl_balance,
  abs_balance,
  mart_balance,
  CASE
    WHEN diff_gl_abs <> 0 AND diff_gl_mart <> 0 AND diff_abs_mart <> 0 THEN 'ALL_THREE'
    WHEN diff_gl_abs <> 0 AND diff_gl_mart <> 0 THEN 'GL_DIFFERS'
    WHEN diff_gl_abs <> 0 AND diff_abs_mart <> 0 THEN 'ABS_DIFFERS'
    WHEN diff_gl_mart <> 0 AND diff_abs_mart <> 0 THEN 'MART_DIFFERS'
    WHEN diff_gl_abs <> 0 THEN 'GL_VS_ABS'
    WHEN diff_gl_mart <> 0 THEN 'GL_VS_MART'
    WHEN diff_abs_mart <> 0 THEN 'ABS_VS_MART'
  END AS discrepancy_source
FROM reconciled
WHERE diff_gl_abs <> 0
   OR diff_gl_mart <> 0
   OR diff_abs_mart <> 0
ORDER BY contract_id;

-- 32. Текущий этап взыскания по каждому договору (LEFT JOIN, не у всех есть запись)
SELECT
  c.contract_id,
  c.contract_number,
  col.stage,
  col.overdue_days_at_stage,
  col.promise_to_pay_date,
  col.promise_amount,
  col.contact_result,
  col.updated_at
FROM src.contracts c
LEFT JOIN src.collections col
  ON col.contract_id = c.contract_id
ORDER BY c.contract_id;

-- 33. Договоры с просроченным promise_to_pay_date, но без платёжа после этой даты
SELECT
  col.contract_id,
  col.promise_to_pay_date,
  col.promise_amount,
  col.contact_result
FROM src.collections col
WHERE col.promise_to_pay_date < DATE '2026-08-31'
  AND NOT EXISTS (
    SELECT 1
    FROM src.payments p
    WHERE p.contract_id = col.contract_id
      AND p.payment_status = 'processed'
      AND p.payment_date >= col.promise_to_pay_date
  )
ORDER BY col.contract_id;

-- 34. Неявное приведение типов: индекс не используется
-- Плохой вариант (implicit cast): индекс idx_payments_contract_date НЕ используется
EXPLAIN (ANALYZE, BUFFERS)
SELECT contract_id, COUNT(*), SUM(amount)
FROM src.payments
WHERE contract_id = '1234'  -- string literal vs bigint column
  AND payment_date >= DATE '2026-01-01'
  AND payment_status = 'processed'
GROUP BY contract_id;

-- Хороший вариант (explicit cast): индекс используется
EXPLAIN (ANALYZE, BUFFERS)
SELECT contract_id, COUNT(*), SUM(amount)
FROM src.payments
WHERE contract_id = 1234  -- bigint literal
  AND payment_date >= DATE '2026-01-01'
  AND payment_status = 'processed'
GROUP BY contract_id;

-- Объяснение:
-- В первом случае PostgreSQL неявно приводит столбец contract_id к text для сравнения
-- со строковым литералом, что делает условие несаргабельным (non-sargable).
-- Индекс на bigint не может быть использован для поиска по text-значению.
-- Явный каст литерала к bigint (или просто числовой литерал) сохраняет саргабельность.

-- 35. Скользящее среднее объёма выдач за 3 месяца по филиалу
WITH monthly AS (
  SELECT
    date_trunc('month', c.issue_date)::date AS month,
    c.branch_id,
    SUM(c.loan_amount) AS total_amount
  FROM src.contracts c
  WHERE c.issue_date >= DATE '2026-01-01'
    AND c.issue_date <  DATE '2027-01-01'
  GROUP BY 1,2
)
SELECT
  month,
  branch_id,
  total_amount,
  ROUND(
    AVG(total_amount) OVER (
      PARTITION BY branch_id
      ORDER BY month
      ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2
  ) AS moving_avg_3m
FROM monthly
ORDER BY branch_id, month;

-- 36. Топ договор по остатку в каждом сегменте: коррелированный подзапрос vs оконная функция
-- Способ 1: коррелированный подзапрос (менее эффективно на больших объёмах,
-- читаемость ниже из-за вложенности, но логика очевидна: "для каждого сегмента найди макс").
WITH seg_balances AS (
  SELECT
    cl.segment,
    b.contract_id,
    b.balance_amount
  FROM dm.loan_daily b
  JOIN src.contracts c ON c.contract_id = b.contract_id
  JOIN src.clients cl ON cl.client_id = c.client_id
  WHERE b.report_date = DATE '2026-08-31'
)
SELECT segment, contract_id, balance_amount
FROM seg_balances sb1
WHERE balance_amount = (
  SELECT MAX(balance_amount)
  FROM seg_balances sb2
  WHERE sb2.segment = sb1.segment
);

-- Способ 2: оконная функция (производительнее — один проход по данным,
-- читаемее — линейный поток, легко расширять на TOP-N).
WITH seg_balances AS (
  SELECT
    cl.segment,
    b.contract_id,
    b.balance_amount,
    ROW_NUMBER() OVER (PARTITION BY cl.segment ORDER BY b.balance_amount DESC, b.contract_id) AS rn
  FROM dm.loan_daily b
  JOIN src.contracts c ON c.contract_id = b.contract_id
  JOIN src.clients cl ON cl.client_id = c.client_id
  WHERE b.report_date = DATE '2026-08-31'
)
SELECT segment, contract_id, balance_amount
FROM seg_balances
WHERE rn = 1;

-- Разница:
-- Коррелированный подзапрос выполняется для каждой строки внешнего запроса (potentially N scans).
-- Оконная функция — один скан + сортировка/хеш по партиции, O(N log N) или O(N) с хешем.
-- На больших таблицах оконная функция существенно быстрее. Читаемость оконной выше: декларативно
-- описали "нумерация внутри сегмента", а не "фильтрация через подзапрос".
