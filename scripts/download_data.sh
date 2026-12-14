#!/usr/bin/env bash
# Downloads the 9 Olist CSVs into data/raw/ (macOS / Linux / Git Bash).
# Source: Olist's own public GitHub repo (same files as the Kaggle dataset).
# Usage, from the repository root:  bash scripts/download_data.sh
set -euo pipefail
BASE="https://raw.githubusercontent.com/olist/work-at-olist-data/master/datasets"
mkdir -p data/raw
for f in olist_customers_dataset olist_geolocation_dataset olist_order_items_dataset \
         olist_order_payments_dataset olist_order_reviews_dataset olist_orders_dataset \
         olist_products_dataset olist_sellers_dataset product_category_name_translation; do
  echo "Downloading $f.csv ..."
  curl -fsSL "$BASE/$f.csv" -o "data/raw/$f.csv"
done
echo "Done."
