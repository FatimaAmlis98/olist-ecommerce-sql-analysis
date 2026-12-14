# Data-quality log

Generated from `dq.issue_log` and `dq.row_counts` after running `sql/run_all.sql` on the full dataset.
Every check lives in [`sql/02_quality/01_dq_checks.sql`](../sql/02_quality/01_dq_checks.sql); every rule is applied in [`sql/03_clean/02_build_clean.sql`](../sql/03_clean/02_build_clean.sql), tagged with the same ID.

## Row counts before and after cleaning

| Table | Raw rows | Clean rows | Removed |
|---|---:|---:|---:|
| customers | 99,441 | 99,441 | 0 |
| sellers | 3,095 | 3,095 | 0 |
| products | 32,951 | 32,951 | 0 |
| orders | 99,441 | 99,441 | 0 |
| order_items | 112,650 | 112,650 | 0 |
| order_payments | 103,886 | 103,886 | 0 |
| order_reviews | 99,224 | 99,224 | 0 |
| geolocation | 1,000,163 | 19,010 | 981,153 |
| category_translation | 71 | 74 | -3 |

No order, item, payment or review rows were dropped: the source is clean at the key level. The changes are in values (dates, zips, categories) and in the geolocation table, which is collapsed from ~1M GPS points to one row per zip prefix. `category_translation` gains 3 rows (2 missing translations + `uncategorized`).

## Issues found (rows_affected > 0)

| ID | Type | Table | Issue | Rows | Rule applied |
|---|---|---|---|---:|---|
| C01 | CONSISTENCY | orders | Status canceled/unavailable but has a customer delivery date | 6 | Keep as is; excluded from revenue because status is not delivered. |
| D03 | DUPLICATE | customers | customer_id is one-per-order: distinct people (customer_unique_id) vs customer_id rows | 3,345 | Not an error, a modelling trap. Use customer_unique_id for RFM, retention and repeat-purchase analysis. |
| D06 | DUPLICATE | order_reviews | review_id reused across different orders | 814 | review_id alone is NOT a valid key. PK is (review_id, order_id). |
| D07 | DUPLICATE | order_reviews | Orders with more than one review | 547 | Keep all rows in clean; analytics.order_review uses the LATEST review per order. |
| D08 | DUPLICATE | geolocation | Rows beyond the first per zip_code_prefix (many points per zip) | 981,148 | Aggregate to ONE row per zip prefix (average lat/lng, most frequent city/state). |
| F01 | FORMAT | customers | Zip prefix shorter than 5 digits (leading zero lost) | 23,995 | LPAD to 5 characters and store as CHAR(5), never as an integer. |
| N03 | NULL | products | product_category_name is NULL/empty | 610 | Set to 'uncategorized' so revenue is not silently lost in category breakdowns. |
| N04 | NULL | products | Physical dimensions/weight are NULL | 2 | Keep as NULL (no imputation; dimensions are not used in the core analysis). |
| N05 | NULL | orders | Status = delivered but order_delivered_customer_date is NULL | 8 | Keep the order for revenue; exclude it from delivery-time and late-delivery metrics. |
| N06 | NULL | orders | Status = delivered but order_approved_at is NULL | 14 | Keep as NULL; approval time is not used for on-time logic. |
| N07 | NULL | orders | Order has no review | 768 | Keep; review metrics are computed only on reviewed orders. |
| O07 | ORPHAN | products | Category missing from the translation table | 13 | Add the missing categories to clean.category_translation with a manual English name. |
| O08 | ORPHAN | customers | Customer zip prefix has no geolocation point | 279 | Keep the customer. No FK from customers to geolocation (it is a soft lookup). |
| O09 | ORPHAN | orders | Order has no items | 775 | Keep the order (mostly canceled/unavailable). It contributes zero revenue. |
| O10 | ORPHAN | orders | Order has no payment record | 1 | Keep the order. Revenue is measured from order_items, not payments. |
| R02 | OUT_OF_RANGE | order_items | freight_value = 0 (free shipping) | 383 | Keep. Free shipping is a valid business case. |
| R03 | OUT_OF_RANGE | order_payments | payment_installments = 0 | 2 | Set to 1 (a payment is at least one installment). |
| R04 | OUT_OF_RANGE | order_payments | payment_type = not_defined | 3 | Keep (all zero-value rows on canceled orders); no effect on revenue. |
| R06 | OUT_OF_RANGE | products | product_weight_g = 0 | 4 | Set to NULL (a physical product cannot weigh 0 g). |
| R07 | OUT_OF_RANGE | geolocation | Coordinates outside Brazil's bounding box | 42 | Drop these points before aggregating per zip prefix. |
| T03 | IMPOSSIBLE_DATE | orders | Handed to carrier BEFORE purchase | 166 | Set order_delivered_carrier_date to NULL (cannot ship an order that does not exist yet). |
| T04 | SUSPICIOUS_DATE | orders | Handed to carrier before payment approval (but after purchase) | 1,193 | Keep. Plausible for boleto/manual approval lag; flagged only. |
| T05 | SUSPICIOUS_DATE | orders | Delivered to customer before handed to carrier | 23 | Keep the customer delivery date (it drives on-time logic); flagged only. |
| T07 | CONSISTENCY | orders | Very thin months at the edges (< 100 orders): 2016-09, 2016-12, 2018-09, 2018-10 | 25 | Exclude from trend charts. Analysis window = 2017-01 to 2018-08 (2016-10 is a launch spike). |

## Checks that passed (rows_affected = 0)

| ID | Type | Table | Check |
|---|---|---|---|
| D01 | DUPLICATE | orders | Duplicate order_id |
| D02 | DUPLICATE | customers | Duplicate customer_id |
| D04 | DUPLICATE | order_items | Duplicate (order_id, order_item_id) |
| D05 | DUPLICATE | order_payments | Duplicate (order_id, payment_sequential) |
| N01 | NULL | orders | order_id or customer_id is NULL |
| N02 | NULL | order_items | order_id, product_id or seller_id is NULL |
| O01 | ORPHAN | orders | customer_id not found in customers |
| O02 | ORPHAN | order_items | order_id not found in orders |
| O03 | ORPHAN | order_items | product_id not found in products |
| O04 | ORPHAN | order_items | seller_id not found in sellers |
| O05 | ORPHAN | order_payments | order_id not found in orders |
| O06 | ORPHAN | order_reviews | order_id not found in orders |
| R01 | OUT_OF_RANGE | order_items | price <= 0 |
| R05 | OUT_OF_RANGE | order_reviews | review_score outside 1-5 |
| T01 | IMPOSSIBLE_DATE | orders | Delivered to customer BEFORE purchase |
| T02 | IMPOSSIBLE_DATE | orders | Approved BEFORE purchase |
| T06 | IMPOSSIBLE_DATE | order_reviews | Review answered before it was created |

## The three traps worth knowing

1. **`customer_id` is not a customer.** It is created per order. Use `customer_unique_id` for anything about people (RFM, retention). Using `customer_id` would show 0% repeat customers.
2. **`review_id` is not unique.** 814 review IDs repeat across orders, so the key is `(review_id, order_id)`; 547 orders have more than one review, and the analysis keeps the latest.
3. **Zip prefixes lose leading zeros** if stored as numbers (24k customers). They are stored as `CHAR(5)` and left-padded.
