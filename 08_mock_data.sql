-- =========================================
-- 电商用户行为离线数仓 —— 一键执行版
-- 环境：MySQL 8.0+（用到递归 CTE，5.7 跑不了）
-- 用法：MySQL Workbench 里打开本文件，点闪电图标执行全部
-- 说明：可重复执行，每次都是全量重建
-- =========================================


-- =========================================
-- 0. 建库（已存在就跳过，不报错）
-- =========================================

CREATE DATABASE IF NOT EXISTS ecommerce_dw
    DEFAULT CHARACTER SET utf8mb4;

USE ecommerce_dw;


-- =========================================
-- 1. 全部重建表
--    用 DROP + CREATE 而不是 CREATE IF NOT EXISTS：
--    IF NOT EXISTS 只跳过建表，不会清空数据、也不会更新表结构
-- =========================================

DROP TABLE IF EXISTS ads_user_behavior_daily;
DROP TABLE IF EXISTS dws_user_behavior_daily;
DROP TABLE IF EXISTS dwd_user_behavior;
DROP TABLE IF EXISTS ods_user_behavior;


-- ---------- ODS 原始数据层 ----------
-- event_id 用自增，避免每次手写编号、也避免重复执行撞主键

CREATE TABLE ods_user_behavior (
    event_id    INT PRIMARY KEY AUTO_INCREMENT,
    user_id     INT,
    product_id  INT,
    event_type  VARCHAR(20),
    event_time  DATETIME
);


-- ---------- DWD 明细数据层 ----------

CREATE TABLE dwd_user_behavior (
    event_id    INT PRIMARY KEY,
    user_id     INT,
    product_id  INT,
    event_type  VARCHAR(20),
    event_time  DATETIME,
    event_date  DATE
);


-- ---------- DWS 汇总数据层 ----------
-- event_date 为主键：一天只有一行，重跑必须覆盖不能追加

CREATE TABLE dws_user_behavior_daily (
    event_date      DATE PRIMARY KEY,
    view_users      INT,
    cart_users      INT,
    purchase_users  INT,
    view_count      INT,
    cart_count      INT,
    purchase_count  INT
);


-- ---------- ADS 应用数据层 ----------

CREATE TABLE ads_user_behavior_daily (
    event_date      DATE PRIMARY KEY,
    total_users     INT,
    total_events    INT,
    purchase_users  INT,
    purchase_count  INT
);


-- =========================================
-- 2. 生成模拟埋点数据
--    2000 用户 x 30 天，约 20 万条事件
--    核心：一行种子派生 view / cart / purchase，
--    保证"支付前一定加购、加购前一定浏览"
-- =========================================

SET SESSION cte_max_recursion_depth = 100000;

DROP TEMPORARY TABLE IF EXISTS tmp_seed;

CREATE TEMPORARY TABLE tmp_seed (
    user_id     INT,
    product_id  INT,
    event_date  DATE,
    event_time  DATETIME,
    r1          DOUBLE,
    r2          DOUBLE
);

INSERT INTO tmp_seed (user_id, product_id, event_date, event_time, r1, r2)
WITH RECURSIVE
u AS (SELECT 1 AS n UNION ALL SELECT n + 1 FROM u WHERE n < 2000),
d AS (SELECT 0 AS n UNION ALL SELECT n + 1 FROM d WHERE n < 29),
k AS (SELECT 1 AS n UNION ALL SELECT n + 1 FROM k WHERE n < 3)
SELECT
    u.n,
    ((u.n * 7 + d.n * 13 + k.n * 17) % 500) + 1,
    DATE_ADD('2026-09-01', INTERVAL d.n DAY),
    DATE_ADD(
        DATE_ADD('2026-09-01', INTERVAL d.n DAY),
        INTERVAL (8 * 3600 + ((u.n * 37 + k.n * 11) % 43200)) SECOND
    ),
    RAND(),
    RAND()
FROM u
CROSS JOIN d
CROSS JOIN k
WHERE RAND() < 0.72;


INSERT INTO ods_user_behavior (user_id, product_id, event_type, event_time)
SELECT user_id, product_id, 'view', event_time
FROM tmp_seed;

INSERT INTO ods_user_behavior (user_id, product_id, event_type, event_time)
SELECT user_id, product_id, 'cart', DATE_ADD(event_time, INTERVAL 2 MINUTE)
FROM tmp_seed
WHERE r1 < 0.35;

INSERT INTO ods_user_behavior (user_id, product_id, event_type, event_time)
SELECT user_id, product_id, 'purchase', DATE_ADD(event_time, INTERVAL 5 MINUTE)
FROM tmp_seed
WHERE r1 < 0.35 AND r2 < 0.40;

DROP TEMPORARY TABLE IF EXISTS tmp_seed;


-- =========================================
-- 3. DWD 层：明细 + 打上日期分区字段
-- =========================================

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


-- =========================================
-- 4. DWS 层：按天做漏斗汇总
-- =========================================

INSERT INTO dws_user_behavior_daily
(event_date, view_users, cart_users, purchase_users,
 view_count, cart_count, purchase_count)
SELECT
    event_date,
    COUNT(DISTINCT CASE WHEN event_type = 'view'     THEN user_id END),
    COUNT(DISTINCT CASE WHEN event_type = 'cart'     THEN user_id END),
    COUNT(DISTINCT CASE WHEN event_type = 'purchase' THEN user_id END),
    SUM(CASE WHEN event_type = 'view'     THEN 1 ELSE 0 END),
    SUM(CASE WHEN event_type = 'cart'     THEN 1 ELSE 0 END),
    SUM(CASE WHEN event_type = 'purchase' THEN 1 ELSE 0 END)
FROM dwd_user_behavior
GROUP BY event_date;


-- =========================================
-- 5. ADS 层：对外指标表
-- =========================================

INSERT INTO ads_user_behavior_daily
(event_date, total_users, total_events, purchase_users, purchase_count)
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


-- =========================================
-- 6. 校验一：各层行数
-- =========================================

SELECT 'ODS' AS layer, COUNT(*) AS row_cnt FROM ods_user_behavior
UNION ALL SELECT 'DWD', COUNT(*) FROM dwd_user_behavior
UNION ALL SELECT 'DWS', COUNT(*) FROM dws_user_behavior_daily
UNION ALL SELECT 'ADS', COUNT(*) FROM ads_user_behavior_daily;


-- =========================================
-- 7. 校验二：事件类型分布
-- =========================================

SELECT event_type,
       COUNT(*)                AS event_cnt,
       COUNT(DISTINCT user_id) AS user_cnt
FROM ods_user_behavior
GROUP BY event_type
ORDER BY event_cnt DESC;


-- =========================================
-- 8. 校验三：DWS / ADS 抽样
-- =========================================

SELECT * FROM dws_user_behavior_daily ORDER BY event_date LIMIT 5;

SELECT * FROM ads_user_behavior_daily ORDER BY event_date LIMIT 5;


-- =========================================
-- 9. 业务指标：购买用户转化率
-- =========================================

SELECT
    event_date,
    total_users,
    purchase_users,
    ROUND(purchase_users / total_users * 100, 2) AS purchase_conversion_rate
FROM ads_user_behavior_daily
ORDER BY event_date
LIMIT 10;


-- =========================================
-- 10. 数据质量校验：是否存在"支付了但没有加购记录"
--     正常结果必须是 0
-- =========================================

SELECT COUNT(*) AS purchase_without_cart
FROM ods_user_behavior p
WHERE p.event_type = 'purchase'
  AND p.event_time >= '2026-09-01'
  AND p.event_time <  '2026-09-02'
  AND NOT EXISTS (
        SELECT 1
        FROM ods_user_behavior c
        WHERE c.event_type = 'cart'
          AND c.user_id    = p.user_id
          AND c.product_id = p.product_id
          AND c.event_time < p.event_time
      );


-- =========================================
-- 可选：想算 GMV / 客单价，再补这两个字段
-- （先执行这两行，然后在造数据处补 price 即可）
-- =========================================
-- ALTER TABLE ods_user_behavior ADD COLUMN price DECIMAL(10,2) DEFAULT NULL;
-- ALTER TABLE dwd_user_behavior ADD COLUMN price DECIMAL(10,2) DEFAULT NULL;
