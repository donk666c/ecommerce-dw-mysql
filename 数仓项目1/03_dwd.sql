-- =========================================
-- 3. DWD 明细数据层
-- =========================================

USE ecommerce_dw;

DROP TABLE IF EXISTS dwd_user_behavior;

CREATE TABLE dwd_user_behavior (
    event_id INT PRIMARY KEY,
    user_id INT,
    product_id INT,
    event_type VARCHAR(20),
    event_time DATETIME,
    event_date DATE
);

INSERT INTO dwd_user_behavior
(event_id, user_id, product_id, event_type, event_time, event_date)
SELECT
    event_id,
    user_id,
    product_id,
    event_type,
    event_time,
    DATE(event_time)
FROM ods_user_behavior;
