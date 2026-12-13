-- Stage 1: Data quality diagnostics
-- 1.3.1: Inspect future order item creation dates
-- Observed on 2026-12-12 (UTC dates): 1,220 rows dated 2026-12-13 through 2026-12-16.
-- 525, 435, 258 and 2 rows respectively; all five observed statuses affected.
-- The audit and analysis share a cutoff date. This check uses item creation dates.
SELECT
    DATE(created_at) AS created_date,
    status,
    COUNT(*) AS total_rows
FROM `bigquery-public-data.thelook_ecommerce.order_items`
WHERE DATE(created_at) > DATE '2026-12-12'
GROUP BY created_date, status
ORDER BY created_date, status;

-- 1.6.1: Inspect date differences and remaining consistency issues
-- Verified on 2026-12-12 at order item grain: 8,027 before, 99,645 same,
-- 73,794 after order creation date; zero user/product mismatches and
-- zero items on Complete orders with a missing delivery date.
-- 1,258 items were on Complete orders with delivery dates after 2026-12-12.
SELECT
    COUNTIF(DATE(oi.created_at) < DATE(o.created_at))
        AS item_date_before_order,
    COUNTIF(DATE(oi.created_at) = DATE(o.created_at))
        AS same_date,
    COUNTIF(DATE(oi.created_at) > DATE(o.created_at))
        AS item_date_after_order,
    COUNTIF(oi.user_id IS DISTINCT FROM o.user_id)
        AS user_mismatches,
    COUNTIF(oi.product_id IS DISTINCT FROM i.product_id)
        AS product_mismatches,
    COUNTIF(o.status = 'Complete' AND o.delivered_at IS NULL)
        AS complete_without_delivery,
    COUNTIF(o.status = 'Complete'
        AND DATE(o.delivered_at) > DATE '2026-12-12')
        AS complete_with_future_delivery
FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
JOIN `bigquery-public-data.thelook_ecommerce.orders` AS o
    ON oi.order_id = o.order_id
JOIN `bigquery-public-data.thelook_ecommerce.inventory_items` AS i
    ON oi.inventory_item_id = i.id;
