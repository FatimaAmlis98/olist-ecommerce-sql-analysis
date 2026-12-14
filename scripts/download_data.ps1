# Downloads the 9 Olist CSVs into data\raw\ (Windows PowerShell).
# Source: Olist's own public GitHub repo (same files as the Kaggle dataset
# "olistbr/brazilian-ecommerce", no Kaggle account needed).
# Usage, from the repository root:
#   powershell -ExecutionPolicy Bypass -File scripts\download_data.ps1
$ErrorActionPreference = "Stop"
$base  = "https://raw.githubusercontent.com/olist/work-at-olist-data/master/datasets"
$files = @(
  "olist_customers_dataset.csv",
  "olist_geolocation_dataset.csv",
  "olist_order_items_dataset.csv",
  "olist_order_payments_dataset.csv",
  "olist_order_reviews_dataset.csv",
  "olist_orders_dataset.csv",
  "olist_products_dataset.csv",
  "olist_sellers_dataset.csv",
  "product_category_name_translation.csv"
)
$dest = Join-Path $PSScriptRoot "..\data\raw"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$ProgressPreference = "SilentlyContinue"   # makes Invoke-WebRequest much faster
foreach ($f in $files) {
  Write-Host "Downloading $f ..."
  Invoke-WebRequest -Uri "$base/$f" -OutFile (Join-Path $dest $f)
}
Write-Host "Done. Files in $((Resolve-Path $dest).Path)"
