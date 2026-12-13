-- 3.1 Customer Economics: one row per mature-cohort customer.
-- The 90-day purchase window includes days 0 through 89.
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
ORDER BY c.cohort_month, c.user_id;
