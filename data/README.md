# Data

The raw CSVs are not committed (about 120 MB). Download them into `data/raw/` with `scripts/download_data.ps1` (Windows) or `scripts/download_data.sh`, or from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce).

| File | Rows | What it is |
|---|---:|---|
| olist_orders_dataset.csv | 99,441 | one row per order, with status and 5 timestamps |
| olist_order_items_dataset.csv | 112,650 | item lines: product, seller, price, freight |
| olist_order_payments_dataset.csv | 103,886 | payments (an order can have several) |
| olist_order_reviews_dataset.csv | 99,224 | 1-5 star reviews and comments |
| olist_customers_dataset.csv | 99,441 | customer per order, with zip/city/state |
| olist_products_dataset.csv | 32,951 | product category and dimensions |
| olist_sellers_dataset.csv | 3,095 | seller zip/city/state |
| olist_geolocation_dataset.csv | 1,000,163 | GPS points per zip prefix |
| product_category_name_translation.csv | 71 | Portuguese → English category names |

Licence: CC BY-NC-SA 4.0 (Olist).
