/* ============================================================
   E-Commerce Data QA & Merchant Trend Analysis
   Dataset : Olist Brazilian E-Commerce Public Dataset (Kaggle)
   Tables  : orders, order_items, products, sellers
   ============================================================ */


/* ---------- 1. STRUCTURE CHECK ---------- */

-- Row counts across all 4 tables, to confirm expected volume post-load
SELECT 'orders' AS table_name, COUNT(*) AS row_count FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'products',    COUNT(*) FROM products
UNION ALL SELECT 'sellers',     COUNT(*) FROM sellers;


/* ---------- 2. NULL DETECTION ---------- */

-- Critical columns in orders
SELECT
    COUNT(*) AS total_rows,
    SUM(CASE WHEN order_id IS NULL THEN 1 ELSE 0 END)                       AS null_order_id,
    SUM(CASE WHEN order_status IS NULL THEN 1 ELSE 0 END)                   AS null_status,
    SUM(CASE WHEN order_purchase_timestamp IS NULL THEN 1 ELSE 0 END)       AS null_purchase_ts,
    SUM(CASE WHEN order_delivered_customer_date IS NULL THEN 1 ELSE 0 END)  AS null_delivered_date
FROM orders;
-- Result: 2,965 NULL delivery dates -> all correspond to non-delivered orders (expected, not an error)

-- Critical columns in order_items
SELECT
    COUNT(*) AS total_rows,
    SUM(CASE WHEN seller_id IS NULL THEN 1 ELSE 0 END)     AS null_seller_id,
    SUM(CASE WHEN price IS NULL THEN 1 ELSE 0 END)         AS null_price,
    SUM(CASE WHEN freight_value IS NULL THEN 1 ELSE 0 END) AS null_freight_value
FROM order_items;


/* ---------- 3. DUPLICATE DETECTION ---------- */

-- Duplicate order_id in orders (should return zero rows)
SELECT order_id, COUNT(*) AS cnt
FROM orders
GROUP BY order_id
HAVING COUNT(*) > 1;

-- Duplicate line items within an order (should return zero rows)
SELECT order_id, order_item_id, COUNT(*) AS cnt
FROM order_items
GROUP BY order_id, order_item_id
HAVING COUNT(*) > 1;


/* ---------- 4. REFERENTIAL INTEGRITY ---------- */

-- order_items with no matching parent order
SELECT COUNT(*) AS orphan_count
FROM order_items oi
LEFT JOIN orders o ON oi.order_id = o.order_id
WHERE o.order_id IS NULL;

-- order_items with no matching product
SELECT COUNT(*) AS orphan_count
FROM order_items oi
LEFT JOIN products p ON oi.product_id = p.product_id
WHERE p.product_id IS NULL;

-- order_items with no matching seller
SELECT COUNT(*) AS orphan_count
FROM order_items oi
LEFT JOIN sellers s ON oi.seller_id = s.seller_id
WHERE s.seller_id IS NULL;


/* ---------- 5. ORDER STATUS DISTRIBUTION ---------- */

SELECT
    order_status,
    COUNT(*) AS count,
    ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM orders), 2) AS pct
FROM orders
GROUP BY order_status
ORDER BY count DESC;


/* ---------- 6. DELIVERY DELAY ANOMALY DETECTION ---------- */

-- Monthly late-delivery rate and average delivery time
SELECT
    STRFTIME('%Y-%m', order_purchase_timestamp) AS order_month,
    COUNT(*) AS delivered_orders,
    SUM(CASE WHEN order_delivered_customer_date > order_estimated_delivery_date
             THEN 1 ELSE 0 END) AS late_deliveries,
    ROUND(AVG(JULIANDAY(order_delivered_customer_date)
              - JULIANDAY(order_purchase_timestamp)), 1) AS avg_days_to_deliver
FROM orders
WHERE order_status = 'delivered'
  AND order_delivered_customer_date IS NOT NULL
  AND order_estimated_delivery_date IS NOT NULL
GROUP BY order_month
ORDER BY order_month;
-- Peak anomaly: 2018-03 -> 1,496 late deliveries, avg. 16.3 days to deliver

-- Business-rule violation: order delivered to customer BEFORE it was scanned by carrier
-- (logically impossible sequence -> data quality flag)
SELECT COUNT(*) AS violation_count
FROM orders
WHERE order_delivered_customer_date IS NOT NULL
  AND order_delivered_carrier_date IS NOT NULL
  AND order_delivered_customer_date < order_delivered_carrier_date;
-- Result: 23 violations flagged


/* ---------- 7. MONTHLY GMV TREND ---------- */

SELECT
    STRFTIME('%Y-%m', o.order_purchase_timestamp) AS order_month,
    ROUND(SUM(oi.price + oi.freight_value), 2) AS gmv,
    ROUND(SUM(oi.price), 2)          AS product_revenue,
    ROUND(SUM(oi.freight_value), 2)  AS freight_revenue,
    COUNT(DISTINCT oi.order_id)      AS order_count,
    ROUND(SUM(oi.price + oi.freight_value) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON o.order_id = oi.order_id
WHERE o.order_status = 'delivered'
GROUP BY order_month
HAVING COUNT(DISTINCT o.order_id) > 10   -- exclude near-zero-volume ramp-up months
ORDER BY order_month;
-- Peak: 2017-11 -> R$1,153,364.20 GMV (~8x growth vs. Jan 2017)


/* ---------- 8. PRICING OUTLIER DETECTION ---------- */

-- Categories where the max price is more than 5x the category average
SELECT
    p.product_category_name,
    ROUND(MIN(oi.price), 2) AS min_price,
    ROUND(MAX(oi.price), 2) AS max_price,
    ROUND(AVG(oi.price), 2) AS avg_price,
    COUNT(*) AS item_count
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
GROUP BY p.product_category_name
HAVING MAX(oi.price) > AVG(oi.price) * 5
ORDER BY max_price DESC;

-- Suspiciously cheap items (under R$1)
SELECT oi.order_id, oi.product_id, oi.price, p.product_category_name
FROM order_items oi
JOIN products p ON oi.product_id = p.product_id
WHERE oi.price < 1
ORDER BY oi.price ASC;


/* ---------- 9. BUSINESS RULE VIOLATION: FREIGHT > PRICE ---------- */

-- An item's shipping cost exceeding its own price is a strong outlier signal
SELECT
    COUNT(*) AS total_violations,
    ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM order_items), 2) AS pct_of_items
FROM order_items
WHERE freight_value > price;

-- Sellers with the most freight > price violations
SELECT seller_id, COUNT(*) AS violation_count
FROM order_items
WHERE freight_value > price
GROUP BY seller_id
ORDER BY violation_count DESC;


/* ---------- 10. SELLER-LEVEL ANOMALY & TREND ANALYSIS ---------- */

-- Top sellers by order volume and revenue
SELECT
    s.seller_id, s.seller_city, s.seller_state,
    COUNT(DISTINCT oi.order_id) AS total_orders,
    ROUND(SUM(oi.price), 2) AS total_revenue,
    ROUND(AVG(oi.price), 2) AS avg_price
FROM order_items oi
JOIN sellers s ON oi.seller_id = s.seller_id
GROUP BY s.seller_id, s.seller_city, s.seller_state
ORDER BY total_orders DESC
LIMIT 20;

-- Sellers whose average price deviates >R$100 from the platform-wide average
-- (flags sellers who may be mispricing, or operating in an unusual niche)
SELECT
    oi.seller_id,
    COUNT(*) AS item_sold,
    ROUND(AVG(oi.price), 2) AS avg_price,
    ROUND((SELECT AVG(price) FROM order_items), 2) AS overall_avg_price,
    ROUND(AVG(oi.price) - (SELECT AVG(price) FROM order_items), 2) AS price_deviation
FROM order_items oi
GROUP BY oi.seller_id
HAVING ABS(price_deviation) > 100
ORDER BY price_deviation DESC;
