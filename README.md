# E-Commerce Data QA & Merchant Trend Analysis

End-to-end SQL data quality audit and merchant trend analysis across ~100K real e-commerce orders — validating referential integrity across 4 joined tables, detecting delivery and pricing anomalies, and tracking GMV growth, all documented in a structured Pass/Flag/Note QA log.

## Problem

A dataset is only as useful as it is trustworthy. Before any business insight — delivery performance, GMV trend, merchant pricing behavior — can be reported with confidence, the underlying data has to be proven clean: no duplicate records, no broken joins, no silent nulls, and no values that violate basic business logic (a shipment can't cost more than the item, an order can't be delivered before the carrier scans it). This project runs that audit end-to-end, then builds the trend analysis on top of it.

## Dataset

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) — real, anonymized commercial order data from ~100K orders placed across multiple marketplaces in Brazil (2016–2018). Four tables used here:

| Table | Rows | Role |
|---|---|---|
| `orders` | 99,441 | order status, purchase/delivery timestamps |
| `order_items` | 112,650 | line-item price, freight, product & seller keys |
| `products` | 32,951 | product category and attributes |
| `sellers` | 3,095 | seller location |

Full dataset available at the Kaggle link above; `data/` in this repo contains small samples (50 rows/table) for structure reference only.

## Data Quality Checks

| Check | Result | Status |
|---|---|---|
| Duplicate `order_id` | 0 | ✅ Pass |
| Duplicate line items (`order_id` + `order_item_id`) | 0 | ✅ Pass |
| Orphaned `order_items` → `orders` join | 0 | ✅ Pass |
| Orphaned `order_items` → `products` join | 0 | ✅ Pass |
| Orphaned `order_items` → `sellers` join | 0 | ✅ Pass |
| NULL `order_status` / `order_id` | 0 | ✅ Pass |
| NULL delivery date | 2,965 | ℹ️ Note — all correspond to non-delivered orders, expected |
| Items priced under R$1.00 | 3 | 🚩 Flag |
| Freight cost > item price | 4,124 items (3.66%) | 🚩 Flag — business rule violation |
| Delivered before carrier scan | 23 orders | 🚩 Flag — logically impossible sequence |

Zero duplicate order IDs and clean referential integrity across all three joins confirmed the dataset was safe to build trend analysis on top of, before any aggregation began.

## Anomaly Detection

**Delivery delay.** 8.1% of delivered orders (7,826 of 96,470) arrived after their estimated delivery date, averaged across 23 months. March 2018 stood out as a clear peak anomaly — 1,496 late deliveries that month alone, averaging 16.3 days late, more than double the rate of surrounding months.

![Late delivery trend by month](charts/late_delivery_trend.png)

**Pricing outliers.** Categories where the maximum item price exceeded 5x the category average were flagged for review — `utilidades_domesticas` (household goods) topped the list at a R$6,735 max against a R$90.79 average. Full breakdown in `sql/qa_analysis_queries.sql`.

## Business Insights

**GMV growth.** Monthly gross merchandise value grew roughly 8x from January 2017 (R$127K) to a peak of R$1,153,364 in November 2017 — consistent with Olist's real-world seller-marketplace expansion during that period.

![Monthly GMV trend](charts/gmv_trend.png)

**Merchant-level anomalies.** Seller-level pricing was compared against the platform-wide average to surface sellers whose pricing deviated significantly (>R$100) from the norm — useful for identifying either premium-niche sellers or potential mispricing/data entry errors worth a manual review.

## Dashboard

The full audit was also rebuilt as an interactive 3-page Power BI dashboard — a star-schema data model (4 tables, DAX measures for every metric verified in the SQL analysis above) rather than a static export, so the same checks can be explored and filtered directly.

**Overview** — headline KPIs (Total Orders, Late Delivery Rate, Avg Order Value, GMV) alongside the GMV and late-delivery trend lines by month.

![Dashboard overview](screenshots/Overview.png)

**Delivery & Anomaly Detail** — month-by-month breakdown of delivered orders, average delivery time, and late deliveries, plus live counts for all three business-rule violations (freight > price, sub-R$1 items, delivered-before-carrier-scan), with a month slicer to drill into the March 2018 anomaly directly.

![Delivery and anomaly detail](screenshots/Delivery%20and%20Anomaly%20Detail.png)

**Merchant & Pricing Analysis** — top 20 sellers by revenue, and the full set of pricing-outlier categories (54 of 74 total categories exceed the 5x max-to-average threshold), both filtered live via DAX measures rather than pre-computed.

![Merchant and pricing analysis](screenshots/Merchant%20and%20Pricing%20Analysis.png)

Dashboard file: `Olist_Dashboard.pbix` (open in Power BI Desktop).

## QA Summary Log

Findings were tracked in a structured Pass / Flag / Note format rather than left as scattered query outputs — the format used across this audit:

| Check | Result | Note | Status |
|---|---|---|---|
| Duplicate Order IDs | 0 | — | Pass |
| NULL Order Status | 0 | — | Pass |
| NULL Delivery Date | 2,965 | Non-delivered orders | Note |
| Price < R$1.00 | 3 rows | `construcao_ferramentas_construcao` category | Flag |
| Late delivery rate | 8.1% | Peak late deliveries in 2018-03 | Note |
| GMV trend | ~8x growth | Peaked Jan → Nov 2017 | Healthy |
| Freight value > order value | 4,125 | Order can't cost less than its own shipping | Flag |
| Delivered before carrier scan | 23 | Logically impossible sequence | Flag |

Full log with formulas: `qa_log/Olist_QA_Analysis.xlsx`.

## Repo Contents

```
sql/
  qa_analysis_queries.sql     # full commented SQL — structure checks through trend analysis
data/
  sample_orders.csv           # 50-row structure sample
  sample_order_items.csv
  sample_products.csv
  sample_sellers.csv
qa_log/
  Olist_QA_Analysis.xlsx      # pivoted outputs + QA Summary (Pass/Flag/Note) sheet
charts/
  late_delivery_trend.png
  gmv_trend.png
screenshots/
  Overview.png
  Delivery and Anomaly Detail.png
  Merchant and Pricing Analysis.png
Olist_Dashboard.pbix           # interactive 3-page Power BI dashboard
```

## Tools

SQL (SQLite / DB Browser) — joins, aggregations, window-style monthly grouping, NULL & duplicate detection · Power BI — star-schema data modelling, DAX measures, interactive filtering (Top N, business-rule flags) · Excel — Pivot Tables, structured QA documentation · Python (pandas, matplotlib) — chart generation for this write-up
