-- =============================================================================
-- 04_analysis/07_revenue_impact.sql
-- Question: What would fixing late deliveries be worth in revenue?
-- Why it matters: turns the findings into numbers a manager can prioritise.
--
-- METHOD (all assumptions flagged; change the values in `params` to test them)
--   * Annual figures use the last 12 full months: 2017-09 to 2018-08.
--   * Two measures per scenario:
--       1. GMV de-risked  = value of orders that would no longer arrive late.
--          These orders still earn revenue today, but 62% of them get a
--          1-2 star review, which drive refunds, support cost and seller
--          ranking. Read it as "revenue exposed", not "revenue lost".
--       2. Recovered repeat revenue = late orders avoided
--          x (repeat rate after an on-time first order - after a late one)
--          x average revenue a returning customer brings in later orders.
--          This is the conservative, directly measurable gain.
--   * Repeat rates use first orders placed before 2018-03-01, so every
--     customer had at least 6 months to come back.
--   * Scenarios are "what if" targets, not forecasts. Correlation between
--     lateness and repeat purchase is not proof of causation.
-- =============================================================================

CREATE OR REPLACE VIEW analytics.revenue_impact AS
WITH params AS (
    SELECT DATE '2017-09-01' AS year_start,
           DATE '2018-09-01' AS year_end,
           DATE '2018-03-01' AS repeat_cutoff
),
-- Repeat behaviour after a customer's FIRST delivered order -------------------
first_orders AS (
    SELECT customer_unique_id, is_late, order_purchase_timestamp,
           ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY order_purchase_timestamp) AS rn,
           COUNT(*)     OVER (PARTITION BY customer_unique_id)                                  AS n_orders
    FROM analytics.order_facts
    WHERE is_delivered AND in_window
),
repeat_rates AS (
    SELECT AVG((n_orders > 1)::int) FILTER (WHERE NOT is_late) AS repeat_rate_on_time,
           AVG((n_orders > 1)::int) FILTER (WHERE is_late)     AS repeat_rate_late
    FROM first_orders, params
    WHERE rn = 1 AND order_purchase_timestamp < params.repeat_cutoff
),
repeat_value AS (
    -- Revenue from a returning customer's 2nd, 3rd... orders.
    SELECT AVG(later_revenue) AS avg_later_revenue
    FROM (
        SELECT customer_unique_id,
               SUM(order_value) - (ARRAY_AGG(order_value ORDER BY order_purchase_timestamp))[1] AS later_revenue
        FROM analytics.order_facts
        WHERE is_delivered AND in_window
        GROUP BY customer_unique_id
        HAVING COUNT(*) > 1
    ) x
),
-- Last 12 months of delivered orders, tagged with the scenario segments ------
year_orders AS (
    SELECT f.order_id, f.order_value, f.is_late, f.customer_state,
           -- Order involves a bottom-quartile seller (see 02_seller_on_time_ranking).
           EXISTS (SELECT 1 FROM clean.order_items i
                   JOIN analytics.seller_on_time s ON s.seller_id = i.seller_id
                   WHERE i.order_id = f.order_id AND s.on_time_quartile = 4) AS worst_seller,
           f.customer_state IN ('AL','BA','CE','MA','PB','PE','PI','RN','SE')    AS northeast
    FROM analytics.order_facts f, params
    WHERE f.is_delivered
      AND f.order_purchase_timestamp >= params.year_start
      AND f.order_purchase_timestamp <  params.year_end
),
baseline AS (
    SELECT COUNT(*)                                   AS orders,
           SUM(order_value)                           AS gmv,
           AVG(is_late::int)                          AS late_rate,
           SUM(is_late::int)                          AS late_orders,
           SUM(order_value) FILTER (WHERE is_late)    AS late_gmv,
           AVG(order_value) FILTER (WHERE is_late)    AS avg_late_order_value,
           AVG(is_late::int) FILTER (WHERE NOT worst_seller) AS late_rate_other_sellers,
           AVG(is_late::int) FILTER (WHERE NOT northeast)    AS late_rate_outside_ne
    FROM year_orders
),
scenarios AS (
    -- A: bottom-quartile sellers reach the late rate of all other sellers.
    SELECT 'A. Seller SLA: bottom-quartile sellers match the rest' AS scenario,
           COUNT(*) FILTER (WHERE is_late)                                       AS late_orders_now,
           GREATEST(COUNT(*) FILTER (WHERE is_late)
                    - COUNT(*) * (SELECT late_rate_other_sellers FROM baseline), 0) AS late_orders_avoided
    FROM year_orders WHERE worst_seller
    UNION ALL
    -- B: Northeast deliveries reach the late rate of the rest of Brazil.
    SELECT 'B. Northeast lanes match the rest of Brazil',
           COUNT(*) FILTER (WHERE is_late),
           GREATEST(COUNT(*) FILTER (WHERE is_late)
                    - COUNT(*) * (SELECT late_rate_outside_ne FROM baseline), 0)
    FROM year_orders WHERE northeast
    UNION ALL
    -- C: ceiling - no late deliveries at all.
    SELECT 'C. Ceiling: zero late deliveries',
           COUNT(*) FILTER (WHERE is_late),
           COUNT(*) FILTER (WHERE is_late)
    FROM year_orders
)
SELECT s.scenario,
       s.late_orders_now,
       ROUND(s.late_orders_avoided)                                         AS late_orders_avoided_per_year,
       ROUND(s.late_orders_avoided * b.avg_late_order_value, 0)             AS gmv_de_risked_per_year,
       ROUND(100.0 * s.late_orders_avoided * b.avg_late_order_value / b.gmv, 2) AS pct_of_annual_gmv,
       ROUND(100.0 * (r.repeat_rate_on_time - r.repeat_rate_late), 2)       AS repeat_gap_pct_points,
       ROUND(v.avg_later_revenue, 2)                                        AS avg_repeat_revenue,
       ROUND(s.late_orders_avoided * (r.repeat_rate_on_time - r.repeat_rate_late)
             * v.avg_later_revenue, 0)                                      AS recovered_repeat_revenue_per_year
FROM scenarios s CROSS JOIN baseline b CROSS JOIN repeat_rates r CROSS JOIN repeat_value v;

-- Context numbers for the README.
WITH f AS (
    SELECT * FROM analytics.order_facts
    WHERE is_delivered
      AND order_purchase_timestamp >= DATE '2017-09-01'
      AND order_purchase_timestamp <  DATE '2018-09-01'
)
SELECT COUNT(*)                                       AS delivered_orders_12m,
       ROUND(SUM(order_value))                        AS gmv_12m,
       SUM(is_late::int)                              AS late_orders_12m,
       ROUND(100.0 * AVG(is_late::int), 1)            AS late_rate_pct_12m,
       ROUND(SUM(order_value) FILTER (WHERE is_late)) AS late_gmv_12m
FROM f;

SELECT * FROM analytics.revenue_impact;

-- -----------------------------------------------------------------------------
-- Scenario D: win back "At risk high-value" customers (see 05_rfm_segmentation).
-- The repeat-revenue numbers above are small because only ~3% of customers ever
-- buy twice. That makes retention itself the bigger lever.
-- ASSUMPTION: a targeted campaign gets 2% of these customers to buy once more
-- (about 2/3 of the current 3% natural repeat rate). Change `uplift` to test.
-- -----------------------------------------------------------------------------
WITH params AS (SELECT 0.02 AS uplift),
seg AS (
    SELECT COUNT(*) AS customers, AVG(monetary) AS avg_past_spend
    FROM analytics.customer_rfm
    WHERE segment = 'At risk high-value'
),
repeat_orders AS (
    -- Conservative order value: what 2nd+ orders are actually worth today,
    -- not the high first-order spend of this segment.
    SELECT AVG(order_value) AS avg_repeat_order_value
    FROM (
        SELECT order_value,
               ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY order_purchase_timestamp) AS rn
        FROM analytics.order_facts
        WHERE is_delivered AND in_window
    ) x
    WHERE rn > 1
)
SELECT 'D. Win-back campaign for at-risk high-value customers' AS scenario,
       seg.customers,
       ROUND(seg.avg_past_spend, 2)                             AS avg_past_spend,
       params.uplift                                            AS assumed_conversion,
       ROUND(seg.customers * params.uplift)                     AS extra_orders,
       ROUND(r.avg_repeat_order_value, 2)                       AS value_per_extra_order,
       ROUND(seg.customers * params.uplift * r.avg_repeat_order_value, 0) AS incremental_revenue
FROM seg, params, repeat_orders r;
