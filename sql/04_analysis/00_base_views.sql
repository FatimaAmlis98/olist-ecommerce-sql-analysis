-- =============================================================================
-- 04_analysis/00_base_views.sql
-- Two reusable "fact" views that every analysis query builds on. Defining
-- metrics ONCE here means "late", "revenue" and "review score" mean exactly
-- the same thing in every query and in Power BI.
--
-- ASSUMPTIONS (flagged):
--   A1 Revenue = item price + freight for orders with status 'delivered'
--      (gross merchandise value the customer paid). It is not Olist's own
--      take-rate revenue, which the dataset does not include.
--   A2 Late = delivered to customer on a later CALENDAR DAY than the
--      estimated delivery date. Estimated dates have no time (00:00:00),
--      so comparing timestamps would mark same-day deliveries as late.
--   A3 Review = the LATEST review per order (547 orders have more than one).
--   A4 Analysis window = purchases from 2017-01-01 to 2018-08-31. Months
--      outside it have fewer than 400 orders and distort trends (dq T07).
--   A5 A "customer" is customer_unique_id. customer_id changes every order.
-- =============================================================================

-- Latest review per order (A3). ROW_NUMBER picks one row per order.
CREATE OR REPLACE VIEW analytics.order_review AS
SELECT order_id, review_score, review_creation_date
FROM (
    SELECT r.*,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC, review_answer_timestamp DESC NULLS LAST) AS rn
    FROM clean.order_reviews r
) x
WHERE rn = 1;

-- One row per order.
CREATE OR REPLACE VIEW analytics.order_facts AS
WITH items AS (
    SELECT order_id,
           COUNT(*)                  AS items_count,
           COUNT(DISTINCT seller_id) AS sellers_count,
           SUM(price)                AS items_value,
           SUM(freight_value)        AS freight_value
    FROM clean.order_items
    GROUP BY order_id
)
SELECT
    o.order_id,
    o.customer_id,
    c.customer_unique_id,
    c.state                                               AS customer_state,
    o.order_status,
    o.order_purchase_timestamp,
    DATE_TRUNC('month', o.order_purchase_timestamp)::date AS purchase_month,
    o.order_estimated_delivery_date,
    o.order_delivered_customer_date,
    -- Delivered = status says so AND we actually have the date (dq N05).
    (o.order_status = 'delivered'
        AND o.order_delivered_customer_date IS NOT NULL)  AS is_delivered,
    ROUND(EXTRACT(EPOCH FROM o.order_delivered_customer_date - o.order_purchase_timestamp) / 86400.0, 1)
                                                          AS delivery_days,
    -- Positive = days late, negative = days early (A2).
    o.order_delivered_customer_date::date - o.order_estimated_delivery_date::date
                                                          AS delay_days,
    CASE WHEN o.order_delivered_customer_date IS NULL THEN NULL
         ELSE o.order_delivered_customer_date::date > o.order_estimated_delivery_date::date
    END                                                   AS is_late,
    COALESCE(i.items_count, 0)                            AS items_count,
    COALESCE(i.sellers_count, 0)                          AS sellers_count,
    COALESCE(i.items_value, 0)                            AS items_value,
    COALESCE(i.freight_value, 0)                          AS freight_value,
    COALESCE(i.items_value + i.freight_value, 0)          AS order_value,          -- A1
    r.review_score,
    (o.order_purchase_timestamp >= DATE '2017-01-01'
        AND o.order_purchase_timestamp <  DATE '2018-09-01') AS in_window,         -- A4
    o.order_purchase_timestamp::date                      AS purchase_date        -- for a Power BI date table
FROM clean.orders o
JOIN clean.customers c        ON c.customer_id = o.customer_id
LEFT JOIN items i             ON i.order_id    = o.order_id
LEFT JOIN analytics.order_review r ON r.order_id = o.order_id;

-- One row per order LINE, with seller and category. Use this for seller- and
-- category-level questions (an order can have several sellers/categories).
CREATE OR REPLACE VIEW analytics.item_facts AS
SELECT
    i.order_id,
    i.order_item_id,
    i.seller_id,
    s.state                              AS seller_state,
    i.product_id,
    t.product_category_name_english      AS category,
    i.price,
    i.freight_value,
    i.price + i.freight_value            AS line_value,
    f.customer_unique_id,
    f.customer_state,
    f.purchase_month,
    f.is_delivered,
    f.delay_days,
    f.is_late,
    f.review_score,
    f.in_window
FROM clean.order_items i
JOIN clean.sellers  s              ON s.seller_id  = i.seller_id
JOIN clean.products p              ON p.product_id = i.product_id
JOIN clean.category_translation t  ON t.product_category_name = p.product_category_name
JOIN analytics.order_facts f       ON f.order_id   = i.order_id;
