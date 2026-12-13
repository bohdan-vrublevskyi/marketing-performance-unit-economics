-- Final dashboard data: one row per cohort month and traffic source.
-- Marketing inputs are synthetic; absent scenarios remain NULL.
WITH valid_order_items AS (
    SELECT
        oi.id AS order_item_id,
        o.order_id,
        o.user_id,
        u.traffic_source,
        DATE(o.created_at) AS purchase_date,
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
        c.cohort_month,
        c.traffic_source,
        COUNT(DISTINCT v.order_id) AS orders_90d,
        SUM(v.revenue) AS revenue_90d,
        SUM(v.cogs) AS cogs_90d,
        SUM(v.revenue) - SUM(v.cogs) AS gross_profit_90d
    FROM customer_cohorts AS c
    JOIN valid_order_items AS v
        ON c.user_id = v.user_id
        AND v.purchase_date >= c.first_purchase_date
        AND v.purchase_date < DATE_ADD(
            c.first_purchase_date, INTERVAL 90 DAY
        )
    GROUP BY c.user_id, c.cohort_month, c.traffic_source
),

cohort_economics AS (
    SELECT
        cohort_month,
        traffic_source,
        COUNT(*) AS new_customers,
        SUM(orders_90d) AS orders_90d,
        SUM(revenue_90d) AS revenue_90d,
        SUM(cogs_90d) AS cogs_90d,
        SUM(gross_profit_90d) AS gross_profit_90d
    FROM customer_economics
    GROUP BY cohort_month, traffic_source
),

channel_parameters AS (
    SELECT 'Search' AS traffic_source,
        15000 AS spend, 500000 AS impressions, 15000 AS clicks
    UNION ALL
    SELECT 'Facebook', 2000, 250000, 2500
    UNION ALL
    SELECT 'Display', 1000, 400000, 2000
),

marketing_spend AS (
    SELECT
        cohort_month,
        p.traffic_source,
        p.spend,
        p.impressions,
        p.clicks
    FROM channel_parameters AS p
    CROSS JOIN UNNEST(
        GENERATE_DATE_ARRAY(
            DATE '2026-01-01',
            DATE '2026-08-01',
            INTERVAL 1 MONTH
        )
    ) AS cohort_month
)

SELECT
    c.*,
    m.spend,
    m.impressions,
    m.clicks,
    m.traffic_source IS NOT NULL AS has_marketing_scenario
FROM cohort_economics AS c
LEFT JOIN marketing_spend AS m
    ON c.cohort_month = m.cohort_month
    AND c.traffic_source = m.traffic_source
ORDER BY c.cohort_month, c.traffic_source;
