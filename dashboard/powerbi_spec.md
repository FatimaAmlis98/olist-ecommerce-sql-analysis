# Power BI dashboard spec

Two pages, built on the `analytics` views in PostgreSQL. Everything below can be built in Power BI Desktop (free).

## 1. Connect

1. **Home > Get data > PostgreSQL database.** Server `localhost`, Database `olist`, Data Connectivity mode **Import**.
2. Sign in with **Database** credentials (user `postgres` and the password you set when installing PostgreSQL).
3. In the Navigator, tick these views:

| View | Grain | Used for |
|---|---|---|
| `analytics.order_facts` | 1 row per order | most measures |
| `analytics.item_facts` | 1 row per order line | category and seller visuals |
| `analytics.seller_on_time` | 1 row per seller (30+ orders) | seller scatter and quartiles |
| `analytics.late_by_lane` | seller region x customer region | lane heatmap |
| `analytics.review_by_delay` | delay bucket | review drop-off chart |
| `analytics.customer_rfm` | 1 row per customer | repeat rate KPI |
| `analytics.revenue_impact` | scenario | impact table |

No database? Use **Get data > Text/CSV** on the files in `results/`. Pages work the same except the slicers on order-level views.

## 2. Model

* **Date table** (Modeling > New table):
  ```DAX
  Date =
  ADDCOLUMNS (
      CALENDAR ( DATE ( 2017, 1, 1 ), DATE ( 2018, 8, 31 ) ),
      "Year", YEAR ( [Date] ),
      "Month", FORMAT ( [Date], "MMM yyyy" ),
      "MonthStart", DATE ( YEAR ( [Date] ), MONTH ( [Date] ), 1 ),
      "MonthSort", YEAR ( [Date] ) * 100 + MONTH ( [Date] )
  )
  ```
  Mark it as a date table. Sort `Month` by `MonthSort`.
* **Relationships**
  * `Date[Date]` 1 → * `order_facts[purchase_date]`
  * `order_facts[order_id]` 1 → * `item_facts[order_id]` (single direction)
  * `seller_on_time[seller_id]` 1 → * `item_facts[seller_id]`
* **Report-level filter:** `order_facts[in_window] = True` (drops thin edge months, see assumption A4).
* Put all measures in a blank table called `_Measures`.

## 3. Measures (DAX)

```DAX
Revenue =
CALCULATE ( SUM ( order_facts[order_value] ), order_facts[is_delivered] = TRUE () )

Delivered Orders =
CALCULATE ( COUNTROWS ( order_facts ), order_facts[is_delivered] = TRUE () )

Avg Order Value = DIVIDE ( [Revenue], [Delivered Orders] )

Customers =
CALCULATE ( DISTINCTCOUNT ( order_facts[customer_unique_id] ), order_facts[is_delivered] = TRUE () )

Revenue PM =
CALCULATE ( [Revenue], DATEADD ( 'Date'[Date], -1, MONTH ) )

Revenue MoM % = DIVIDE ( [Revenue] - [Revenue PM], [Revenue PM] )

Late Orders =
CALCULATE ( COUNTROWS ( order_facts ), order_facts[is_late] = TRUE () )

Late Rate % =
DIVIDE (
    [Late Orders],
    CALCULATE ( COUNTROWS ( order_facts ), NOT ISBLANK ( order_facts[is_late] ) )
)

Revenue in Late Orders =
CALCULATE ( [Revenue], order_facts[is_late] = TRUE () )

Avg Delivery Days = AVERAGE ( order_facts[delivery_days] )

Avg Review = AVERAGE ( order_facts[review_score] )

Avg Review On Time =
CALCULATE ( [Avg Review], order_facts[is_late] = FALSE () )

Avg Review Late =
CALCULATE ( [Avg Review], order_facts[is_late] = TRUE () )

Review Drop When Late = [Avg Review On Time] - [Avg Review Late]

% 1-2 Star Reviews =
DIVIDE (
    CALCULATE ( COUNTROWS ( order_facts ), order_facts[review_score] <= 2 ),
    CALCULATE ( COUNTROWS ( order_facts ), NOT ISBLANK ( order_facts[review_score] ) )
)

Repeat Customer % =
DIVIDE (
    COUNTROWS ( FILTER ( customer_rfm, customer_rfm[frequency] > 1 ) ),
    COUNTROWS ( customer_rfm )
)

-- Item-level versions (for category and seller visuals, where one order can
-- belong to several categories or sellers).
Item Revenue =
CALCULATE ( SUM ( item_facts[line_value] ), item_facts[is_delivered] = TRUE () )

Item Late Rate % =
DIVIDE (
    CALCULATE ( DISTINCTCOUNT ( item_facts[order_id] ), item_facts[is_late] = TRUE () ),
    CALCULATE ( DISTINCTCOUNT ( item_facts[order_id] ), NOT ISBLANK ( item_facts[is_late] ) )
)
```

Formats: Revenue measures as currency `R$ #,0`; rates as percentage with 1 decimal; reviews as `0.00`.

## 4. Page 1: Executive overview

*Question it answers: how big is the business, how is it trending, and where?*

| # | Visual | Fields / measure | Notes |
|---|---|---|---|
| 1 | 6 KPI cards | `Revenue`, `Delivered Orders`, `Avg Order Value`, `Customers`, `Late Rate %`, `Avg Review` | Top row. Add `Repeat Customer %` as a 7th card if space allows: it is the most surprising number (3%). |
| 2 | Line and clustered column chart | X `Date[Month]`; columns `Revenue`; line `Revenue MoM %` | Shows growth through 2017, the Nov-2017 Black Friday peak, and the 2018 plateau. |
| 3 | Filled map (or Shape map with Brazil states) | Location `order_facts[customer_state]`; colour saturation `Revenue`; tooltip `Late Rate %`, `Avg Delivery Days` | Set the data category of `customer_state` to State or Province, and add "Brazil" via a calculated column if the map misplaces codes. |
| 4 | Clustered bar | Axis `order_facts[customer_state]`; value `Revenue`; top 10 | Sorted descending. SP alone is ~37% of revenue. |
| 5 | Clustered bar | Axis `item_facts[category]`; value `Item Revenue`; top 10 | |
| 6 | Line chart | X `Date[Month]`; `Avg Review` and `Late Rate %` (secondary axis) | Teaser for page 2: the two lines mirror each other. |

**Slicers:** `Date[Month]` (between), `order_facts[customer_state]`, `item_facts[category]`.

## 5. Page 2: Late deliveries and review drop-offs

*Question it answers: what drives late deliveries and low reviews, and what is fixing them worth?*

| # | Visual | Fields / measure | Notes |
|---|---|---|---|
| 1 | 4 KPI cards | `Late Rate %`, `Avg Review On Time`, `Avg Review Late`, `Revenue in Late Orders` | |
| 2 | Clustered column + line | X `review_by_delay[delay_bucket]`; columns `avg_review`; line `pct_1_2_stars` | The cliff: reviews collapse from ~4.0 to 3.3 stars after only 1-3 days late, and to ~1.7 after a week. |
| 3 | Line chart | X `Date[Month]`; `Late Rate %` | Annotate the spikes: Nov-2017 (Black Friday, 12%) and Feb-Mar 2018 (14-19%). |
| 4 | Matrix (heatmap) | Rows `late_by_lane[seller_region]`; columns `late_by_lane[customer_region]`; values `late_rate_pct` | Conditional formatting: background colour scale, white → red. Northeast column stands out. |
| 5 | Scatter chart | X `seller_on_time[on_time_pct]`; Y `seller_on_time[avg_review]`; size `delivered_orders`; legend `on_time_quartile`; details `seller_id` | Shows that slower sellers get worse reviews. |
| 6 | Stacked bar | Axis `seller_on_time[on_time_quartile]`; value `share_of_all_late_pct` (sum) | "Among sellers with 30+ orders, the worst quarter causes 40% of late orders." |
| 7 | Clustered bar | Axis `item_facts[category]`; value `Item Late Rate %`; top 10 | Filter categories with fewer than 100 orders using a visual-level filter on `Delivered Orders`. |
| 8 | Table | `revenue_impact`: `scenario`, `late_orders_avoided_per_year`, `gmv_de_risked_per_year`, `recovered_repeat_revenue_per_year` | The "so what". |

**Slicers:** `Date[Month]`, `order_facts[customer_state]`, `seller_on_time[seller_state]`, `seller_on_time[on_time_quartile]`.

## 6. Screenshots for the README

Save each page as PNG (File > Export > Export to PDF, or a screenshot tool) to `dashboard/page1_overview.png` and `dashboard/page2_late_deliveries.png`. Then add them to the README next to the charts.
