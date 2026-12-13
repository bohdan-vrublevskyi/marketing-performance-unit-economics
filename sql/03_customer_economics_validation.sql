-- 3.1 Validation: verified in BigQuery on 2026-12-12.
-- Expected: 5689 customers, 8757 unique items, 0 duplicates,
-- 5950 orders, days 0-89, revenue 511711.31, COGS 245956.71,
-- gross profit 265754.60. Source is mutable.
WITH valid_order_items AS (
    SELECT
        oi.id AS order_item_id,
        o.order_id,
        o.user_id,
        DATE(o.created_at) AS purchase_date,
        u.traffic_source,
        oi.sale_price AS revenue,
        i.cost AS cogs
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
),

customer_cohorts AS (
    SELECT
        user_id,
        traffic_source,
        MIN(purchase_date) AS first_purchase_date,
        DATE_TRUNC(MIN(purchase_date), MONTH) AS cohort_month
    FROM valid_order_items
    GROUP BY user_id, traffic_source
    HAVING MIN(purchase_date) >= DATE '2026-01-01'
        AND MIN(purchase_date) < DATE '2026-09-01'
)

SELECT
    COUNT(DISTINCT c.user_id) AS customers,
    COUNT(v.order_item_id) AS item_rows,
    COUNT(DISTINCT v.order_item_id) AS unique_items,
    COUNT(v.order_item_id) -
        COUNT(DISTINCT v.order_item_id) AS duplicate_items,
    COUNT(DISTINCT v.order_id) AS orders,
    MIN(DATE_DIFF(
        v.purchase_date, c.first_purchase_date, DAY
    )) AS min_day,
    MAX(DATE_DIFF(
        v.purchase_date, c.first_purchase_date, DAY
    )) AS max_day,
    ROUND(SUM(v.revenue), 2) AS revenue_90d,
    ROUND(SUM(v.cogs), 2) AS cogs_90d,
    ROUND(SUM(v.revenue) - SUM(v.cogs), 2) AS gross_profit_90d
FROM customer_cohorts AS c
LEFT JOIN valid_order_items AS v
    ON c.user_id = v.user_id
    AND v.purchase_date >= c.first_purchase_date
    AND v.purchase_date < DATE_ADD(
        c.first_purchase_date, INTERVAL 90 DAY
    );

-- 3.2 Historical LTV and break-even CAC by channel.
-- Verified in BigQuery and reconciled to the customer-level CSV on 2026-12-12.
-- Ratios are control calculations; recreate them in Tableau.
WITH valid_order_items AS (
    SELECT
        oi.id AS order_item_id,
        o.order_id,
        o.user_id,
        DATE(o.created_at) AS purchase_date,
        u.traffic_source,
        oi.sale_price AS revenue,
        i.cost AS cogs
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
),

customer_cohorts AS (
    SELECT
        user_id,
        traffic_source,
        MIN(purchase_date) AS first_purchase_date,
        DATE_TRUNC(MIN(purchase_date), MONTH) AS cohort_month
    FROM valid_order_items
    GROUP BY user_id, traffic_source
    HAVING MIN(purchase_date) >= DATE '2026-01-01'
        AND MIN(purchase_date) < DATE '2026-09-01'
),

customer_economics AS (
    SELECT
        c.user_id,
        c.traffic_source,
        c.first_purchase_date,
        c.cohort_month,
        SUM(v.revenue) AS revenue_90d,
        SUM(v.cogs) AS cogs_90d,
        SUM(v.revenue) - SUM(v.cogs) AS gross_profit_90d,
        COUNT(DISTINCT v.order_id) AS orders_90d
    FROM customer_cohorts AS c
    LEFT JOIN valid_order_items AS v
        ON c.user_id = v.user_id
        AND v.purchase_date >= c.first_purchase_date
        AND v.purchase_date < DATE_ADD(
            c.first_purchase_date, INTERVAL 90 DAY
        )
    GROUP BY
        c.user_id,
        c.traffic_source,
        c.first_purchase_date,
        c.cohort_month
)

SELECT
    traffic_source,
    COUNT(*) AS customers,
    SUM(orders_90d) AS orders,
    ROUND(SUM(revenue_90d), 2) AS revenue_90d,
    ROUND(SUM(cogs_90d), 2) AS cogs_90d,
    ROUND(SUM(gross_profit_90d), 2) AS gross_profit_90d,
    ROUND(AVG(revenue_90d), 2) AS revenue_ltv_90d,
    ROUND(AVG(gross_profit_90d), 2) AS gross_profit_ltv_90d,
    ROUND(AVG(gross_profit_90d), 2) AS break_even_cac,
    ROUND(SAFE_DIVIDE(
        SUM(revenue_90d), SUM(orders_90d)
    ), 2) AS aov,
    ROUND(SAFE_DIVIDE(
        SUM(gross_profit_90d), SUM(revenue_90d)
    ) * 100, 2) AS gross_margin_pct
FROM customer_economics
GROUP BY traffic_source
ORDER BY gross_profit_ltv_90d DESC;
