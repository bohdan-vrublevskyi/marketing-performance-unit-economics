-- Stage 1: BigQuery & Data Quality
-- 1.1: Source discovery and schema inspection

-- Inspect available source tables
SELECT
    table_name,
    table_type
FROM `bigquery-public-data.thelook_ecommerce.INFORMATION_SCHEMA.TABLES`
ORDER BY table_name;

-- Inspect source table schemas
SELECT
    table_name,
    ordinal_position,
    column_name,
    data_type,
    is_nullable
FROM `bigquery-public-data.thelook_ecommerce.INFORMATION_SCHEMA.COLUMNS`
WHERE table_name IN (
    'users',
    'orders',
    'order_items',
    'products',
    'inventory_items'
)
ORDER BY table_name, ordinal_position;

-- 1.2: Check table volumes and key uniqueness
-- Verified on 2026-12-12: all five keys are unique and non-null.
SELECT
    'users' AS table_name,
    COUNT(*) AS total_rows,
    COUNT(DISTINCT id) AS unique_keys,
    COUNTIF(id IS NULL) AS null_keys,
    COUNT(id) - COUNT(DISTINCT id) AS duplicate_keys
FROM `bigquery-public-data.thelook_ecommerce.users`

UNION ALL

SELECT
    'orders',
    COUNT(*),
    COUNT(DISTINCT order_id),
    COUNTIF(order_id IS NULL),
    COUNT(order_id) - COUNT(DISTINCT order_id)
FROM `bigquery-public-data.thelook_ecommerce.orders`

UNION ALL

SELECT
    'order_items',
    COUNT(*),
    COUNT(DISTINCT id),
    COUNTIF(id IS NULL),
    COUNT(id) - COUNT(DISTINCT id)
FROM `bigquery-public-data.thelook_ecommerce.order_items`

UNION ALL

SELECT
    'products',
    COUNT(*),
    COUNT(DISTINCT id),
    COUNTIF(id IS NULL),
    COUNT(id) - COUNT(DISTINCT id)
FROM `bigquery-public-data.thelook_ecommerce.products`

UNION ALL

SELECT
    'inventory_items',
    COUNT(*),
    COUNT(DISTINCT id),
    COUNTIF(id IS NULL),
    COUNT(id) - COUNT(DISTINCT id)
FROM `bigquery-public-data.thelook_ecommerce.inventory_items`;

-- 1.3: Check source date ranges
-- Observed on 2026-12-12: no null creation dates in these tables.
-- The maximum order_items creation date was 2026-12-16.
SELECT
    'users' AS table_name,
    MIN(DATE(created_at)) AS min_date,
    MAX(DATE(created_at)) AS max_date,
    COUNTIF(created_at IS NULL) AS null_dates
FROM `bigquery-public-data.thelook_ecommerce.users`

UNION ALL

SELECT
    'orders',
    MIN(DATE(created_at)),
    MAX(DATE(created_at)),
    COUNTIF(created_at IS NULL)
FROM `bigquery-public-data.thelook_ecommerce.orders`

UNION ALL

SELECT
    'order_items',
    MIN(DATE(created_at)),
    MAX(DATE(created_at)),
    COUNTIF(created_at IS NULL)
FROM `bigquery-public-data.thelook_ecommerce.order_items`;

-- 1.4: Inspect statuses, returns and acquisition channels
-- Verified on 2026-12-12: five statuses in both tables; returned_at is
-- populated for all Returned rows and null for every other status.
SELECT
    'orders' AS table_name,
    status,
    COUNT(*) AS total_rows,
    COUNTIF(returned_at IS NOT NULL) AS with_return_date
FROM `bigquery-public-data.thelook_ecommerce.orders`
GROUP BY status

UNION ALL

SELECT
    'order_items',
    status,
    COUNT(*),
    COUNTIF(returned_at IS NOT NULL)
FROM `bigquery-public-data.thelook_ecommerce.order_items`
GROUP BY status

ORDER BY table_name, status;

-- Five observed channels; 100,000 users, no null traffic_source values.
SELECT
    traffic_source,
    COUNT(*) AS total_users
FROM `bigquery-public-data.thelook_ecommerce.users`
GROUP BY traffic_source
ORDER BY total_users DESC;

-- 1.5: Check sale prices and product costs
-- Verified on 2026-12-12: no null, zero or negative values in these fields.
SELECT
    'order_items.sale_price' AS field_name,
    ROUND(MIN(sale_price), 2) AS min_value,
    ROUND(MAX(sale_price), 2) AS max_value,
    COUNTIF(sale_price IS NULL) AS null_values,
    COUNTIF(sale_price = 0) AS zero_values,
    COUNTIF(sale_price < 0) AS negative_values
FROM `bigquery-public-data.thelook_ecommerce.order_items`

UNION ALL

SELECT
    'products.cost',
    ROUND(MIN(cost), 2),
    ROUND(MAX(cost), 2),
    COUNTIF(cost IS NULL),
    COUNTIF(cost = 0),
    COUNTIF(cost < 0)
FROM `bigquery-public-data.thelook_ecommerce.products`

UNION ALL

SELECT
    'inventory_items.cost',
    ROUND(MIN(cost), 2),
    ROUND(MAX(cost), 2),
    COUNTIF(cost IS NULL),
    COUNTIF(cost = 0),
    COUNTIF(cost < 0)
FROM `bigquery-public-data.thelook_ecommerce.inventory_items`;

-- 1.6: Check join integrity and field consistency
-- Observed on 2026-12-12: 181,466 joined rows and unique item IDs;
-- all missing-reference counts and reported user/product/status/cost mismatches were zero.
-- Calendar creation dates differed for 81,821 items (45.09%).
-- User and product ID checks with != skip NULL mismatches. See diagnostics 1.6.1.
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT oi.id) AS unique_items,
    COUNTIF(o.order_id IS NULL) AS missing_orders,
    COUNTIF(u.id IS NULL) AS missing_users,
    COUNTIF(p.id IS NULL) AS missing_products,
    COUNTIF(i.id IS NULL) AS missing_inventory,
    COUNTIF(oi.user_id != o.user_id) AS user_mismatches,
    COUNTIF(oi.product_id != i.product_id) AS product_mismatches,
    COUNTIF(oi.status IS DISTINCT FROM o.status) AS status_mismatches,
    COUNTIF(ABS(p.cost - i.cost) > 0.000001) AS cost_mismatches,
    COUNTIF(DATE(oi.created_at) != DATE(o.created_at)) AS date_mismatches
FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
LEFT JOIN `bigquery-public-data.thelook_ecommerce.orders` AS o
    ON oi.order_id = o.order_id
LEFT JOIN `bigquery-public-data.thelook_ecommerce.users` AS u
    ON o.user_id = u.id
LEFT JOIN `bigquery-public-data.thelook_ecommerce.products` AS p
    ON oi.product_id = p.id
LEFT JOIN `bigquery-public-data.thelook_ecommerce.inventory_items` AS i
    ON oi.inventory_item_id = i.id;

-- 1.7: Check customer cohort maturity
-- Verified on 2026-12-12: January-August 2026 contain 5,689 customers
-- in fully mature monthly cohorts under the tested validity rules.
-- September has 402 mature customers out of 912; October-December have none.
-- The proposed 90-day window includes the first purchase date (days 0-89).
WITH first_purchase AS (
    SELECT
        o.user_id,
        MIN(DATE(o.created_at)) AS first_purchase_date
    FROM `bigquery-public-data.thelook_ecommerce.orders` AS o
    JOIN `bigquery-public-data.thelook_ecommerce.order_items` AS oi
        ON o.order_id = oi.order_id
    WHERE o.status = 'Complete'
        AND oi.status = 'Complete'
        AND DATE(o.created_at) <= DATE '2026-12-12'
        AND DATE(o.delivered_at) <= DATE '2026-12-12'
    GROUP BY o.user_id
)

SELECT
    DATE_TRUNC(first_purchase_date, MONTH) AS cohort_month,
    COUNT(*) AS new_customers,
    COUNTIF(
        DATE_ADD(first_purchase_date, INTERVAL 90 DAY)
        <= DATE '2026-12-13'
    ) AS mature_customers
FROM first_purchase
WHERE first_purchase_date >= DATE '2026-01-01'
GROUP BY cohort_month
ORDER BY cohort_month;
