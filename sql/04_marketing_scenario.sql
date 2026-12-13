-- 3.3 Synthetic marketing scenario: one row per cohort month and channel.
-- Fixed illustrative inputs, not observed ad data or market benchmarks.
-- Search, Facebook and Display are modeled; other channels have unknown spend.
WITH marketing_parameters AS (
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
)

SELECT
    m.cohort_month,
    p.traffic_source,
    p.spend,
    p.impressions,
    p.clicks
FROM cohort_months AS m
CROSS JOIN marketing_parameters AS p
ORDER BY m.cohort_month, p.traffic_source;
