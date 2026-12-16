# What drives late deliveries and bad reviews at Olist, and what is fixing them worth?

[![build](https://github.com/FatimaAmlis98/olist-ecommerce-sql-analysis/actions/workflows/build.yml/badge.svg)](https://github.com/FatimaAmlis98/olist-ecommerce-sql-analysis/actions/workflows/build.yml)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-13%2B-336791)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

> **Finding:** A late delivery almost halves the review score (4.29 → 2.27 stars), and late orders are concentrated: among sellers with 30+ orders, the worst quarter causes **40% of the late orders** and Northeast customers get late parcels **up to 5x more often** than São Paulo. Fixing the worst sellers would protect about **R$189k of sales a year**, but the bigger revenue gap is retention: **only 3% of customers ever order a second time.**

End-to-end SQL analysis of the [Olist Brazilian E-Commerce dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (~100k orders, 2016-2018, 9 tables) in PostgreSQL, with charts and a Power BI dashboard specification.

**Skills shown:** relational modelling (DDL, PK/FK, indexes), data-quality auditing with a logged rule for every issue, CTEs, joins, window functions (`LAG`, `RANK`, `NTILE`, `PERCENT_RANK`, `FIRST_VALUE`, moving averages), RFM segmentation, cohort retention, a revenue-impact model, and DAX.

---

## Charts

| Reviews collapse once an order is late | Late deliveries spike at peak periods |
|---|---|
| ![Average review by delivery delay](results/figures/01_review_by_delay.png) | ![Monthly revenue and late rate](results/figures/02_monthly_revenue_late_rate.png) |
| **The Northeast gets late parcels most often** | **One-time buyers at risk hold a quarter of revenue** |
| ![Late rate by customer state](results/figures/03_late_rate_by_state.png) | ![RFM segments by revenue](results/figures/04_rfm_segments.png) |

Charts are drawn from the query outputs in [`results/`](results/) by [`scripts/make_charts.py`](scripts/make_charts.py). The two-page Power BI report built on the `analytics` views is specified in [`dashboard/powerbi_spec.md`](dashboard/powerbi_spec.md).

---

## Key results

All numbers: delivered orders purchased Jan-2017 to Aug-2018 (96,203 orders, R$15.4M GMV, 93,096 customers). Full outputs are in [`results/`](results/).

**1. Late deliveries destroy reviews, and the damage starts on day 1.** ([`04_review_vs_delay.sql`](sql/04_analysis/04_review_vs_delay.sql))

| Delivered | Orders | Avg review | 1-2 star reviews |
|---|---:|---:|---:|
| 8+ days early | 70,673 | 4.31 | 9% |
| 1-7 days early | 17,229 | 4.20 | 10% |
| On the estimated day | 1,280 | 4.03 | 12% |
| 1-3 days late | 1,851 | 3.29 | 32% |
| 4-7 days late | 1,748 | 2.10 | 68% |
| 8+ days late | 2,779 | 1.69 | 79% |

Late orders are only 7% of reviewed orders but produce a third of all 1-2 star reviews (3,980 of 12,228): 62% of late orders get one, against 9% of on-time orders. On-time orders shipped by several sellers also score low (2.87), which points to split shipments as a second issue.

**2. A quarter of sellers cause 40% of late orders.** ([`02_seller_on_time_ranking.sql`](sql/04_analysis/02_seller_on_time_ranking.sql)) Among the 625 sellers with 30+ orders, the bottom quartile is late on 12.0% of orders versus 1.7% for the top quartile, and averages 3.94 stars versus 4.32.

**3. Geography matters more than category.** ([`03_late_delivery_breakdown.sql`](sql/04_analysis/03_late_delivery_breakdown.sql)) Late rate by customer state ranges from 4.5% in SP to 21.5% in AL (MA 17.5%, SE 15.4%, CE 13.8%, RJ 12.1%). Orders shipped from the Southeast to the Northeast are late 12.9% of the time, against 6.3% inside the Southeast. Category spread is narrower (audio 11.8%, most categories 6-8%).

**4. Lateness spikes at peak periods, and reviews follow.** ([`01_monthly_revenue_growth.sql`](sql/04_analysis/01_monthly_revenue_growth.sql)) Revenue grew from R$127k (Jan-2017) to R$1.0-1.1M a month in 2018. The late rate jumped to 12.4% in Nov-2017 (Black Friday) and to 14-19% in Feb-Mar 2018, against 3-7% in most months, and the average review fell below 4.0 (3.81-3.99) in exactly those three months.

**5. Almost nobody comes back.** ([`05_rfm_segmentation.sql`](sql/04_analysis/05_rfm_segmentation.sql), [`06_cohort_retention.sql`](sql/04_analysis/06_cohort_retention.sql)) 97% of customers bought once. Month-1 retention is under 1% in every cohort. 13,786 "at-risk high-value" one-time buyers (spent R$307 on average, last seen 13 months ago) hold 27.5% of all revenue.

---

## Recommendations

Annual figures use the last 12 full months (Sep-2017 to Aug-2018: 74,206 delivered orders, R$11.9M GMV, 5,762 late orders). Model and assumptions: [`07_revenue_impact.sql`](sql/04_analysis/07_revenue_impact.sql).

| # | Recommendation | Estimated impact per year | Supporting query |
|---|---|---|---|
| 1 | **Seller delivery SLA.** Put bottom-quartile sellers on a dispatch-time SLA (warnings, lower search ranking, then delisting) until they match the rest of the marketplace. | ~1,090 fewer late orders; **R$189k of GMV** (1.6%) moved from 2.3-star to 4.3-star experiences | `02_seller_on_time_ranking.sql`, `07_revenue_impact.sql` scenario A |
| 2 | **Fix Northeast lanes.** Pad the estimated delivery date for Southeast → Northeast lanes (being "early" scores higher than "on the day"), and recruit Northeast sellers or carriers for top categories. | ~500 fewer late orders; **R$86k of GMV** de-risked | `03_late_delivery_breakdown.sql` (3a, 3d), `07_revenue_impact.sql` scenario B |
| 3 | **Win back high-value one-time buyers.** An email/voucher campaign for the 13,786 "at-risk high-value" customers, excluding anyone whose order was late until the issue is resolved. | At a 2% conversion: ~276 orders, **~R$40k** incremental revenue; every extra point of conversion adds ~R$20k | `05_rfm_segmentation.sql`, `07_revenue_impact.sql` scenario D |

**How to read the impact numbers.** "GMV de-risked" is the value of orders that would stop arriving late. That money is not lost today, but 62% of them end in a 1-2 star review, and they drive refunds and support tickets. The directly measurable repeat-purchase gain is small (customers whose first order was late came back 3.1% of the time vs 4.1% when on time, worth ~R$1.9k a year for recommendation 1) because Olist barely retains anyone. That is why recommendation 3 targets retention directly.

---

## Method

```
CSV files ──\copy──▶ raw (all TEXT) ──41 checks──▶ dq.issue_log
                         │
                         └──cleaning rules──▶ clean (typed, PK/FK, indexes) ──▶ analytics (views) ──▶ Power BI / results/*.csv
```

1. **Load** every CSV into a `raw` schema with all columns as `TEXT`, so loading never fails on a bad value. ([`sql/01_load`](sql/01_load))
2. **Audit** with 41 checks for nulls, duplicates, orphan keys, impossible dates, out-of-range values and formats. Each result and the rule applied are written to `dq.issue_log`. ([`sql/02_quality`](sql/02_quality))
3. **Model** typed tables with primary keys, foreign keys, `CHECK` constraints and indexes, and load them while applying the cleaning rules. ([`sql/03_clean`](sql/03_clean), [ERD](docs/erd.md))
4. **Analyse** with one commented `.sql` file per question, built on two shared fact views so every metric is defined once. ([`sql/04_analysis`](sql/04_analysis))
5. **Visualise** in Power BI from the `analytics` views. ([`dashboard/powerbi_spec.md`](dashboard/powerbi_spec.md))

### Entity-relationship diagram

```mermaid
erDiagram
    CUSTOMERS ||--o{ ORDERS : places
    ORDERS ||--|{ ORDER_ITEMS : contains
    ORDERS ||--o{ ORDER_PAYMENTS : "paid by"
    ORDERS ||--o{ ORDER_REVIEWS : "reviewed in"
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    SELLERS ||--o{ ORDER_ITEMS : fulfils
    CATEGORY_TRANSLATION ||--o{ PRODUCTS : classifies
    GEOLOCATION |o..o{ CUSTOMERS : "zip lookup"
    GEOLOCATION |o..o{ SELLERS : "zip lookup"
```

Full diagram with columns and keys: [`docs/erd.md`](docs/erd.md).

### Data-quality notes

Full log: [`docs/data_quality_log.md`](docs/data_quality_log.md). The source is clean at the key level (no orphan keys, no duplicate orders), so no order rows were dropped. What needed handling:

* **`customer_id` is created per order.** Customer analysis uses `customer_unique_id` (99,441 IDs, 96,096 real people).
* **`review_id` is not unique** (814 repeats), so the key is `(review_id, order_id)`; for the 547 orders with several reviews, the latest one is used.
* **Geolocation** has ~1M GPS points for 19k zip prefixes, 42 of them outside Brazil. Out-of-country points are dropped and the rest averaged to one row per zip.
* **Dates:** 166 orders were "handed to the carrier" before they were purchased. Those carrier dates are set to NULL. 8 orders are "delivered" with no delivery date and are excluded from delivery metrics only.
* **Categories:** 610 products have no category (set to `uncategorized`), and 2 categories had no English translation (added).
* **Zip codes** lost their leading zero in 24k rows and are stored as `CHAR(5)`.

### Assumptions

| ID | Assumption | Why |
|---|---|---|
| A1 | Revenue = item price + freight on delivered orders (GMV). | Olist's own commission is not in the data. |
| A2 | Late = delivered on a later calendar day than the estimate. | Estimates have no time of day, so comparing timestamps would mark same-day deliveries late. |
| A3 | One review per order: the latest. | 547 orders have several. |
| A4 | Analysis window Jan-2017 to Aug-2018. | Edge months have fewer than 400 orders. |
| A5 | A customer = `customer_unique_id`. | `customer_id` changes with every order. |

**Limitations:** this is observational data, so the link between lateness and lower repeat purchases is a correlation, not a proven cause. The impact estimates are scenarios with stated assumptions, not forecasts. The dataset is a sample of Olist's marketplace and ends in 2018.

---

## Run it yourself

You need PostgreSQL (any version from 13) and about 5 minutes. Full step-by-step instructions, including Windows, are in [`docs/setup.md`](docs/setup.md). Short version:

```bash
git clone https://github.com/FatimaAmlis98/olist-ecommerce-sql-analysis.git
cd olist-ecommerce-sql-analysis
bash scripts/download_data.sh            # Windows: powershell -ExecutionPolicy Bypass -File scripts\download_data.ps1
psql -U postgres -c "CREATE DATABASE olist;"
psql -U postgres -d olist -f sql/run_all.sql
pip install pandas matplotlib && python scripts/make_charts.py   # optional: redraw the charts
```

## Repository structure

```
├── data/raw/                  # CSVs go here (not committed; see scripts/)
├── scripts/                   # download_data.ps1 / download_data.sh, make_charts.py
├── sql/
│   ├── run_all.sql            # builds everything in order
│   ├── 00_setup/              # schemas
│   ├── 01_load/               # raw tables + \copy
│   ├── 02_quality/            # 41 data-quality checks → dq.issue_log
│   ├── 03_clean/              # typed DDL (PK/FK/indexes) + cleaning rules
│   ├── 04_analysis/           # 00 base views + 7 analysis files
│   └── 05_export/             # writes results/*.csv
├── results/                   # query outputs (CSV) and figures/
├── docs/                      # setup guide, ERD, data-quality log
└── dashboard/                 # Power BI report specification
```

## Licence

Code (SQL and scripts): [MIT](LICENSE). Data: Olist, [Brazilian E-Commerce Public Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), CC BY-NC-SA 4.0; the raw data is not redistributed here.
