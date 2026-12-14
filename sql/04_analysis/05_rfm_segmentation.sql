-- =============================================================================
-- 05_rfm_segmentation.sql
-- Question: Who are our best customers, and who is slipping away?
-- Why it matters: tells marketing where to spend (win back "at risk" high
-- spenders) and shows how dependent the business is on one-time buyers.
-- Techniques: CTEs, NTILE(5) scoring, CASE segment rules.
--
-- ASSUMPTIONS (flagged):
--   * Customer = customer_unique_id (A5). Delivered orders only.
--   * "Today" = the day after the last purchase in the data (2018-08-30),
--     not the real current date, because the dataset ends in 2018.
--   * Frequency: ~97% of customers bought only once, so NTILE(5) on frequency
--     would split identical "1 order" customers into different scores at
--     random. F is therefore rule-based: 1 order = 1, 2 = 3, 3 = 4, 4+ = 5.
--     R and M use NTILE(5) as normal.
-- =============================================================================

CREATE OR REPLACE VIEW analytics.customer_rfm AS
WITH ref AS (
    SELECT (MAX(order_purchase_timestamp)::date + 1) AS ref_date
    FROM analytics.order_facts
    WHERE is_delivered AND in_window
),
base AS (
    SELECT f.customer_unique_id,
           MAX(f.customer_state)                              AS customer_state,
           (SELECT ref_date FROM ref) - MAX(f.order_purchase_timestamp)::date AS recency_days,
           COUNT(*)                                           AS frequency,
           SUM(f.order_value)                                 AS monetary
    FROM analytics.order_facts f
    WHERE f.is_delivered AND f.in_window
    GROUP BY f.customer_unique_id
),
scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY recency_days DESC) AS r_score,   -- 5 = most recent
           CASE WHEN frequency >= 4 THEN 5
                WHEN frequency = 3  THEN 4
                WHEN frequency = 2  THEN 3
                ELSE 1 END                            AS f_score,
           NTILE(5) OVER (ORDER BY monetary)          AS m_score    -- 5 = highest spend
    FROM base
)
SELECT *,
       r_score::text || f_score::text || m_score::text AS rfm_code,
       CASE
           WHEN r_score >= 4 AND f_score >= 3                  THEN 'Champions'
           WHEN f_score >= 3                                   THEN 'Loyal (repeat buyers)'
           WHEN r_score >= 4 AND m_score >= 4                  THEN 'New high-value'
           WHEN r_score >= 4                                   THEN 'New low-value'
           WHEN r_score <= 2 AND m_score >= 4                  THEN 'At risk high-value'
           WHEN r_score <= 2                                   THEN 'Hibernating'
           ELSE                                                     'Needs attention'
       END AS segment
FROM scored;

-- Segment summary.
SELECT segment,
       COUNT(*)                                           AS customers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_customers,
       ROUND(SUM(monetary), 2)                            AS revenue,
       ROUND(100.0 * SUM(monetary) / SUM(SUM(monetary)) OVER (), 1) AS pct_revenue,
       ROUND(AVG(recency_days))                           AS avg_recency_days,
       ROUND(AVG(frequency), 2)                           AS avg_orders,
       ROUND(AVG(monetary), 2)                            AS avg_spend
FROM analytics.customer_rfm
GROUP BY segment
ORDER BY revenue DESC;

-- The repeat-purchase problem in one number.
SELECT ROUND(100.0 * AVG((frequency > 1)::int), 2) AS pct_customers_with_repeat_purchase
FROM analytics.customer_rfm;
