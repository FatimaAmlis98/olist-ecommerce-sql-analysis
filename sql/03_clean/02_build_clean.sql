-- =============================================================================
-- 03_clean/02_build_clean.sql
-- Moves data raw -> clean, applying the rules logged in dq.issue_log.
-- The rule ID from the log is written next to the line that applies it.
-- Order matters: parents are loaded before children so FKs are satisfied.
-- =============================================================================

-- category_translation: source rows + the 2 missing categories (O07) + a bucket
-- for products with no category (N03).
INSERT INTO clean.category_translation
SELECT TRIM(product_category_name), TRIM(product_category_name_english)
FROM raw.category_translation
UNION ALL
VALUES ('pc_gamer', 'pc_gamer'),                                                   -- O07
       ('portateis_cozinha_e_preparadores_de_alimentos', 'kitchen_portables_and_food_preparers'), -- O07
       ('uncategorized', 'uncategorized');                                         -- N03

-- geolocation: drop points outside Brazil (R07), then one row per zip (D08).
INSERT INTO clean.geolocation (zip_code_prefix, lat, lng, city, state, n_points)
SELECT LPAD(geolocation_zip_code_prefix, 5, '0'),                                  -- F01
       ROUND(AVG(geolocation_lat::numeric), 6),
       ROUND(AVG(geolocation_lng::numeric), 6),
       MODE() WITHIN GROUP (ORDER BY geolocation_city),
       MODE() WITHIN GROUP (ORDER BY geolocation_state),
       COUNT(*)
FROM raw.geolocation
WHERE geolocation_lat::numeric BETWEEN -33.75 AND 5.27                            -- R07
  AND geolocation_lng::numeric BETWEEN -73.99 AND -34.79
GROUP BY LPAD(geolocation_zip_code_prefix, 5, '0');

-- customers: zip as CHAR(5) with leading zeros (F01). DISTINCT ON keeps the
-- first row if an ID were ever duplicated (D02).
INSERT INTO clean.customers
SELECT DISTINCT ON (customer_id)
       customer_id, customer_unique_id,
       LPAD(customer_zip_code_prefix, 5, '0'),                                     -- F01
       TRIM(customer_city), UPPER(TRIM(customer_state))
FROM raw.customers
WHERE NULLIF(customer_id, '') IS NOT NULL
ORDER BY customer_id;

INSERT INTO clean.sellers
SELECT DISTINCT ON (seller_id)
       seller_id, LPAD(seller_zip_code_prefix, 5, '0'),
       TRIM(seller_city), UPPER(TRIM(seller_state))
FROM raw.sellers
ORDER BY seller_id;

INSERT INTO clean.products
SELECT DISTINCT ON (product_id)
       product_id,
       COALESCE(NULLIF(TRIM(product_category_name), ''), 'uncategorized'),        -- N03
       NULLIF(product_name_lenght, '')::numeric::smallint,
       NULLIF(product_description_lenght, '')::numeric::int,
       NULLIF(product_photos_qty, '')::numeric::smallint,
       NULLIF(NULLIF(product_weight_g, '')::numeric, 0)::int,                      -- R06, N04
       NULLIF(product_length_cm, '')::numeric::smallint,
       NULLIF(product_height_cm, '')::numeric::smallint,
       NULLIF(product_width_cm, '')::numeric::smallint
FROM raw.products
ORDER BY product_id;

INSERT INTO clean.orders
SELECT DISTINCT ON (o.order_id)
       o.order_id, o.customer_id, o.order_status,
       o.order_purchase_timestamp::timestamp,
       CASE WHEN NULLIF(o.order_approved_at,'')::timestamp
                 < o.order_purchase_timestamp::timestamp THEN NULL                 -- T02
            ELSE NULLIF(o.order_approved_at,'')::timestamp END,
       CASE WHEN NULLIF(o.order_delivered_carrier_date,'')::timestamp
                 < o.order_purchase_timestamp::timestamp THEN NULL                 -- T03
            ELSE NULLIF(o.order_delivered_carrier_date,'')::timestamp END,
       CASE WHEN NULLIF(o.order_delivered_customer_date,'')::timestamp
                 < o.order_purchase_timestamp::timestamp THEN NULL                 -- T01
            ELSE NULLIF(o.order_delivered_customer_date,'')::timestamp END,
       o.order_estimated_delivery_date::timestamp
FROM raw.orders o
JOIN clean.customers c ON c.customer_id = o.customer_id                            -- O01
ORDER BY o.order_id;

INSERT INTO clean.order_items
SELECT DISTINCT ON (i.order_id, i.order_item_id::smallint)
       i.order_id, i.order_item_id::smallint, i.product_id, i.seller_id,
       i.shipping_limit_date::timestamp, i.price::numeric, i.freight_value::numeric
FROM raw.order_items i
JOIN clean.orders   o ON o.order_id   = i.order_id                                 -- O02
JOIN clean.products p ON p.product_id = i.product_id                               -- O03
JOIN clean.sellers  s ON s.seller_id  = i.seller_id                                -- O04
WHERE i.price::numeric > 0                                                         -- R01
ORDER BY i.order_id, i.order_item_id::smallint;

INSERT INTO clean.order_payments
SELECT DISTINCT ON (p.order_id, p.payment_sequential::smallint)
       p.order_id, p.payment_sequential::smallint, p.payment_type,
       GREATEST(p.payment_installments::smallint, 1::smallint),                    -- R03
       p.payment_value::numeric
FROM raw.order_payments p
JOIN clean.orders o ON o.order_id = p.order_id                                     -- O05
ORDER BY p.order_id, p.payment_sequential::smallint;

INSERT INTO clean.order_reviews
SELECT DISTINCT ON (r.review_id, r.order_id)
       r.review_id, r.order_id, r.review_score::smallint,
       NULLIF(r.review_comment_title, ''), NULLIF(r.review_comment_message, ''),
       r.review_creation_date::timestamp,
       CASE WHEN NULLIF(r.review_answer_timestamp,'')::timestamp
                 < r.review_creation_date::timestamp THEN NULL                     -- T06
            ELSE NULLIF(r.review_answer_timestamp,'')::timestamp END
FROM raw.order_reviews r
JOIN clean.orders o ON o.order_id = r.order_id                                     -- O06
WHERE r.review_score::int BETWEEN 1 AND 5                                          -- R05
ORDER BY r.review_id, r.order_id;

ANALYZE clean.category_translation, clean.geolocation, clean.customers, clean.sellers,
        clean.products, clean.orders, clean.order_items, clean.order_payments, clean.order_reviews;

-- Row counts before (raw) and after (clean). Copied into docs/data_quality_log.md.
CREATE TABLE dq.row_counts AS
SELECT t.table_name, t.raw_rows, t.clean_rows, t.raw_rows - t.clean_rows AS rows_removed
FROM (
    SELECT 'customers' AS table_name, (SELECT COUNT(*) FROM raw.customers) AS raw_rows, (SELECT COUNT(*) FROM clean.customers) AS clean_rows
    UNION ALL SELECT 'sellers',        (SELECT COUNT(*) FROM raw.sellers),        (SELECT COUNT(*) FROM clean.sellers)
    UNION ALL SELECT 'products',       (SELECT COUNT(*) FROM raw.products),       (SELECT COUNT(*) FROM clean.products)
    UNION ALL SELECT 'orders',         (SELECT COUNT(*) FROM raw.orders),         (SELECT COUNT(*) FROM clean.orders)
    UNION ALL SELECT 'order_items',    (SELECT COUNT(*) FROM raw.order_items),    (SELECT COUNT(*) FROM clean.order_items)
    UNION ALL SELECT 'order_payments', (SELECT COUNT(*) FROM raw.order_payments), (SELECT COUNT(*) FROM clean.order_payments)
    UNION ALL SELECT 'order_reviews',  (SELECT COUNT(*) FROM raw.order_reviews),  (SELECT COUNT(*) FROM clean.order_reviews)
    UNION ALL SELECT 'geolocation',    (SELECT COUNT(*) FROM raw.geolocation),    (SELECT COUNT(*) FROM clean.geolocation)
    UNION ALL SELECT 'category_translation', (SELECT COUNT(*) FROM raw.category_translation), (SELECT COUNT(*) FROM clean.category_translation)
) t;

SELECT * FROM dq.row_counts;
