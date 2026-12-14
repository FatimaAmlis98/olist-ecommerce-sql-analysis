-- =============================================================================
-- 02_quality/01_dq_checks.sql
-- Data-quality checks on the RAW layer, written to dq.issue_log.
--
-- Why log instead of just "fixing"? A reviewer (or hiring manager) wants to
-- see what was wrong, how big the problem was, and which rule you applied.
-- Every row in dq.issue_log is one check: its result, and the rule used in
-- 03_clean/02_build_clean.sql to handle it. rows_affected = 0 means the check
-- passed, and we still log it so the reader knows it was tested.
--
-- Check types: NULL | DUPLICATE | ORPHAN | IMPOSSIBLE_DATE | SUSPICIOUS_DATE |
--              OUT_OF_RANGE |
--              CONSISTENCY | FORMAT
-- =============================================================================

CREATE TABLE dq.issue_log (
    check_id      TEXT PRIMARY KEY,
    check_type    TEXT NOT NULL,
    table_name    TEXT NOT NULL,
    description   TEXT NOT NULL,
    rows_affected BIGINT NOT NULL,
    rule_applied  TEXT NOT NULL,
    logged_at     TIMESTAMP NOT NULL DEFAULT now()
);

-- Helper: NULLIF(x,'') turns the empty strings in the CSVs into real NULLs.

-- ---------------------------------------------------------------------------
-- 1. NULL primary / foreign keys
-- ---------------------------------------------------------------------------
INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N01', 'NULL', 'orders', 'order_id or customer_id is NULL',
       COUNT(*), 'Drop row (cannot be joined).'
FROM raw.orders WHERE NULLIF(order_id,'') IS NULL OR NULLIF(customer_id,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N02', 'NULL', 'order_items', 'order_id, product_id or seller_id is NULL',
       COUNT(*), 'Drop row (cannot be joined).'
FROM raw.order_items
WHERE NULLIF(order_id,'') IS NULL OR NULLIF(product_id,'') IS NULL OR NULLIF(seller_id,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N03', 'NULL', 'products', 'product_category_name is NULL/empty',
       COUNT(*), 'Set to ''uncategorized'' so revenue is not silently lost in category breakdowns.'
FROM raw.products WHERE NULLIF(product_category_name,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N04', 'NULL', 'products', 'Physical dimensions/weight are NULL',
       COUNT(*), 'Keep as NULL (no imputation; dimensions are not used in the core analysis).'
FROM raw.products WHERE NULLIF(product_weight_g,'') IS NULL OR NULLIF(product_length_cm,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N05', 'NULL', 'orders', 'Status = delivered but order_delivered_customer_date is NULL',
       COUNT(*), 'Keep the order for revenue; exclude it from delivery-time and late-delivery metrics.'
FROM raw.orders WHERE order_status = 'delivered' AND NULLIF(order_delivered_customer_date,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N06', 'NULL', 'orders', 'Status = delivered but order_approved_at is NULL',
       COUNT(*), 'Keep as NULL; approval time is not used for on-time logic.'
FROM raw.orders WHERE order_status = 'delivered' AND NULLIF(order_approved_at,'') IS NULL;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'N07', 'NULL', 'orders', 'Order has no review',
       COUNT(*), 'Keep; review metrics are computed only on reviewed orders.'
FROM raw.orders o WHERE NOT EXISTS (SELECT 1 FROM raw.order_reviews r WHERE r.order_id = o.order_id);

-- ---------------------------------------------------------------------------
-- 2. Duplicates
-- ---------------------------------------------------------------------------
INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D01', 'DUPLICATE', 'orders', 'Duplicate order_id',
       COUNT(*) - COUNT(DISTINCT order_id), 'Keep first occurrence (PK enforces uniqueness).'
FROM raw.orders;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D02', 'DUPLICATE', 'customers', 'Duplicate customer_id',
       COUNT(*) - COUNT(DISTINCT customer_id), 'Keep first occurrence (PK enforces uniqueness).'
FROM raw.customers;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D03', 'DUPLICATE', 'customers',
       'customer_id is one-per-order: distinct people (customer_unique_id) vs customer_id rows',
       COUNT(*) - COUNT(DISTINCT customer_unique_id),
       'Not an error, a modelling trap. Use customer_unique_id for RFM, retention and repeat-purchase analysis.'
FROM raw.customers;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D04', 'DUPLICATE', 'order_items', 'Duplicate (order_id, order_item_id)',
       COUNT(*) - COUNT(DISTINCT (order_id, order_item_id)), 'Keep first occurrence (composite PK).'
FROM raw.order_items;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D05', 'DUPLICATE', 'order_payments', 'Duplicate (order_id, payment_sequential)',
       COUNT(*) - COUNT(DISTINCT (order_id, payment_sequential)), 'Keep first occurrence (composite PK).'
FROM raw.order_payments;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D06', 'DUPLICATE', 'order_reviews', 'review_id reused across different orders',
       COUNT(*) - COUNT(DISTINCT review_id),
       'review_id alone is NOT a valid key. PK is (review_id, order_id).'
FROM raw.order_reviews;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D07', 'DUPLICATE', 'order_reviews', 'Orders with more than one review',
       COUNT(*), 'Keep all rows in clean; analytics.order_review uses the LATEST review per order.'
FROM (SELECT order_id FROM raw.order_reviews GROUP BY order_id HAVING COUNT(*) > 1) x;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'D08', 'DUPLICATE', 'geolocation', 'Rows beyond the first per zip_code_prefix (many points per zip)',
       COUNT(*) - COUNT(DISTINCT geolocation_zip_code_prefix),
       'Aggregate to ONE row per zip prefix (average lat/lng, most frequent city/state).'
FROM raw.geolocation;

-- ---------------------------------------------------------------------------
-- 3. Orphan keys (child rows whose parent does not exist)
-- ---------------------------------------------------------------------------
INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O01', 'ORPHAN', 'orders', 'customer_id not found in customers',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.orders o WHERE NOT EXISTS (SELECT 1 FROM raw.customers c WHERE c.customer_id = o.customer_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O02', 'ORPHAN', 'order_items', 'order_id not found in orders',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.order_items i WHERE NOT EXISTS (SELECT 1 FROM raw.orders o WHERE o.order_id = i.order_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O03', 'ORPHAN', 'order_items', 'product_id not found in products',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.order_items i WHERE NOT EXISTS (SELECT 1 FROM raw.products p WHERE p.product_id = i.product_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O04', 'ORPHAN', 'order_items', 'seller_id not found in sellers',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.order_items i WHERE NOT EXISTS (SELECT 1 FROM raw.sellers s WHERE s.seller_id = i.seller_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O05', 'ORPHAN', 'order_payments', 'order_id not found in orders',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.order_payments p WHERE NOT EXISTS (SELECT 1 FROM raw.orders o WHERE o.order_id = p.order_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O06', 'ORPHAN', 'order_reviews', 'order_id not found in orders',
       COUNT(*), 'Drop row (FK would reject it).'
FROM raw.order_reviews r WHERE NOT EXISTS (SELECT 1 FROM raw.orders o WHERE o.order_id = r.order_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O07', 'ORPHAN', 'products', 'Category missing from the translation table',
       COUNT(*), 'Add the missing categories to clean.category_translation with a manual English name.'
FROM raw.products p
WHERE NULLIF(p.product_category_name,'') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM raw.category_translation t WHERE t.product_category_name = p.product_category_name);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O08', 'ORPHAN', 'customers', 'Customer zip prefix has no geolocation point',
       COUNT(*), 'Keep the customer. No FK from customers to geolocation (it is a soft lookup).'
FROM raw.customers c
WHERE NOT EXISTS (SELECT 1 FROM raw.geolocation g
                  WHERE LPAD(g.geolocation_zip_code_prefix,5,'0') = LPAD(c.customer_zip_code_prefix,5,'0'));

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O09', 'ORPHAN', 'orders', 'Order has no items',
       COUNT(*), 'Keep the order (mostly canceled/unavailable). It contributes zero revenue.'
FROM raw.orders o WHERE NOT EXISTS (SELECT 1 FROM raw.order_items i WHERE i.order_id = o.order_id);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'O10', 'ORPHAN', 'orders', 'Order has no payment record',
       COUNT(*), 'Keep the order. Revenue is measured from order_items, not payments.'
FROM raw.orders o WHERE NOT EXISTS (SELECT 1 FROM raw.order_payments p WHERE p.order_id = o.order_id);

-- ---------------------------------------------------------------------------
-- 4. Impossible / suspicious dates
-- ---------------------------------------------------------------------------
INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T01', 'IMPOSSIBLE_DATE', 'orders', 'Delivered to customer BEFORE purchase',
       COUNT(*), 'Set order_delivered_customer_date to NULL.'
FROM raw.orders
WHERE NULLIF(order_delivered_customer_date,'')::timestamp < order_purchase_timestamp::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T02', 'IMPOSSIBLE_DATE', 'orders', 'Approved BEFORE purchase',
       COUNT(*), 'Set order_approved_at to NULL.'
FROM raw.orders
WHERE NULLIF(order_approved_at,'')::timestamp < order_purchase_timestamp::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T03', 'IMPOSSIBLE_DATE', 'orders', 'Handed to carrier BEFORE purchase',
       COUNT(*), 'Set order_delivered_carrier_date to NULL (cannot ship an order that does not exist yet).'
FROM raw.orders
WHERE NULLIF(order_delivered_carrier_date,'')::timestamp < order_purchase_timestamp::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T04', 'SUSPICIOUS_DATE', 'orders', 'Handed to carrier before payment approval (but after purchase)',
       COUNT(*), 'Keep. Plausible for boleto/manual approval lag; flagged only.'
FROM raw.orders
WHERE NULLIF(order_delivered_carrier_date,'')::timestamp < NULLIF(order_approved_at,'')::timestamp
  AND NULLIF(order_delivered_carrier_date,'')::timestamp >= order_purchase_timestamp::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T05', 'SUSPICIOUS_DATE', 'orders', 'Delivered to customer before handed to carrier',
       COUNT(*), 'Keep the customer delivery date (it drives on-time logic); flagged only.'
FROM raw.orders
WHERE NULLIF(order_delivered_customer_date,'')::timestamp < NULLIF(order_delivered_carrier_date,'')::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T06', 'IMPOSSIBLE_DATE', 'order_reviews', 'Review answered before it was created',
       COUNT(*), 'Set review_answer_timestamp to NULL.'
FROM raw.order_reviews
WHERE NULLIF(review_answer_timestamp,'')::timestamp < NULLIF(review_creation_date,'')::timestamp;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'T07', 'CONSISTENCY', 'orders', 'Very thin months at the edges (< 100 orders): 2016-09, 2016-12, 2018-09, 2018-10',
       SUM(n), 'Exclude from trend charts. Analysis window = 2017-01 to 2018-08 (2016-10 is a launch spike).'
FROM (SELECT DATE_TRUNC('month', order_purchase_timestamp::timestamp) m, COUNT(*) n
      FROM raw.orders GROUP BY 1 HAVING COUNT(*) < 100) x;

-- ---------------------------------------------------------------------------
-- 5. Out-of-range values, formats and status consistency
-- ---------------------------------------------------------------------------
INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R01', 'OUT_OF_RANGE', 'order_items', 'price <= 0',
       COUNT(*), 'Drop row.'
FROM raw.order_items WHERE price::numeric <= 0;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R02', 'OUT_OF_RANGE', 'order_items', 'freight_value = 0 (free shipping)',
       COUNT(*), 'Keep. Free shipping is a valid business case.'
FROM raw.order_items WHERE freight_value::numeric = 0;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R03', 'OUT_OF_RANGE', 'order_payments', 'payment_installments = 0',
       COUNT(*), 'Set to 1 (a payment is at least one installment).'
FROM raw.order_payments WHERE payment_installments::int = 0;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R04', 'OUT_OF_RANGE', 'order_payments', 'payment_type = not_defined',
       COUNT(*), 'Keep (all zero-value rows on canceled orders); no effect on revenue.'
FROM raw.order_payments WHERE payment_type = 'not_defined';

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R05', 'OUT_OF_RANGE', 'order_reviews', 'review_score outside 1-5',
       COUNT(*), 'Drop row (CHECK constraint).'
FROM raw.order_reviews WHERE review_score::int NOT BETWEEN 1 AND 5;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R06', 'OUT_OF_RANGE', 'products', 'product_weight_g = 0',
       COUNT(*), 'Set to NULL (a physical product cannot weigh 0 g).'
FROM raw.products WHERE product_weight_g::numeric = 0;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'R07', 'OUT_OF_RANGE', 'geolocation', 'Coordinates outside Brazil''s bounding box',
       COUNT(*), 'Drop these points before aggregating per zip prefix.'
FROM raw.geolocation
WHERE NOT (geolocation_lat::numeric BETWEEN -33.75 AND 5.27
       AND geolocation_lng::numeric BETWEEN -73.99 AND -34.79);

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'F01', 'FORMAT', 'customers', 'Zip prefix shorter than 5 digits (leading zero lost)',
       COUNT(*), 'LPAD to 5 characters and store as CHAR(5), never as an integer.'
FROM raw.customers WHERE LENGTH(customer_zip_code_prefix) < 5;

INSERT INTO dq.issue_log (check_id, check_type, table_name, description, rows_affected, rule_applied)
SELECT 'C01', 'CONSISTENCY', 'orders', 'Status canceled/unavailable but has a customer delivery date',
       COUNT(*), 'Keep as is; excluded from revenue because status is not delivered.'
FROM raw.orders
WHERE order_status IN ('canceled','unavailable') AND NULLIF(order_delivered_customer_date,'') IS NOT NULL;

-- Show the log, problems first.
SELECT check_id, check_type, table_name, rows_affected, description
FROM dq.issue_log
ORDER BY (rows_affected = 0), check_id;
