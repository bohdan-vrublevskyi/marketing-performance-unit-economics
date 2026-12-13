-- Stage 2.1: Valid order items validation
-- Baseline on 2026-12-12 (mutable source): 44097 items, 0 NULL IDs,
-- 0 duplicates, 30373 orders and 26866 customers.
WITH valid_order_items AS (
    SELECT
        oi.id AS order_item_id,
        o.order_id,
        o.user_id,
        DATE(o.created_at) AS purchase_date,
        u.traffic_source,
        oi.sale_price AS revenue,
        i.cost AS cogs,
        oi.sale_price - i.cost AS gross_profit
    FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
    JOIN `bigquery-public-data.thelook_ecommerce.orders` AS o
        ON oi.order_id = o.order_id
    JOIN `bigquery-public-data.thelook_ecommerce.users` AS u
        ON o.user_id = u.id
    JOIN `bigquery-public-data.thelook_ecommerce.inventory_items` AS i
        ON oi.inventory_item_id = i.id
    WHERE o.status = 'Complete'
        AND oi.status = 'Complete'
        AND DATE(o.created_at) <= DATE '2026-12-12'
        AND DATE(o.delivered_at) <= DATE '2026-12-12'
)
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT order_item_id) AS unique_items,
    COUNTIF(order_item_id IS NULL) AS null_items,
    COUNT(order_item_id) - COUNT(DISTINCT order_item_id) AS duplicate_items,
    COUNT(DISTINCT order_id) AS total_orders,
    COUNT(DISTINCT user_id) AS total_customers,
    MIN(purchase_date) AS min_purchase_date,
    MAX(purchase_date) AS max_purchase_date,
    ROUND(SUM(revenue), 2) AS total_revenue,
    ROUND(SUM(cogs), 2) AS total_cogs,
    ROUND(SUM(gross_profit), 2) AS total_gross_profit
FROM valid_order_items;

-- Stage 2.2: All observed customers (unfiltered cohort reference)
-- Verified on 2026-12-12: 26866 distinct customers, no duplicate users or NULLs.
-- The mature cohort query was reconciled with this export and the Stage 2.1 export.
-- Expected mature cohorts: Jan-Aug 2026; 5689 customers, all mature at cutoff.
WITH valid_order_items AS (
    SELECT
        oi.id AS order_item_id,
        o.order_id,
        o.user_id,
        DATE(o.created_at) AS purchase_date,
        u.traffic_source,
        oi.sale_price AS revenue,
        i.cost AS cogs,
        oi.sale_price - i.cost AS gross_profit
    FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
    JOIN `bigquery-public-data.thelook_ecommerce.orders` AS o
        ON oi.order_id = o.order_id
    JOIN `bigquery-public-data.thelook_ecommerce.users` AS u
        ON o.user_id = u.id
    JOIN `bigquery-public-data.thelook_ecommerce.inventory_items` AS i
        ON oi.inventory_item_id = i.id
    WHERE o.status = 'Complete'
        AND oi.status = 'Complete'
        AND DATE(o.created_at) <= DATE '2026-12-12'
        AND DATE(o.delivered_at) <= DATE '2026-12-12'
)

SELECT
    user_id,
    traffic_source,
    MIN(purchase_date) AS first_purchase_date,
    DATE_TRUNC(MIN(purchase_date), MONTH) AS cohort_month
FROM valid_order_items
GROUP BY user_id, traffic_source;
