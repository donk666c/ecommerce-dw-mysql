-- =========================================
-- 2. ODS 原始数据层
-- =========================================

USE ecommerce_dw;

DROP TABLE IF EXISTS ods_user_behavior;

CREATE TABLE ods_user_behavior (
    event_id INT PRIMARY KEY,
    user_id INT,
    product_id INT,
    event_type VARCHAR(20),
    event_time DATETIME
);

INSERT INTO ods_user_behavior
(event_id, user_id, product_id, event_type, event_time)
VALUES
(1, 1001, 101, 'view', '2026-09-20 10:01:00'),
(2, 1001, 102, 'view', '2026-09-20 10:03:00'),
(3, 1001, 101, 'cart', '2026-09-20 10:05:00'),
(4, 1001, 101, 'purchase', '2026-09-20 10:10:00'),
(5, 1002, 101, 'view', '2026-09-20 11:00:00'),
(6, 1002, 103, 'view', '2026-09-20 11:05:00'),
(7, 1002, 103, 'cart', '2026-09-20 11:10:00'),
(8, 1003, 102, 'view', '2026-09-20 12:00:00'),
(9, 1003, 102, 'purchase', '2026-09-20 12:10:00'),
(10, 1004, 101, 'view', '2026-09-21 09:00:00'),
(11, 1004, 101, 'cart', '2026-09-21 09:05:00'),
(12, 1005, 103, 'view', '2026-09-21 10:00:00');
