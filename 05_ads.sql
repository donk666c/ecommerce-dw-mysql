-- =========================================
-- 5. ADS 应用数据层
-- =========================================

USE ecommerce_dw;

DROP TABLE IF EXISTS ads_user_behavior_daily;

CREATE TABLE ads_user_behavior_daily (
    event_date DATE PRIMARY KEY,
    total_users INT,
    total_events INT,
    purchase_users INT,
    purchase_count INT
);

INSERT INTO ads_user_behavior_daily
(event_date,
 total_users,
 total_events,
 purchase_users,
 purchase_count)
SELECT
    d.event_date,
    COUNT(DISTINCT b.user_id),
    COUNT(b.event_id),
    d.purchase_users,
    d.purchase_count
FROM dws_user_behavior_daily d
JOIN dwd_user_behavior b
    ON d.event_date = b.event_date
GROUP BY
    d.event_date,
    d.purchase_users,
    d.purchase_count;
