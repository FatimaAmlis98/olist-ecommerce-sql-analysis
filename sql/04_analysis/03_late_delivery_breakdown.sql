-- =============================================================================
-- 04_analysis/03_late_delivery_breakdown.sql
-- Question: Where are late deliveries concentrated: which customer states,
-- product categories, sellers and shipping lanes?
-- Why it matters: "8% of orders are late" is not actionable. "Orders to the
-- North-East shipped from SP are late 3x as often" is.
-- Techniques: CTEs, GROUPING SETS-style UNION, window ranking, conditional
--             aggregation with FILTER.
-- Assumption: minimum volumes (>= 100 orders per category/lane, >= 30 per
-- seller) so small groups do not dominate the ranking by chance.
-- =============================================================================

-- 3a. By customer state ------------------------------------------------------
CREATE OR REPLACE VIEW analytics.late_by_state AS
SELECT customer_state,
       COUNT(*)                                       AS delivered_orders,
       SUM(is_late::int)                              AS late_orders,
       ROUND(100.0 * AVG(is_late::int), 1)            AS late_rate_pct,
       ROUND(AVG(delivery_days), 1)                   AS avg_delivery_days,
       ROUND(AVG(review_score), 2)                    AS avg_review,
       ROUND(SUM(order_value), 2)                     AS revenue,
       RANK() OVER (ORDER BY AVG(is_late::int) DESC)  AS late_rank
FROM analytics.order_facts
WHERE is_delivered AND in_window
GROUP BY customer_state;

SELECT * FROM analytics.late_by_state ORDER BY late_rank;

-- 3b. By product category ----------------------------------------------------
CREATE OR REPLACE VIEW analytics.late_by_category AS
WITH cat_orders AS (
    SELECT DISTINCT category, order_id, is_late, review_score
    FROM analytics.item_facts
    WHERE is_delivered AND in_window
)
SELECT category,
       COUNT(*)                                       AS delivered_orders,
       SUM(is_late::int)                              AS late_orders,
       ROUND(100.0 * AVG(is_late::int), 1)            AS late_rate_pct,
       ROUND(AVG(review_score), 2)                    AS avg_review,
       RANK() OVER (ORDER BY AVG(is_late::int) DESC)  AS late_rank
FROM cat_orders
GROUP BY category
HAVING COUNT(*) >= 100;

SELECT * FROM analytics.late_by_category ORDER BY late_rank LIMIT 15;

-- 3c. By seller (worst 20 by number of late orders) ---------------------------
SELECT seller_id, seller_state, delivered_orders, late_orders, on_time_pct, avg_review
FROM analytics.seller_on_time
ORDER BY late_orders DESC
LIMIT 20;

-- 3d. By shipping lane: seller region -> customer region ----------------------
-- Brazil's 5 macro-regions. Same-state vs cross-state shows whether distance
-- or seller behaviour is the bigger driver.
CREATE OR REPLACE VIEW analytics.late_by_lane AS
WITH region_map(state, region) AS (
    VALUES ('AC','North'),('AP','North'),('AM','North'),('PA','North'),('RO','North'),('RR','North'),('TO','North'),
           ('AL','Northeast'),('BA','Northeast'),('CE','Northeast'),('MA','Northeast'),('PB','Northeast'),
           ('PE','Northeast'),('PI','Northeast'),('RN','Northeast'),('SE','Northeast'),
           ('DF','Center-West'),('GO','Center-West'),('MT','Center-West'),('MS','Center-West'),
           ('ES','Southeast'),('MG','Southeast'),('RJ','Southeast'),('SP','Southeast'),
           ('PR','South'),('RS','South'),('SC','South')
),
lane_orders AS (
    SELECT DISTINCT i.order_id, i.seller_state, i.customer_state, i.is_late, i.review_score
    FROM analytics.item_facts i
    WHERE i.is_delivered AND i.in_window
)
SELECT sr.region                                         AS seller_region,
       cr.region                                         AS customer_region,
       COUNT(*)                                          AS delivered_orders,
       ROUND(100.0 * AVG(lo.is_late::int), 1)            AS late_rate_pct,
       ROUND(100.0 * AVG((lo.seller_state = lo.customer_state)::int), 1) AS same_state_pct,
       ROUND(AVG(lo.review_score), 2)                    AS avg_review
FROM lane_orders lo
JOIN region_map sr ON sr.state = lo.seller_state
JOIN region_map cr ON cr.state = lo.customer_state
GROUP BY sr.region, cr.region
HAVING COUNT(*) >= 100;

SELECT * FROM analytics.late_by_lane ORDER BY late_rate_pct DESC;
