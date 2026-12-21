-- =========================================
-- 6. 业务指标：购买用户转化率
-- =========================================

USE ecommerce_dw;

SELECT
    event_date,
    total_users,
    purchase_users,
    ROUND(
        purchase_users / total_users * 100,
        2
    ) AS purchase_conversion_rate
FROM ads_user_behavior_daily;
