-- =============================================================================
-- 01_load/02_copy_raw.sql
-- Loads the 9 CSVs with psql's client-side \copy.
--
-- Why \copy and not COPY? Server-side COPY reads files from the *database
-- server's* disk and needs superuser rights. \copy streams the file from your
-- machine through psql, so it works with any user and any install.
--
-- IMPORTANT: paths are relative, so run psql from the repository root folder.
-- ENCODING 'UTF8' matters on Windows, where psql may default to WIN1252.
-- =============================================================================

\copy raw.customers            FROM 'data/raw/olist_customers_dataset.csv'          WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.geolocation          FROM 'data/raw/olist_geolocation_dataset.csv'        WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.order_items          FROM 'data/raw/olist_order_items_dataset.csv'        WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.order_payments       FROM 'data/raw/olist_order_payments_dataset.csv'     WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.order_reviews        FROM 'data/raw/olist_order_reviews_dataset.csv'      WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.orders               FROM 'data/raw/olist_orders_dataset.csv'             WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.products             FROM 'data/raw/olist_products_dataset.csv'           WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.sellers              FROM 'data/raw/olist_sellers_dataset.csv'            WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy raw.category_translation FROM 'data/raw/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

-- Row-count sanity check. Expected counts are in docs/data_dictionary.md.
SELECT 'customers' AS table_name, COUNT(*) AS rows FROM raw.customers
UNION ALL SELECT 'geolocation',          COUNT(*) FROM raw.geolocation
UNION ALL SELECT 'order_items',          COUNT(*) FROM raw.order_items
UNION ALL SELECT 'order_payments',       COUNT(*) FROM raw.order_payments
UNION ALL SELECT 'order_reviews',        COUNT(*) FROM raw.order_reviews
UNION ALL SELECT 'orders',               COUNT(*) FROM raw.orders
UNION ALL SELECT 'products',             COUNT(*) FROM raw.products
UNION ALL SELECT 'sellers',              COUNT(*) FROM raw.sellers
UNION ALL SELECT 'category_translation', COUNT(*) FROM raw.category_translation;
