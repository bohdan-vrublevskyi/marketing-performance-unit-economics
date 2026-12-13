-- Stage 2.1: Valid order items
-- Grain: one row per order_item_id.
-- Source: synthetic TheLook eCommerce; calendar cutoff, not a frozen snapshot.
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
    AND DATE(o.delivered_at) <= DATE '2026-12-12';

-- Stage 2.2: Mature customer cohorts (January-August 2026)
-- Grain: one row per user_id; first purchase across all valid history.
-- Run this statement separately from the previous query.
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
GROUP BY user_id, traffic_source
HAVING MIN(purchase_date) >= DATE '2026-01-01'
    AND MIN(purchase_date) < DATE '2026-09-01';
