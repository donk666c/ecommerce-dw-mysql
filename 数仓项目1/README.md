# 电商用户行为离线数仓（MySQL）

基于 MySQL 8.0 的用户行为埋点数仓练习项目，按 **ODS → DWD → DWS → ADS** 四层组织，产出日粒度用户行为漏斗指标。

> 环境要求：**MySQL 8.0 及以上**（`08_mock_data.sql` 用到递归 CTE，5.7 不支持）。

## 分层设计

| 层 | 表名 | 职责 |
| --- | --- | --- |
| ODS | `ods_user_behavior` | 贴源存放埋点数据，字段与源一致，不做任何加工；`event_id` 自增主键 |
| DWD | `dwd_user_behavior` | 保留明细，派生 `event_date` 字段，便于按天聚合 |
| DWS | `dws_user_behavior_daily` | 按天汇总浏览 / 加购 / 支付的用户数与次数，`event_date` 为主键 |
| ADS | `ads_user_behavior_daily` | 对外指标表，输出活跃用户、事件总数、支付人数，供上层取数 |

约定：**上层只读下层，禁止跨层反向引用**，避免加工逻辑散落在各处。

## 目录结构

```
.
├── 01_create_database.sql   建库
├── 02_ods.sql               ODS 层建表 + 写入样本数据
├── 03_dwd.sql               DWD 层加工
├── 04_dws.sql               DWS 层按天汇总
├── 05_ads.sql               ADS 层指标表
├── 06_metrics.sql           业务指标查询（购买转化率）
├── 07_check.sql             各层结果校验
├── 08_mock_data.sql         一键生成约 20 万行模拟数据的完整链路
└── README.md
```

## 快速开始

### 方式一：样本数据（01 ~ 07）

按序号依次执行 01 → 07，用于验证分层流程是否跑通。

每个脚本自带 `USE ecommerce_dw;` 和建表前的 `DROP TABLE IF EXISTS`，**可以重复执行**，不会残留上一轮数据。

预期结果：

| 层 | 行数 |
| --- | --- |
| ODS | 12 |
| DWD | 12 |
| DWS | 2（2026-09-20、2026-09-21） |
| ADS | 2 |

### 方式二：模拟数据（08）

`08_mock_data.sql` 是自包含脚本，内部含建表、造数、四层加工与校验，**一条命令跑完整条链路**：

```bash
mysql -u root -p --default-character-set=utf8mb4 < 08_mock_data.sql
```

或在 MySQL Workbench 中打开该文件，直接执行全部。

注意：该脚本会 `DROP TABLE` 重建四层表，执行后方式一的 12 行样本数据会被覆盖；重新执行 01 ~ 07 即可恢复。

## 数据集说明

本仓库**不含线上真实数据**。`08_mock_data.sql` 用 SQL 生成模拟埋点：

- 用递归 CTE 构造「2000 用户 × 30 天 × 3 次浏览机会」的笛卡尔积种子，共 18 万行
- 每行种子固化了两个随机数，按概率派生 `view` / `cart` / `purchase` 三类事件
- 因此**每条支付记录之前，必定存在同用户同商品的加购与浏览**，保证漏斗链路自洽

## 运行结果

实测（MySQL 8.0，方式二）：

| 层 | 行数 |
| --- | --- |
| ODS | 193,087 |
| DWD | 193,087 |
| DWS | 30 |
| ADS | 30 |

事件分布：

| event_type | 事件数 | 去重用户数 |
| --- | --- | --- |
| view | 129,781 | 2,000 |
| cart | 44,992 | 2,000 |
| purchase | 18,314 | 2,000 |

日粒度购买转化率 30 天稳定在 **27% ~ 31%**，与造数时设定的加购 / 支付概率处于同一量级。

数据质量校验：`NOT EXISTS` 反查「有支付但无加购」的异常记录，结果为 **0 条**。

## 踩坑记录

**1. 汇总表重跑触发主键冲突（1062）**

`dws_user_behavior_daily` 和 `ads_user_behavior_daily` 以 `event_date` 为主键，含义是「一天只有一行」。第一次执行正常，第二次执行 `INSERT` 会尝试重复写入同一天，报 `Duplicate entry`。

原因是两类表的语义不同：明细表（ODS / DWD）是**追加**语义，用自增主键；汇总表（DWS / ADS）是**覆盖**语义，重跑应当替换而非追加。

解决方式：建表前加 `DROP TABLE IF EXISTS`，实现全量覆盖。改造后连续执行两轮，各层行数完全一致。生产环境更规范的做法是按日期分区 `INSERT OVERWRITE`，只覆盖当天分区。

**2. 建库与建表语句不可重复执行**

`CREATE DATABASE` 未加 `IF NOT EXISTS` 时，第二次执行会报错。需要区分两件事：

- `CREATE TABLE IF NOT EXISTS` 只跳过建表，**不会清空数据，也不会更新表结构**
- 想清空数据要 `TRUNCATE`，想重建结构要 `DROP` + `CREATE`

**3. 脚本未声明 `USE` 导致建表到错误的库**

这些脚本是逐个文件执行的，`01` 里的 `USE` 只在当前会话生效。重连后执行 `02`，表会建到默认库。因此在每个脚本开头都补了 `USE ecommerce_dw;`。
