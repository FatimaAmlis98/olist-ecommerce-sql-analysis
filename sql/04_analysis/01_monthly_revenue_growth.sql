-- =============================================================================
-- 04_analysis/01_monthly_revenue_growth.sql
-- Question: How is revenue trending, and how fast is it growing month to month?
-- Why it matters: sets the scale of the business, so later "revenue at risk"
-- numbers can be read as a % of something real.
-- Techniques: CTE, LAG() window for MoM growth, AVG() OVER a moving frame,
--             SUM() OVER for a running total.
-- =============================================================================

CREATE OR REPLACE VIEW analytics.monthly_revenue AS
WITH monthly AS (
    SELECT purchase_month,
           COUNT(*)                                 AS orders,
           COUNT(DISTINCT customer_unique_id)       AS customers,
           SUM(order_value)                         AS revenue,
           AVG(order_value)                         AS avg_order_value,
           AVG(is_late::int) FILTER (WHERE is_late IS NOT NULL) AS late_rate,
           AVG(review_score)                        AS avg_review
    FROM analytics.order_facts
    WHERE is_delivered       -- realized revenue only (A1)
      AND in_window          -- drop thin edge months (A4)
    GROUP BY purchase_month
)
SELECT
    purchase_month,
    orders,
    customers,
    ROUND(revenue, 2)                                              AS revenue,
    ROUND(avg_order_value, 2)                                      AS avg_order_value,
    ROUND(LAG(revenue) OVER (ORDER BY purchase_month), 2)          AS prev_month_revenue,
    -- NULLIF avoids divide-by-zero on the first month.
    ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY purchase_month))
          / NULLIF(LAG(revenue) OVER (ORDER BY purchase_month), 0), 1) AS mom_growth_pct,
    ROUND(AVG(revenue) OVER (ORDER BY purchase_month
                             ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS revenue_3m_avg,
    ROUND(SUM(revenue) OVER (ORDER BY purchase_month), 2)          AS running_revenue,
    ROUND(100.0 * late_rate, 1)                                    AS late_rate_pct,
    ROUND(avg_review, 2)                                           AS avg_review
FROM monthly;

SELECT * FROM analytics.monthly_revenue ORDER BY purchase_month;
