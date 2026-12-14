-- =============================================================================
-- 04_analysis/02_seller_on_time_ranking.sql
-- Question: Which sellers deliver on time, and how do they rank?
-- Why it matters: sellers control the first leg (handing the parcel to the
-- carrier). If a small group of sellers causes most late orders, fixing them
-- is cheaper than fixing the whole logistics network.
-- Techniques: CTE, RANK(), PERCENT_RANK(), NTILE(4) quartiles, share of total
--             with SUM() OVER ().
-- Assumption: only sellers with >= 30 delivered orders are ranked, so a
-- seller with 2 orders and 0 late does not top the list by luck.
-- =============================================================================

CREATE OR REPLACE VIEW analytics.seller_on_time AS
WITH seller_orders AS (
    -- One row per (seller, order): an order with 3 items from the same seller
    -- counts once.
    SELECT DISTINCT seller_id, seller_state, order_id, is_late, delay_days, review_score
    FROM analytics.item_facts
    WHERE is_delivered AND in_window
),
seller_stats AS (
    SELECT seller_id,
           seller_state,
           COUNT(*)                                       AS delivered_orders,
           SUM(is_late::int)                              AS late_orders,
           AVG((NOT is_late)::int)                        AS on_time_rate,
           AVG(delay_days) FILTER (WHERE is_late)         AS avg_days_late_when_late,
           AVG(review_score)                              AS avg_review
    FROM seller_orders
    GROUP BY seller_id, seller_state
    HAVING COUNT(*) >= 30
)
SELECT
    seller_id,
    seller_state,
    delivered_orders,
    late_orders,
    ROUND(100.0 * on_time_rate, 1)                                    AS on_time_pct,
    ROUND(avg_days_late_when_late, 1)                                 AS avg_days_late_when_late,
    ROUND(avg_review, 2)                                              AS avg_review,
    RANK()         OVER (ORDER BY on_time_rate DESC, delivered_orders DESC) AS on_time_rank,
    ROUND(PERCENT_RANK() OVER (ORDER BY on_time_rate)::numeric, 3)    AS on_time_percentile,
    NTILE(4)       OVER (ORDER BY on_time_rate DESC)                  AS on_time_quartile,  -- 1 = best
    ROUND(100.0 * late_orders / SUM(late_orders) OVER (), 2)          AS share_of_all_late_pct
FROM seller_stats;

-- Top 10 and bottom 10 sellers.
(SELECT 'best' AS grp, * FROM analytics.seller_on_time ORDER BY on_time_rank LIMIT 10)
UNION ALL
(SELECT 'worst', * FROM analytics.seller_on_time ORDER BY on_time_rank DESC LIMIT 10);

-- How concentrated is the problem? Late orders by seller quartile.
SELECT on_time_quartile,
       COUNT(*)                                   AS sellers,
       SUM(delivered_orders)                      AS delivered_orders,
       SUM(late_orders)                           AS late_orders,
       ROUND(100.0 * SUM(late_orders) / SUM(delivered_orders), 1) AS late_rate_pct,
       ROUND(SUM(share_of_all_late_pct), 1)       AS share_of_ranked_late_pct,
       ROUND(AVG(avg_review), 2)                  AS avg_review
FROM analytics.seller_on_time
GROUP BY on_time_quartile
ORDER BY on_time_quartile;
