-- =========================================
-- 4. DWS 汇总数据层
-- =========================================

USE ecommerce_dw;

DROP TABLE IF EXISTS dws_user_behavior_daily;

CREATE TABLE dws_user_behavior_daily (
    event_date DATE PRIMARY KEY,
    view_users INT,
    cart_users INT,
    purchase_users INT,
    view_count INT,
    cart_count INT,
    purchase_count INT
);

INSERT INTO dws_user_behavior_daily
(event_date,
 view_users,
 cart_users,
 purchase_users,
 view_count,
 cart_count,
 purchase_count)
SELECT
    event_date,

    COUNT(DISTINCT CASE
        WHEN event_type = 'view'
        THEN user_id
    END),

    COUNT(DISTINCT CASE
        WHEN event_type = 'cart'
        THEN user_id
    END),

    COUNT(DISTINCT CASE
        WHEN event_type = 'purchase'
        THEN user_id
    END),

    SUM(CASE
        WHEN event_type = 'view'
        THEN 1
        ELSE 0
    END),

    SUM(CASE
        WHEN event_type = 'cart'
        THEN 1
        ELSE 0
    END),

    SUM(CASE
        WHEN event_type = 'purchase'
        THEN 1
        ELSE 0
    END)

FROM dwd_user_behavior
GROUP BY event_date;
