-- 3.4 Scenario validation: monthly cohort aggregates joined to synthetic spend.
-- One conversion per modeled new customer; CPA equals CAC under this assumption.
-- LTV/CAC simplifies to total gross profit / spend for the same population.
-- Control query only. Tableau calculates the dashboard metrics.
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
),

cohort_economics AS (
    SELECT
        cohort_month,
        traffic_source,
        COUNT(*) AS new_customers,
        SUM(revenue_90d) AS revenue_90d,
        SUM(gross_profit_90d) AS gross_profit_90d
    FROM customer_economics
    GROUP BY cohort_month, traffic_source
),

marketing_parameters AS (
    SELECT 'Search' AS traffic_source,
        15000 AS spend,
        500000 AS impressions,
        15000 AS clicks

    UNION ALL

    SELECT 'Facebook', 2000, 250000, 2500

    UNION ALL

    SELECT 'Display', 1000, 400000, 2000
),

cohort_months AS (
    SELECT cohort_month
    FROM UNNEST(
        GENERATE_DATE_ARRAY(
            DATE '2026-01-01',
            DATE '2026-08-01',
            INTERVAL 1 MONTH
        )
    ) AS cohort_month
),

marketing_spend AS (
    SELECT
        m.cohort_month,
        p.traffic_source,
        p.spend,
        p.impressions,
        p.clicks
    FROM cohort_months AS m
    CROSS JOIN marketing_parameters AS p
)

SELECT
    m.traffic_source,
    COUNT(*) AS scenario_rows,
    COUNT(DISTINCT m.cohort_month) AS unique_months,
    COUNTIF(c.new_customers IS NULL) AS unmatched_rows,
    COUNTIF(
        m.spend < 0 OR m.impressions < 0 OR m.clicks < 0
        OR m.clicks > m.impressions
        OR c.new_customers > m.clicks
        OR c.new_customers < 0
        OR m.spend IS NULL OR m.impressions IS NULL OR m.clicks IS NULL
    ) AS invalid_rows,
    SUM(c.new_customers) AS new_customers,
    SUM(m.spend) AS spend,
    SUM(m.impressions) AS impressions,
    SUM(m.clicks) AS clicks,
    ROUND(SUM(c.revenue_90d), 2) AS revenue_90d,
    ROUND(SUM(c.gross_profit_90d), 2) AS gross_profit_90d,
    ROUND(SAFE_DIVIDE(SUM(m.clicks), SUM(m.impressions)) * 100, 2) AS ctr_pct,
    ROUND(SAFE_DIVIDE(SUM(m.spend), SUM(m.clicks)), 2) AS cpc,
    ROUND(SAFE_DIVIDE(SUM(m.spend), SUM(m.impressions)) * 1000, 2) AS cpm,
    ROUND(SAFE_DIVIDE(SUM(c.new_customers), SUM(m.clicks)) * 100, 2) AS cr_pct,
    ROUND(SAFE_DIVIDE(SUM(m.spend), SUM(c.new_customers)), 2) AS cac,
    ROUND(SAFE_DIVIDE(SUM(c.revenue_90d), SUM(m.spend)), 2) AS roas_90d,
    ROUND(SAFE_DIVIDE(SUM(c.gross_profit_90d) - SUM(m.spend), SUM(m.spend)) * 100, 2) AS romi_90d_pct,
    ROUND(SAFE_DIVIDE(SUM(c.gross_profit_90d), SUM(m.spend)), 2) AS ltv_cac
FROM marketing_spend AS m
LEFT JOIN cohort_economics AS c
    ON m.cohort_month = c.cohort_month
    AND m.traffic_source = c.traffic_source
GROUP BY m.traffic_source
ORDER BY m.traffic_source;
