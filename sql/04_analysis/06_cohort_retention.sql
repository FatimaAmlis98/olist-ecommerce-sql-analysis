-- =============================================================================
-- 04_analysis/06_cohort_retention.sql
-- Question: Of the customers who first bought in month X, what share came
-- back in each later month?
-- Why it matters: shows whether growth comes from new customers or from
-- people returning. Olist is almost entirely acquisition-driven, which makes
-- every bad first experience (a late delivery) expensive.
-- Techniques: CTEs, MIN() OVER (PARTITION BY) for first purchase,
--             AGE()-based month offset, FIRST_VALUE() for cohort size,
--             FILTER pivot.
-- Note: "retained in month N" = made any delivered order N months after the
-- first-purchase month. Cohorts late in the window have fewer months to
-- return, so compare like with like (e.g. month 3 across cohorts).
-- =============================================================================

CREATE OR REPLACE VIEW analytics.cohort_retention AS
WITH orders AS (
    SELECT customer_unique_id,
           purchase_month,
           MIN(purchase_month) OVER (PARTITION BY customer_unique_id) AS cohort_month
    FROM analytics.order_facts
    WHERE is_delivered AND in_window
),
activity AS (
    SELECT DISTINCT
           cohort_month,
           customer_unique_id,
           (EXTRACT(YEAR  FROM AGE(purchase_month, cohort_month)) * 12
          + EXTRACT(MONTH FROM AGE(purchase_month, cohort_month)))::int AS month_number
    FROM orders
),
counts AS (
    SELECT cohort_month, month_number, COUNT(*) AS active_customers
    FROM activity
    GROUP BY cohort_month, month_number
)
SELECT cohort_month,
       month_number,
       active_customers,
       FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month ORDER BY month_number) AS cohort_size,
       ROUND(100.0 * active_customers
             / FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month ORDER BY month_number), 2)
             AS retention_pct
FROM counts;

-- Classic cohort triangle (months 0-6 as columns).
SELECT cohort_month,
       MAX(cohort_size)                                          AS cohort_size,
       MAX(retention_pct) FILTER (WHERE month_number = 1)        AS m1,
       MAX(retention_pct) FILTER (WHERE month_number = 2)        AS m2,
       MAX(retention_pct) FILTER (WHERE month_number = 3)        AS m3,
       MAX(retention_pct) FILTER (WHERE month_number = 4)        AS m4,
       MAX(retention_pct) FILTER (WHERE month_number = 5)        AS m5,
       MAX(retention_pct) FILTER (WHERE month_number = 6)        AS m6
FROM analytics.cohort_retention
GROUP BY cohort_month
ORDER BY cohort_month;
