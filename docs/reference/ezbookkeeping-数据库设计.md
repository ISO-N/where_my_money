# ezBookkeeping 数据库设计分析

> 分析对象：`reference/ezbookkeeping`（版本 2.3.0，见 `reference/ezbookkeeping/package.json:3`）
> 分析范围：仅数据库设计（表结构、索引、金额建模、多库兼容、演进方式），不涉及功能矩阵。
> 分析方式：只读通读 `pkg/models/*.go`（24 个非测试文件）、`pkg/datastore/*.go`、`pkg/services/*.go`、`cmd/*.go`、`pkg/settings/setting.go`、`conf/ezbookkeeping.ini`。

**证据与标注约定**

1. 所有事实性结论后附 `文件:行号`，路径相对于本项目根目录，例如 `reference/ezbookkeeping/pkg/models/account.go:77`。
2. 本项目**没有任何 `.sql` 迁移文件**（全仓 `**/*.sql` 检索结果为空），表结构完全由 Go struct 的 xorm tag 经 `Sync2` 生成。
3. 列类型标注两种来源，全文严格区分：
   - **〔tag〕**：struct tag 中**明示**的列类型/约束（如 `xorm:"VARCHAR(64) NOT NULL"`）；
   - **〔推〕**：struct tag **未**写类型，由 xorm 依据 Go 类型做方言映射**推导**，即「（xorm 类型映射推导）」。推导出的 DDL 文本随 SQLite / MySQL / PostgreSQL 方言不同，本文给出的是逻辑类型等价物。
4. 无法从代码确证的内容标注「待确认」，不做推测性断言。

---

## 1. 项目与数据库概览

| 维度 | 结论 | 证据 |
|---|---|---|
| 项目定位 | 开源、自托管的个人记账服务端 + Web 前端（PWA），面向 NAS / 树莓派等低资源设备 | `reference/ezbookkeeping/README.md:14` |
| 后端语言/版本 | Go 1.27.4（`go 1.27.4`） | `reference/ezbookkeeping/go.mod:3` |
| Web 框架 | gin v1.12.0（另有 urfave/cli v3 提供 `server run` / `database update` / `cron run` 子命令） | `reference/ezbookkeeping/go.mod:19`、`reference/ezbookkeeping/cmd/database.go:13` |
| 前端 | Vue 3.5.44 + TypeScript 6.0.3 + Vite 8.3.5 + Pinia 4.1.0 | `reference/ezbookkeeping/package.json:46`、`reference/ezbookkeeping/package.json:72` |
| ORM | xorm v1.4.1（`xorm.io/xorm`），配 `xorm.io/builder` 0.3.13 构造子查询 | `reference/ezbookkeeping/go.mod:39`、`reference/ezbookkeeping/go.mod:38` |
| 数据库引擎 | SQLite3 / MySQL / PostgreSQL 三选一，驱动分别为 `mattn/go-sqlite3`、`go-sql-driver/mysql`、`lib/pq` | `reference/ezbookkeeping/pkg/settings/setting.go:60`、`reference/ezbookkeeping/pkg/datastore/datastore_container.go:11` |
| schema 定义方式 | Go struct 字段 + xorm tag；启动或 `database update` 时调用 `SyncStructs` → `engineGroup.Sync2(beans...)` | `reference/ezbookkeeping/pkg/datastore/database.go:91`、`reference/ezbookkeeping/cmd/database.go:45` |
| 版本化迁移 | **不存在**。无 `.sql`、无 migration 目录、无版本号表；只有结构同步（只能加列/加索引） | `reference/ezbookkeeping/pkg/datastore/database.go:92` |
| 表数量 | **18 张**（`SyncStructs` 调用 18 次，且 18 个 struct 带 `xorm:"PK"`） | `reference/ezbookkeeping/cmd/database.go:48`–`184` |
| 字段总数 | **211 列**（解析 18 个表 struct 的字段行统计；`TokenRecord` 内嵌接口字段不计列） | `reference/ezbookkeeping/pkg/models/token_record.go:10` |
| 二级索引数 | **27 个**（22 个命名普通索引 + 3 个命名唯一索引 + 2 个列级 `UNIQUE`） | 见 §7.4 汇总表 |
| 主键 | 18 个：14 个单列 PK，4 个复合 PK（`token_record` 3 列、`user_custom_exchange_rate` 3 列、`two_factor_recovery_code` 2 列、`user_external_auth` 2 列） | `reference/ezbookkeeping/pkg/models/token_record.go:11`–`17`、`reference/ezbookkeeping/pkg/models/exchange_rate.go:13`–`15` |
| 外键约束 | **零**。全部为应用层「逻辑外键」（`account_id`、`category_id`、`uid` 等），DDL 中无 `FOREIGN KEY` | `reference/ezbookkeeping/pkg/models/transaction.go:132`–`139`（仅列定义，无 FK tag） |
| ID 生成 | 应用侧 63-bit 雪花式 ID（32b 秒级时间戳 + 4b 类型 + 8b serverId + 19b 序列），**非数据库自增** | `reference/ezbookkeeping/pkg/uuid/internal_generator.go:12`–`25`、`reference/ezbookkeeping/pkg/uuid/internal_generator.go:132`–`139` |
| 代码量 | Go 非测试 64,327 行；Go 测试 36,801 行；`pkg/models` 合计 5,724 行；前端 Vue/TS 133,366 行 | 本次 `wc -l` 统计（`pkg/`、`cmd/`、`src/`） |
| 三库兼容取舍 | 连接串按方言拼接；Postgres 额外 `ssl_mode` 与显式 savepoint；SQLite 用 `file:...?cache=shared&mode=rwc` | `reference/ezbookkeeping/pkg/datastore/datastore_container.go:126`、`reference/ezbookkeeping/pkg/datastore/datastore_container.go:147`、`reference/ezbookkeeping/pkg/datastore/database.go:73` |

一句话概括：**这是一个「结构即代码」的单库、多租户（`uid` 列隔离）、无外键、无迁移文件的记账系统**；表数量少（18 张）、单表宽（`transaction_template` 26 列、`transaction` 21 列），靠复合索引 + 应用层事务保证一致性。

---

## 2. 数据库架构与访问链路

链路自上而下：HTTP → API 层 → Service 层 → `DataStore`（分片容器 / 会话 / 事务）→ `XOrmDatabase`（xorm EngineGroup）→ 具体驱动。

```mermaid
flowchart TD
    HTTP["HTTP 请求 (gin 路由 / router)"] --> API["API 层 pkg/api/*.go<br/>参数绑定 + 鉴权"]
    API --> SVC["Service 层 pkg/services/*.go<br/>业务规则 + 事务编排"]
    SVC --> BASE["ServiceUsingDB pkg/services/base.go<br/>UserDB() / TokenDB(uid) / UserDataDB(uid)"]
    BASE --> DS["DataStore pkg/datastore/datastore.go<br/>Choose(key) 当前恒返回第 0 个库"]
    DS --> US["UserStore<br/>user / two_factor / two_factor_recovery_code"]
    DS --> TS["TokenStore<br/>token_record"]
    DS --> UDS["UserDataStore<br/>其余 14 张业务表"]
    US --> XDB["XOrmDatabase（三个 store 共享同一个实例）<br/>xorm.EngineGroup RoundRobin"]
    TS --> XDB
    UDS --> XDB
    XDB --> TX["DoTransaction / SetSavePoint<br/>Postgres 才真正下发 SAVEPOINT"]
    TX --> DRV["驱动层<br/>go-sqlite3 / go-sql-driver-mysql / lib-pq"]
    DRV --> SQ[("SQLite3<br/>data/ezbookkeeping.db")]
    DRV --> MY[("MySQL")]
    DRV --> PG[("PostgreSQL")]
```

关键事实：

- **三个 store 不是三个数据库**。`InitializeDataStore` 只创建**一个** `*XOrmDatabase`，然后用它分别 `NewDataStore(database)` 三次，得到 `UserStore` / `TokenStore` / `UserDataStore`（`reference/ezbookkeeping/pkg/datastore/datastore_container.go:33`–`61`）。因此「分库」目前是**逻辑划分**，物理上仍是一个库、一个连接池。
- **分片能力已预留但未启用**。`DataStore` 内部是 `databases []Database` 切片，`Choose(key int64)` 的注释是「by sharding key」，实现却直接 `return s.databases[0]`（`reference/ezbookkeeping/pkg/datastore/datastore.go:23`–`26`）。`InitializeDataStore` 传入的连接串切片只有 1 个元素（`reference/ezbookkeeping/pkg/datastore/datastore_container.go:93`–`96`），所以 `Count()` 恒为 1。
- **跨 shard 的遍历代码已经写好**：定时任务遍历 `UserDataDBCount()` 后按索引取库（`reference/ezbookkeeping/pkg/services/transactions.go:782`–`784`），token 清理同样遍历（`reference/ezbookkeeping/pkg/services/tokens.go:373`–`374`）。这说明「未来按 uid 分库」是明确的设计意图，只是当前未开启。
- **会话即 xorm Session 的包装**：`XOrmSession` 内嵌 `*xorm.Session`，对外暴露 `Table/Where/ID/Cols/In/NotIn/Limit/SetExpr/Exec` 等最小 API 面（`reference/ezbookkeeping/pkg/datastore/database_session.go:75`–`196`）。业务层从不直接 import xorm。
- **事务统一入口**：`DoTransaction(c, fn)` 负责 `Begin`/`Rollback`/`Commit`（`reference/ezbookkeeping/pkg/datastore/database.go:42`–`69`）。业务代码中 `DoTransaction` 共出现 86 次，account / transaction / tag / category / template / explorer / import preset / token 都有使用。
- **日志**：`log_query = true` 时把 xorm logger 换成适配器并 `ShowSQL(true)`（`reference/ezbookkeeping/pkg/datastore/datastore_container.go:112`–`117`），日志中带 `requestId`（`reference/ezbookkeeping/pkg/datastore/query_context.go:34`–`40`），便于把慢 SQL 关联到 HTTP 请求。

---

## 3. 表清单总览

按业务域分 8 组，共 18 张表。`所属 store` 依据 `cmd/database.go` 中每个 `SyncStructs` 挂在哪个 store 上确定（`reference/ezbookkeeping/cmd/database.go:45`–`192`）。

| 序号 | 表名 | 中文用途 | 主键 | 所属 store | 关键索引 |
|---|---|---|---|---|---|
| 1 | `user` | 用户账号与全部界面偏好 | `uid` | UserStore | `UNIQUE(username)`、`UNIQUE(email)` |
| 2 | `two_factor` | 用户的 TOTP 2FA 密钥 | `uid` | UserStore | 无（PK 即查询键） |
| 3 | `two_factor_recovery_code` | 2FA 恢复码（一码一行，含已用标记） | `(uid, recovery_code)` | UserStore | 无 |
| 4 | `user_external_auth` | 第三方 OAuth2 账号绑定 | `(uid, external_auth_type)` | UserDataStore | `UNIQUE(external_auth_type, external_username)`、`UNIQUE(external_auth_type, external_email)` |
| 5 | `account` | 资金账户（含父子账户、信用卡扩展信息） | `account_id` | UserDataStore | `IDX_account_uid_deleted_parent_account_id_order` |
| 6 | `transaction` | 交易流水（转账拆成出/入两行） | `transaction_id` | UserDataStore | 6 个复合普通索引 + `UNIQUE(uid, transaction_time)` |
| 7 | `transaction_picture_info` | 交易图片的元信息（文件本体在对象存储） | `picture_id` | UserDataStore | `IDX_transaction_picture_uid_deleted_transaction_id_picture_id`、`IDX_transaction_picture_uid_deleted_picture_id` |
| 8 | `transaction_category` | 收支分类（两级树） | `category_id` | UserDataStore | `IDX_category_uid_deleted_type_parent_category_id_order` |
| 9 | `transaction_tag_group` | 标签分组 | `tag_group_id` | UserDataStore | `IDX_tag_group_uid_deleted_order` |
| 10 | `transaction_tag` | 标签 | `tag_id` | UserDataStore | `IDX_tag_uid_deleted_group_order` |
| 11 | `transaction_tag_index` | 交易↔标签 多对多关联表（冗余 `transaction_time`） | `tag_index_id` | UserDataStore | 3 个复合索引（按标签、按时间、按交易） |
| 12 | `transaction_template` | 交易模板 + 定时记账计划 | `template_id` | UserDataStore | `IDX_transaction_template_uid_deleted_template_type_order`、`IDX_transaction_template_deleted_type_freqtype_scheduled_time` |
| 13 | `user_custom_exchange_rate` | 用户自定义汇率（含历史版本） | `(uid, deleted_unix_time, currency)` | UserDataStore | 无（PK 即查询键） |
| 14 | `user_custom_icon` | 用户上传图标元信息（文件在对象存储） | `icon_id` | UserDataStore | `IDX_user_custom_icon_uid_deleted_order` |
| 15 | `import_preset` | 账单导入配置预设（JSON 存 MEDIUMBLOB） | `preset_id` | UserDataStore | `IDX_import_preset_uid_deleted_order` |
| 16 | `insights_explorer` | 数据透视（自定义图表）配置收藏 | `explorer_id` | UserDataStore | `IDX_insights_explorer_uid_deleted_order` |
| 17 | `token_record` | 登录 / API / MCP / OAuth2 令牌（可多点登录） | `(uid, user_token_id, created_unix_time)` | TokenStore | `IDX_token_record_uid_type_expired_time`、`IDX_token_record_expired_time` |
| 18 | `user_application_cloud_setting` | 前端偏好设置的云端同步副本（整块 JSON） | `uid` | UserDataStore | 无 |

补充说明：

- 表名由 xorm 默认 **SnakeMapper** 从 struct 名推导，项目内**没有任何 `TableName()` 覆写**（全仓 `func (...) TableName()` 检索为空）。旁证：业务代码里直接出现 `From("transaction_tag_index")`、`From("transaction_picture_info")`（`reference/ezbookkeeping/pkg/services/transactions.go:3158`、`reference/ezbookkeeping/pkg/services/transactions.go:3201`）。
- `user_external_auth` 虽然是认证语义，却被划进 `UserDataStore`（`reference/ezbookkeeping/cmd/database.go:176`），与 `user`/`two_factor` 所在的 `UserStore` 不一致——这是一处可讨论的归类瑕疵（详见 §9.2）。
- `imported_transaction.go`、`data_management.go`、`oauth2.go`、`forget_password.go`、`auth_response.go`、`large_language_model.go` 这几个 model 文件**不含 xorm tag**，是纯请求/响应 DTO，不产生表（`reference/ezbookkeeping/pkg/models/imported_transaction.go:6`–`15`）。

---

## 4. 数据模型详述

本节逐表列出**全部字段**。列类型列中：**〔tag〕** 表示 struct tag 明示；**〔推〕** 表示该列未在 tag 中写类型，列类型为（xorm 类型映射推导），**不是** struct tag 明示。三层公共约定：

- 所有 `UnixTime` 字段均为 `int64` 秒级时间戳〔推〕，**不用数据库 `DATETIME`**，好处是跨库行为一致、时区无关（时区信息放在交易的 `timezone_utc_offset` 里）。
- 所有 `bool` 字段在 MySQL 落为 `TINYINT(1)`、PostgreSQL 落为 `BOOLEAN`、SQLite 落为整数 0/1〔推〕；`NOT NULL` 与否由 tag 决定。
- 所有主键 `int64` 均为**应用侧生成**的 63-bit ID，不是 `AUTO_INCREMENT`/`SERIAL`（`reference/ezbookkeeping/pkg/uuid/internal_generator.go:64`）。

### 4.1 用户与认证域

#### 表 `user`

- **用途**：一行一个账号，同时承载登录凭据与全部界面偏好（语言、日期格式、货币显示、金额颜色等），是典型「配置上移到用户表」的宽表。
- **字段**（37 列，`reference/ezbookkeeping/pkg/models/user.go:90`–`128`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK | 用户 ID，由 `UUID_TYPE_USER` 生成（`reference/ezbookkeeping/pkg/services/users.go:209`） |
| `username` | `string` | `VARCHAR(32)`〔tag〕 | UNIQUE, NOT NULL | 登录名，`binding` 限制 32 字符（`user.go:170`） |
| `email` | `string` | `VARCHAR(100)`〔tag〕 | UNIQUE, NOT NULL | 邮箱，兼作登录名 |
| `nickname` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 昵称 |
| `password` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 加盐哈希；`noPassword` 模式存空串（`users.go:215`–`219`） |
| `salt` | `string` | `VARCHAR(10)`〔tag〕 | NOT NULL | 10 位随机盐（`users.go:205`） |
| `custom_avatar_type` | `string` | `VARCHAR(10)`〔tag〕 | 可空 | 头像来源类型；空串表示未设置 |
| `default_account_id` | `int64` | `BIGINT`〔推〕 | — | 默认账户，逻辑外键 → `account.account_id`，无 FK 约束 |
| `use_last_reconciled_time` | `bool` | `BOOLEAN`/`TINYINT(1)`〔推〕 | — | 对账模式开关，配合 `TRANSACTION_EDIT_SCOPE_LAST_RECONCILED_TIME_OR_LATER` |
| `transaction_edit_scope` | `TransactionEditScope`(`byte`) | `TINYINT`〔tag〕 | NOT NULL | 允许编辑交易的时间范围枚举 0–7（`user.go:15`–`25`） |
| `language` | `string` | `VARCHAR(10)`〔tag〕 | 可空 | 界面语言 |
| `default_currency` | `string` | `VARCHAR(3)`〔tag〕 | NOT NULL | 默认货币（ISO 4217 三位码） |
| `first_day_of_week` | `core.WeekDay`(`byte`) | `TINYINT`〔tag〕 | NOT NULL | 周起始日 0–6 |
| `fiscal_year_start` | `core.FiscalYearStart`(`uint16`) | `SMALLINT`〔tag〕 | 可空 | 财年起始月；越界时回落默认值（`user.go:291`–`295`） |
| `calendar_display_type` | `core.CalendarDisplayType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 日历展示类型 0–4 |
| `date_display_type` | `core.DateDisplayType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 日期展示类型 |
| `long_date_format` | `core.LongDateFormat`(`byte`) | `TINYINT`〔tag〕 | 可空 | 长日期格式 |
| `short_date_format` | `core.ShortDateFormat`(`byte`) | `TINYINT`〔tag〕 | 可空 | 短日期格式 |
| `long_time_format` | `core.LongTimeFormat`(`byte`) | `TINYINT`〔tag〕 | 可空 | 长时间格式 |
| `short_time_format` | `core.ShortTimeFormat`(`byte`) | `TINYINT`〔tag〕 | 可空 | 短时间格式 |
| `fiscal_year_format` | `core.FiscalYearFormat`(`uint8`) | `TINYINT`〔tag〕 | 可空 | 财年展示格式 0–5 |
| `currency_display_type` | `core.CurrencyDisplayType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 货币符号展示方式 0–11 |
| `numeral_system` | `core.NumeralSystem`(`byte`) | `TINYINT`〔tag〕 | 可空 | 数字系统（阿拉伯/中文数字等） |
| `decimal_separator` | `core.DecimalSeparator`(`byte`) | `TINYINT`〔tag〕 | 可空 | 小数点符号 |
| `digit_grouping_symbol` | `core.DigitGroupingSymbol`(`byte`) | `TINYINT`〔tag〕 | 可空 | 千分位符号 |
| `digit_grouping` | `core.DigitGroupingType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 分组方式 |
| `coordinate_display_type` | `core.CoordinateDisplayType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 经纬度展示格式 |
| `expense_amount_color` | `AmountColorType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 支出金额颜色 0–5（`user.go:58`–`64`） |
| `income_amount_color` | `AmountColorType`(`byte`) | `TINYINT`〔tag〕 | 可空 | 收入金额颜色 |
| `feature_restriction` | `core.UserFeatureRestrictions`(`uint64`) | `BIGINT UNSIGNED`〔推〕 | — | 功能限制位掩码，用 SQL 位运算原地更新：`feature_restriction\|(N)`（`reference/ezbookkeeping/pkg/services/users.go:569`） |
| `disabled` | `bool` | `BOOLEAN`〔推〕 | — | 账号禁用标记 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | **软删除标记**（非 NULL 方案） |
| `email_verified` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 邮箱已验证 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间（秒） |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间（秒） |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间；0 表示未删除 |
| `last_login_unix_time` | `int64` | `BIGINT`〔推〕 | — | 最近登录时间 |

- **索引**：
  - 列级唯一约束 `UNIQUE(username)`、`UNIQUE(email)`（`reference/ezbookkeeping/pkg/models/user.go:92`、`user.go:93`）。tag 未给索引名，xorm 会按自身规则生成唯一索引名（形如 `UQE_user_username`，**具体名字待确认**）。
  - 无其他索引；用户名/邮箱查询走唯一索引（`users.go:676`–`698`）。
- **关联**：`uid` 被其余 17 张表引用（除 `token_record` 外均无 FK 约束）；`default_account_id` 反向指向 `account`。软删除后用户名/邮箱**仍占用唯一索引**，见 §7.2。

#### 表 `two_factor`

- **用途**：一行一个用户，保存 TOTP 共享密钥；**只有「有无 2FA」这一种状态**，没有 2FA 类型列。
- **字段**（3 列，`reference/ezbookkeeping/pkg/models/two_factor.go:4`–`8`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK | 用户 ID，同时作为每用户唯一性保证 |
| `secret` | `string` | `VARCHAR(80)`〔tag〕 | NOT NULL | TOTP 密钥（base32，`pquerna/otp` 生成） |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 启用时间，前端展示为 `createdAt`（`two_factor.go:47`） |

- **索引**：无。`uid` 即 PK，查询恒为点查。
- **关联**：逻辑 1:1 于 `user`。删除 2FA 时直接删行（无软删除标记）。

#### 表 `two_factor_recovery_code`

- **用途**：2FA 恢复码清单，一码一行；用「行是否存在 + `used` 标记」实现一次性消费。
- **字段**（5 列，`reference/ezbookkeeping/pkg/models/two_factor_recovery_code.go:4`–`10`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK | 用户 ID（复合 PK 第 1 列） |
| `recovery_code` | `string` | `VARCHAR(64)`〔tag〕 | PK, NOT NULL | 恢复码（PK 第 2 列）；长度字段 64，业务侧校验 11 字符（`two_factor_recovery_code.go:14`） |
| `used` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否已使用 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 生成时间 |
| `used_unix_time` | `int64` | `BIGINT`〔推〕 | — | 使用时间；0 表示未用 |

- **索引**：无额外索引；`(uid, recovery_code)` 复合 PK 同时充当查询索引。
- **关联**：多行属于一个 `user`。用 `used` 而非删除行，保留审计痕迹。

#### 表 `user_external_auth`

- **用途**：第三方 OAuth2 身份绑定（OIDC / Nextcloud / Gitea / GitHub），支持同一用户绑定多个 provider。
- **字段**（5 列，`reference/ezbookkeeping/pkg/models/user_external_auth.go:6`–`12`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK | 本地用户 ID（复合 PK 第 1 列） |
| `external_auth_type` | `core.UserExternalAuthType`(`string`) | `VARCHAR(32)`〔tag〕 | PK, UNIQUE 组成员 | provider 标识：`oidc`/`nextcloud`/`gitea`/`github`（`reference/ezbookkeeping/pkg/core/user_external_auth_type.go:9`–`14`） |
| `external_username` | `string` | `VARCHAR(32)`〔tag〕 | UNIQUE(组 1), NOT NULL | 第三方用户名 |
| `external_email` | `string` | `VARCHAR(100)`〔tag〕 | UNIQUE(组 2), NOT NULL | 第三方邮箱 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 绑定时间 |

- **索引**：
  - `UQE uqe_userexternalauth_authtype_username`：(external_auth_type, external_username)（`user_external_auth.go:8`、`:9`）
  - `UQE uqe_userexternalauth_authtype_email`：(external_auth_type, external_email)（`user_external_auth.go:8`、`:10`）
  - 两个唯一键都以 **provider + 外部身份** 为维度，**不含 `uid`**，因此是「全局唯一」：同一个 GitHub 账号不能被两个本地用户绑定。这是本设计里少见的真正业务唯一约束。
- **关联**：多行属于一个 `user`（`(uid, external_auth_type)` 复合 PK 保证一个 provider 只绑一次）。解绑是**物理删除**（`reference/ezbookkeeping/pkg/services/user_external_auths.go:113`），因此不会与唯一索引冲突。

### 4.2 账户域

#### 表 `account`

- **用途**：资金账户；支持「单账户」与「主账户 + 子账户」两种形态，用 `parent_account_id` 表达两层树；余额是**物化冗余列**，随交易增量更新。
- **字段**（19 列，`reference/ezbookkeeping/pkg/models/account.go:76`–`96`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `account_id` | `int64` | `BIGINT`〔推〕 | PK | 账户 ID（`UUID_TYPE_ACCOUNT`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL, 索引成员 | 所属用户（多租户隔离键） |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL, 索引成员 | 软删除标记 |
| `category` | `AccountCategory`(`byte`) | `TINYINT`〔tag〕 | NOT NULL | 账户类别 1–9（现金/储蓄卡/信用卡/虚拟/债务/应收/投资/储蓄/存单） |
| `type` | `AccountType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL | 1=单一账户，2=多子账户 |
| `parent_account_id` | `int64` | `BIGINT`〔推〕 | NOT NULL, 索引成员 | 父账户；一级账户为 0（`account.go:11`） |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 账户名 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL, 索引成员 | 排序号（同层内） |
| `icon` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 图标 ID；系统图标为内置编号，自定义图标指向 `user_custom_icon.icon_id` |
| `icon_type` | `core.IconType`(`byte`) | `TINYINT`〔推〕 | 可空 | 0=系统图标，1=用户自定义（`reference/ezbookkeeping/pkg/core/icon.go:11`–`12`） |
| `color` | `string` | `VARCHAR(6)`〔tag〕 | NOT NULL | 6 位十六进制 RGB（无 `#`） |
| `currency` | `string` | `VARCHAR(3)`〔tag〕 | NOT NULL | 账户货币 |
| `balance` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 当前余额，单位=货币最小单位×100（见 §7.1） |
| `comment` | `string` | `VARCHAR(255)`〔tag〕 | NOT NULL | 备注 |
| `extend` | `*AccountExtend` | `BLOB`〔tag〕 | 可空 | JSON 扩展（对账时间、信用卡账单日/额度），见 §7.5 |
| `hidden` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否在列表隐藏 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_account_uid_deleted_parent_account_id_order` = (`uid`, `deleted`, `parent_account_id`, `display_order`)（`account.go:78`、`:79`、`:82`、`:84`）。
  列顺序完全对齐主查询 `WHERE uid=? AND deleted=? ORDER BY parent_account_id asc, display_order asc`（`reference/ezbookkeeping/pkg/services/accounts.go:53`），可整段走索引、无 filesort。
- **关联**：
  - `parent_account_id` 自关联（一级为 0），业务上限制两层：`GetMaxSubAccountDisplayOrder` 只按 `parent_account_id` 取子账户（`accounts.go:196`–`206`）。
  - 被 `transaction.account_id` / `transaction.related_account_id` / `transaction_template.account_id` 逻辑引用。
  - 删除账户前会检查引用：有非「余额调整」交易则拒绝（`accounts.go:708`–`729`），且有未结束的定时模板也拒绝（`accounts.go:731`–`754`）。
  - 删除时把 `balance` 一并置 0（`accounts.go:680`–`684`）——余额历史因此丢失（见 §9.2）。

### 4.3 交易域

#### 表 `transaction`

- **用途**：核心流水表。**一笔转账存两行**（`TRANSFER_OUT` + `TRANSFER_IN`），用 `related_id` 互指；金额同时存源账户与目标账户两侧。`transaction_time` 既是业务时间又是**每用户秒内序号**，承担游标分页与唯一性双重职责。
- **字段**（21 列，`reference/ezbookkeeping/pkg/models/transaction.go:127`–`149`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `transaction_id` | `int64` | `BIGINT`〔推〕 | PK | 交易 ID（`UUID_TYPE_TRANSACTION`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，7 个索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，6 个索引成员 | 软删除标记 |
| `type` | `TransactionDbType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL，索引成员 | 1=余额调整 2=收入 3=支出 4=转出 5=转入（`transaction.go:59`–`63`） |
| `category_id` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 分类；转账/余额调整时为 0 |
| `account_id` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 源账户 |
| `transaction_time` | `int64` | `BIGINT`〔推〕 | NOT NULL，UNIQUE 成员 + 5 个索引成员 | 交易时间 = `unix秒*1000 + 秒内序号(0..999)`，见 §7.1 |
| `timezone_utc_offset` | `int16` | `SMALLINT`〔tag 只写 NOT NULL〕 | NOT NULL | 交易发生时区偏移（分钟），范围 -720..840（`transaction.go:169`） |
| `amount` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 源账户侧金额（最小单位×100） |
| `related_id` | `int64` | `BIGINT`〔推〕 | NOT NULL | 转账对手行 ID；非转账为 0 |
| `related_account_id` | `int64` | `BIGINT`〔推〕 | NOT NULL | 目标账户；非转账为 0 |
| `related_account_amount` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 目标账户侧金额（支持异币种转账两侧金额不同） |
| `hide_amount` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 隐藏金额（隐私模式） |
| `comment` | `string` | `VARCHAR(255)`〔tag〕 | NOT NULL | 备注，支持 `LIKE` 搜索（`transactions.go:3134`–`3141`） |
| `geo_longitude` | `float64` | `DOUBLE`〔推〕 | 可空，索引成员 | 经度 |
| `geo_latitude` | `float64` | `DOUBLE`〔推〕 | 可空，索引成员 | 纬度 |
| `created_ip` | `string` | `VARCHAR(39)`〔tag〕 | 可空 | 创建 IP（39 = IPv6 最长文本长度） |
| `scheduled_created` | `bool` | `BOOLEAN`〔推〕 | — | 是否由定时模板自动生成 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**（`transaction.go:129`–`143`）：
  - `UNIQUE UQE_transaction_uid_time`：(uid, transaction_time) —— 兼作「每用户同秒最多 1000 笔」的硬约束与游标分页键。
  - `IDX_transaction_uid_deleted_time`：(uid, deleted, transaction_time) —— 列表主查询。
  - `IDX_transaction_uid_deleted_type_time`：(uid, deleted, type, transaction_time) —— 按类型筛选。
  - `IDX_transaction_uid_deleted_type_account_id_time`：(uid, deleted, type, account_id, transaction_time) —— 账户+类型。
  - `IDX_transaction_uid_deleted_category_id_time`：(uid, deleted, category_id, transaction_time) —— 按分类统计。
  - `IDX_transaction_uid_deleted_account_id_time`：(uid, deleted, account_id, transaction_time) —— 单账户流水。
  - `IDX_transaction_uid_deleted_time_longitude_latitude`：(uid, deleted, geo_longitude, geo_latitude) —— 地理维度；**注意没有 `transaction_time`**，尽管索引名里带 `time`。
- **关联**：
  - `related_id` 自关联转账对手行；插入对手行时时间固定为 `+1`（`transactions.go:2761`–`2765`），保证同一秒内成对。
  - `category_id` → `transaction_category`；`account_id`/`related_account_id` → `account`；`transaction_id` 被 `transaction_tag_index` 与 `transaction_picture_info` 引用。
  - 删除转账时两行一起软删（`transactions.go:1955`–`1963`）。

#### 表 `transaction_picture_info`

- **用途**：交易图片的**元数据**表；图片二进制存对象存储/S3，库里只留 ID 与扩展名（`reference/ezbookkeeping/pkg/services/base.go:175`–`177` 拼路径 `uid/pictureId.ext`）。
- **字段**（9 列，`reference/ezbookkeeping/pkg/models/transaction_picture_info.go:11`–`21`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `transaction_id` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 关联交易；**0 表示尚未挂到交易的「孤儿图」**（`transaction_picture_info.go:8`） |
| `picture_id` | `int64` | `BIGINT`〔推〕 | PK，索引成员 | 图片 ID（`UUID_TYPE_PICTURE`） |
| `picture_extension` | `string` | `VARCHAR(10)`〔tag〕 | NOT NULL | 扩展名，用于拼存储路径 |
| `created_ip` | `string` | `VARCHAR(39)`〔tag〕 | 可空 | 上传 IP |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 上传时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：
  - `IDX_transaction_picture_uid_deleted_transaction_id_picture_id`：(uid, deleted, transaction_id, picture_id)（`transaction_picture_info.go:12`–`15`）
  - `IDX_transaction_picture_uid_deleted_picture_id`：(uid, deleted, picture_id)（`transaction_picture_info.go:12`、`:13`、`:15`）
- **关联**：多行属于一笔交易。上传时先以 `transaction_id=0` 落库占位，提交时用 `UPDATE` 回填（`transactions.go:1236`），避免大文件上传与业务事务耦合。

### 4.4 分类与标签域

#### 表 `transaction_category`

- **用途**：收支分类树（两级），预置分类在注册时批量写入（`reference/ezbookkeeping/pkg/api/users.go:100`）。
- **字段**（15 列，`reference/ezbookkeeping/pkg/models/transaction_category.go:19`–`35`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `category_id` | `int64` | `BIGINT`〔推〕 | PK | 分类 ID（`UUID_TYPE_CATEGORY`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `type` | `TransactionCategoryType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL，索引成员 | 1=收入 2=支出 3=转账（`transaction_category.go:13`–`15`） |
| `parent_category_id` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 父分类；一级为 0（`transaction_category.go:6`） |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 分类名 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 同层排序号 |
| `icon` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 图标 ID |
| `icon_type` | `core.IconType`(`byte`) | `TINYINT`〔推〕 | 可空 | 0=系统 1=自定义 |
| `color` | `string` | `VARCHAR(6)`〔tag〕 | NOT NULL | 十六进制 RGB |
| `hidden` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否隐藏 |
| `comment` | `string` | `VARCHAR(255)`〔tag〕 | NOT NULL | 备注 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_category_uid_deleted_type_parent_category_id_order` = (uid, deleted, type, parent_category_id, display_order)（`transaction_category.go:21`–`26`）。对齐查询 `WHERE uid=? AND deleted=? [AND type=?] [AND parent_category_id=?] ORDER BY type, parent_category_id, display_order`（`reference/ezbookkeeping/pkg/services/transaction_categories.go:61`–`66`）。
- **关联**：`parent_category_id` 自关联；被 `transaction.category_id`、`transaction_template.category_id` 引用。层级只有两级，代码显式校验（`transaction_categories.go:597`–`602`）。

#### 表 `transaction_tag_group`

- **用途**：标签分组（类似文件夹），用来组织标签列表。**没有「分组类型」枚举**。
- **字段**（8 列，`reference/ezbookkeeping/pkg/models/transaction_tag_group.go:4`–`13`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `tag_group_id` | `int64` | `BIGINT`〔推〕 | PK | 分组 ID（`UUID_TYPE_TAG_GROUP`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 分组名 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_tag_group_uid_deleted_order` = (uid, deleted, display_order)（`transaction_tag_group.go:6`、`:7`、`:9`）。
- **关联**：一对多 `transaction_tag.tag_group_id`。

#### 表 `transaction_tag`

- **用途**：标签主表。标签名的唯一性**不靠数据库**，而是应用层「未删除且同名」检查。
- **字段**（10 列，`reference/ezbookkeeping/pkg/models/transaction_tag.go:4`–`15`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `tag_id` | `int64` | `BIGINT`〔推〕 | PK | 标签 ID（`UUID_TYPE_TAG`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `tag_group_id` | `int64` | `BIGINT`〔tag 里带 `DEFAULT 0`〕 | NOT NULL, DEFAULT 0, 索引成员 | 所属分组；0 表示未分组 |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 标签名 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `hidden` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否隐藏 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_tag_uid_deleted_group_order` = (uid, deleted, tag_group_id, display_order)（`transaction_tag.go:6`–`10`）。
- **关联**：多行属于一个 `tag_group`；被 `transaction_tag_index.tag_id` 引用。同名判定见 `reference/ezbookkeeping/pkg/services/transaction_tags.go:466`–`472`（`WHERE uid=? AND deleted=? AND name=?`）。

#### 表 `transaction_tag_index`

- **用途**：交易 ↔ 标签的多对多关联表。这是一张**为查询优化的冗余表**：除 `transaction_id`/`tag_id` 外还冗余了 `transaction_time`，让「按时间范围 + 标签筛选交易」无需回表 `transaction`。
- **字段**（9 列，`reference/ezbookkeeping/pkg/models/transaction_tag_index.go:4`–`13`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `tag_index_id` | `int64` | `BIGINT`〔推〕 | PK | 关联 ID（`UUID_TYPE_TAG_INDEX`） |
| `uid` | `int64` | `BIGINT`〔推〕 | 可空，3 个索引成员 | 所属用户（tag 未写 NOT NULL） |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，3 个索引成员 | 软删除标记（取消打标=软删） |
| `transaction_time` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL，索引成员 | **冗余**自 `transaction.transaction_time` |
| `tag_id` | `int64` | `BIGINT`〔推〕 | 可空，2 个索引成员 | 标签 ID |
| `transaction_id` | `int64` | `BIGINT`〔推〕 | 可空，2 个索引成员 | 交易 ID |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**（`transaction_tag_index.go:6`–`10`）：
  - `IDX_transaction_tag_index_uid_deleted_tag_id_transaction_id`：(uid, deleted, tag_id, transaction_id) —— 按标签查交易。
  - `IDX_transaction_tag_index_uid_deleted_transaction_time_tag_id`：(uid, deleted, transaction_time, tag_id) —— 按时间范围 + 标签查。
  - `IDX_transaction_tag_index_uid_deleted_transaction_id`：(uid, deleted, transaction_id) —— 按交易取全部标签。
- **关联**：`transaction_id` → `transaction`，`tag_id` → `transaction_tag`。**三处冗余一致性风险**：交易时间被修改后必须同步（`reference/ezbookkeeping/pkg/services/transaction_tags.go:475`–`492` 的 `ModifyTagIndexTransactionTime`），取消打标用 `UPDATE deleted=true`（`transactions.go:1605`–`1640`）。

### 4.5 模板与定时域

#### 表 `transaction_template`

- **用途**：一张表承载两种形态——普通模板（`template_type=1`）与定时记账计划（`template_type=2`），后者由 cron 每分钟扫描并自动生成交易。
- **字段**（26 列，`reference/ezbookkeeping/pkg/models/transaction_template.go:42`–`69`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `template_id` | `int64` | `BIGINT`〔推〕 | PK | 模板 ID（`UUID_TYPE_TEMPLATE`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，2 个索引成员 | 软删除标记 |
| `template_type` | `TransactionTemplateType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL，2 个索引成员 | 1=普通 2=定时（`transaction_template.go:15`–`16`） |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 模板名 |
| `type` | `TransactionType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL | 1=余额调整 2=收入 3=支出 4=转账（`transaction.go:24`–`27`），**注意用的是 `TransactionType` 而非 `TransactionDbType`** |
| `category_id` | `int64` | `BIGINT`〔推〕 | NOT NULL | 分类 |
| `account_id` | `int64` | `BIGINT`〔推〕 | NOT NULL | 源账户 |
| `scheduled_frequency_type` | `TransactionScheduleFrequencyType`(`byte`) | `TINYINT`〔推〕 | 可空，索引成员 | 0=禁用 1=周 2=月 3=日 4=年 5=每 N 天（`transaction_template.go:24`–`29`） |
| `scheduled_frequency` | `string` | `VARCHAR(100)`〔tag〕 | 可空 | **CSV 字符串**，如 `"1,15"`（每周一/每月 15 号），解析见 `transaction_template.go:181`–`192` |
| `scheduled_start_time` | `*int64` | `BIGINT`〔推〕 | 可空，索引成员 | 生效起始（unix 秒）；NULL=不限 |
| `scheduled_end_time` | `*int64` | `BIGINT`〔推〕 | 可空，索引成员 | 失效时间；NULL=不限 |
| `scheduled_at` | `int16` | `SMALLINT`〔推〕 | 可空，索引成员 | 当天触发分钟数（UTC 分钟，0–1439） |
| `scheduled_timezone_name` | `string` | `VARCHAR(100)`〔tag〕 | 可空 | IANA 时区名，优先于偏移使用（`transactions.go:3237`–`3245`） |
| `scheduled_timezone_utc_offset` | `int16` | `SMALLINT`〔推〕 | — | 时区偏移（分钟），时区名非法时回退 |
| `tag_ids` | `string` | `VARCHAR(255)`〔tag〕 | NOT NULL | **CSV 字符串**保存标签 ID 列表（无关联表），见 `transaction_template.go:181`–`192` |
| `amount` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 金额（最小单位×100） |
| `related_account_id` | `int64` | `BIGINT`〔推〕 | NOT NULL | 转账目标账户 |
| `related_account_amount` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 目标侧金额 |
| `hide_amount` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 隐藏金额 |
| `comment` | `string` | `VARCHAR(255)`〔tag〕 | NOT NULL | 备注（生成交易时带入） |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `hidden` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否隐藏 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间（也参与「每 N 天」的基准日计算，`transactions.go:3253`） |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**（`transaction_template.go:44`–`55`）：
  - `IDX_transaction_template_uid_deleted_template_type_order`：(uid, deleted, template_type, display_order) —— 用户侧列表。
  - `IDX_transaction_template_deleted_type_freqtype_scheduled_time`：(deleted, template_type, scheduled_frequency_type, scheduled_start_time, scheduled_end_time, scheduled_at) —— **不含 `uid` 的全局扫描索引**，专供 cron 跨用户找「此刻该跑」的模板（`reference/ezbookkeeping/pkg/services/transactions.go:784`–`797`）。
- **关联**：`account_id`/`related_account_id` → `account`，`category_id` → `transaction_category`；`tag_ids` 是**反范式的逗号串**，与 `transaction_tag` 无约束关系（标签被删后模板里会留悬空 ID，生成交易时按 ID 过滤，见 §9.2）。

### 4.6 汇率与图标域

#### 表 `user_custom_exchange_rate`

- **用途**：用户自定义汇率。**用「时间戳进主键」实现带历史版本的软删除**：一条汇率被「删除」是把 `deleted_unix_time` 从 0 改成当前时间，于是同一 `(uid, currency)` 可以重新插入一行 `deleted_unix_time=0` 的新汇率，历史行依然保留。
- **字段**（6 列，`reference/ezbookkeeping/pkg/models/exchange_rate.go:12`–`19`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK, NOT NULL | 用户 ID（PK 第 1 列） |
| `deleted_unix_time` | `int64` | `BIGINT`〔tag 只写 `PK NOT NULL`〕 | PK, NOT NULL | **PK 第 2 列**；0=当前生效，非 0=已被替换的历史版本 |
| `currency` | `string` | `VARCHAR(3)`〔tag〕 | PK, NOT NULL | 货币码（PK 第 3 列） |
| `rate` | `int64` | `BIGINT`〔tag 只写 NOT NULL〕 | NOT NULL | 定点整数汇率：基准货币自身固定为 `1e8`，其他货币为「用户填写汇率 × 基准货币 rate」（`exchange_rate.go:9`、`:76`–`97`） |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |

- **索引**：无额外索引，`(uid, deleted_unix_time, currency)` 复合 PK 即查询路径；「取当前生效汇率」= `WHERE uid=? AND deleted_unix_time=0`（`reference/ezbookkeeping/pkg/services/user_custom_exchange_rates.go:33`）。
- **关联**：多行属于一个 `user`；不直接关联 `transaction`——汇率只用于统计换算，交易表本身**不存汇率快照**（见 §7.1）。

#### 表 `user_custom_icon`

- **用途**：用户上传图标的**元数据**，二进制存对象存储（路径 `<uid>/<iconId>.png`，`reference/ezbookkeeping/pkg/services/base.go:179`–`181`）。
- **字段**（7 列，`reference/ezbookkeeping/pkg/models/user_custom_icon.go:11`–`19`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `icon_id` | `int64` | `BIGINT`〔推〕 | PK | 图标 ID（`UUID_TYPE_CUSTOM_ICON`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 上传时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_user_custom_icon_uid_deleted_order` = (uid, deleted, display_order)（`user_custom_icon.go:13`–`15`）。
- **关联**：被 `account.icon` / `transaction_category.icon` 在 `icon_type=1` 时逻辑引用（无 FK）。表里**没有 size/mime/hash 列**，元数据刻意最小化。

### 4.7 导入与 AI 域

#### 表 `import_preset`

- **用途**：保存一套「账单导入配置」（文件类型、列映射、替换规则、自定义脚本等），整体序列化为 JSON 存 `MEDIUMBLOB`。
- **字段**（9 列，`reference/ezbookkeeping/pkg/models/import_preset.go:8`–`18`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `preset_id` | `int64` | `BIGINT`〔推〕 | PK | 预设 ID（`UUID_TYPE_IMPORT_PRESET`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 预设名 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `data` | `string` | `MEDIUMBLOB`〔tag〕 | 可空 | JSON 载荷；上限 `1<<24-1` = 16MB-1（`import_preset.go:5`） |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_import_preset_uid_deleted_order` = (uid, deleted, display_order)（`import_preset.go:10`–`13`）。
- **关联**：多行属于一个 `user`；`data` 内容与 `ImportPresetData` 结构对应（`import_preset.go:21`–`32`），反序列化见 `import_preset.go:78`–`93`。

#### 表 `insights_explorer`

- **用途**：保存「数据透视/自定义图表」的配置（用户选好的维度、筛选、图表类型），同样是整块 JSON。
- **字段**（10 列，`reference/ezbookkeeping/pkg/models/explorer.go:6`–`17`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `explorer_id` | `int64` | `BIGINT`〔推〕 | PK | 透视配置 ID（`UUID_TYPE_EXPLORER`） |
| `uid` | `int64` | `BIGINT`〔推〕 | NOT NULL，索引成员 | 所属用户 |
| `deleted` | `bool` | `BOOLEAN`〔推〕 | NOT NULL，索引成员 | 软删除标记 |
| `name` | `string` | `VARCHAR(64)`〔tag〕 | NOT NULL | 名称 |
| `display_order` | `int32` | `INT`〔推〕 | NOT NULL，索引成员 | 排序号 |
| `data` | `string` | `MEDIUMBLOB`〔tag〕 | 可空 | JSON 载荷（任意 `map[string]any`，见 `explorer.go:22`） |
| `hidden` | `bool` | `BOOLEAN`〔推〕 | NOT NULL | 是否隐藏 |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | — | 创建时间 |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |
| `deleted_unix_time` | `int64` | `BIGINT`〔推〕 | — | 软删除时间 |

- **索引**：`IDX_insights_explorer_uid_deleted_order` = (uid, deleted, display_order)（`explorer.go:8`–`11`）。
- **关联**：多行属于一个 `user`。`data` 是**无 schema 的 JSON**，服务端不做字段级校验（`explorer.go:71`–`80` 仅整体 `Unmarshal`）。

### 4.8 系统与令牌域

#### 表 `token_record`

- **用途**：登录会话 / API Key / MCP Token / OAuth2 回调令牌的统一存储。**没有 `deleted` 列**，撤销即物理删除；过期靠 cron 清理。
- **字段**（9 列，`reference/ezbookkeeping/pkg/models/token_record.go:9`–`20`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK，2 个索引成员 | 用户 ID（PK 第 1 列） |
| `user_token_id` | `int64` | `BIGINT`〔推〕 | PK | 令牌 ID（PK 第 2 列），随用户名下发 |
| `token_type` | `core.TokenType`(`byte`) | `TINYINT`〔tag〕 | NOT NULL，索引成员 | 1=Normal 2=Require2FA 3=EmailVerify 4=PasswordReset 5=MCP 6=OAuth2CallbackRequireVerify 7=OAuth2Callback 8=API（`reference/ezbookkeeping/pkg/core/token_claims.go:28`–`36`） |
| `secret` | `string` | `VARCHAR(10)`〔tag〕 | NOT NULL | 令牌密钥片段（10 字符） |
| `user_agent` | `string` | `VARCHAR(255)`〔tag〕 | 可空 | 客户端 UA，用于「登录设备列表」展示 |
| `context` | `string` | `BLOB`〔tag〕 | 可空 | 令牌上下文 JSON：MCP 的 `enabledTools` 位掩码（`token_record.go:23`–`25`）、OAuth2 回调身份（`token_record.go:28`–`32`） |
| `created_unix_time` | `int64` | `BIGINT`〔推〕 | PK | 创建时间（**PK 第 3 列**，用于「同一用户可并存多次登录」） |
| `expired_unix_time` | `int64` | `BIGINT`〔推〕 | 2 个索引成员 | 过期时间，cron 按此清理（`reference/ezbookkeeping/pkg/services/tokens.go:375`） |
| `last_seen_unix_time` | `int64` | `BIGINT`〔推〕 | — | 最近活跃时间 |

- **索引**（`token_record.go:11`–`18`）：
  - `IDX_token_record_uid_type_expired_time`：(uid, token_type, expired_unix_time)。
  - `IDX_token_record_expired_time`：(uid, expired_unix_time) —— **名不副实**：名字像「只按过期时间」，实际带 `uid` 前导列，无法用于跨用户的全局过期扫描（cron 只能遍历 shard 后全表 `WHERE expired_unix_time<=?`，见 §7.4）。
- **关联**：多行属于一个 `user`；`(uid, user_token_id, created_unix_time)` 复合 PK 保证令牌不重复，撤销时按这三列精确定位（`tokens.go:283`）。
- **注**：`TokenRecord` 内嵌了 `core.TokenRecord` **接口**字段（`token_record.go:10`），它不是列，也不会被 `Sync2` 建列；接口方法由 `GetUid()` 等手写方法实现（`token_record.go:84`–`116`）。xorm 对接口字段的忽略行为属于映射实现细节，**未实机验证（待确认）**，但从「表只有 9 列」与代码可正常运行推断如此。

#### 表 `user_application_cloud_setting`

- **用途**：把前端「应用程序设置」（约 45 个键，见 `reference/ezbookkeeping/pkg/models/user_app_cloud_setting.go:16`–`82`）整体作为一块 JSON 存库，实现跨设备同步。
- **字段**（3 列，`reference/ezbookkeeping/pkg/models/user_app_cloud_setting.go:84`–`89`）：

| 列名 | Go 类型 | 列类型 | 约束 | 语义 |
|---|---|---|---|---|
| `uid` | `int64` | `BIGINT`〔推〕 | PK | 用户 ID，一人一行 |
| `settings` | `ApplicationCloudSettingSlice` | `BLOB`〔tag〕 | 可空 | JSON 数组 `[{settingKey, settingValue}]`，序列化见 `user_app_cloud_setting.go:106`–`114` |
| `updated_unix_time` | `int64` | `BIGINT`〔推〕 | — | 更新时间 |

- **索引**：无，PK 即查询键。
- **关联**：1:1 于 `user`。这是**纯 KV 兜底表**：新增前端设置项无须改 schema，代价是无法用 SQL 按设置项筛选/统计。

---

## 5. 实体关系图

下图覆盖全部 18 张表。**注意**：图中所有连线都是「逻辑外键」——数据库里没有任何 `FOREIGN KEY` 约束，引用完整性由 Service 层的插入/删除逻辑维护（例如删除账户前检查交易与模板引用，`reference/ezbookkeeping/pkg/services/accounts.go:708`–`754`）。凡带 `deleted` 列的表，关联查询都必须额外加 `AND deleted = false`，否则会读到已软删的行（`reference/ezbookkeeping/pkg/services/transactions.go:2987`）。

```mermaid
erDiagram
    USER ||--o{ ACCOUNT : "拥有"
    USER ||--o{ TRANSACTION : "拥有"
    USER ||--o{ TRANSACTION_CATEGORY : "拥有"
    USER ||--o{ TRANSACTION_TAG_GROUP : "拥有"
    USER ||--o{ TRANSACTION_TAG : "拥有"
    USER ||--o{ TRANSACTION_TAG_INDEX : "拥有"
    USER ||--o{ TRANSACTION_TEMPLATE : "拥有"
    USER ||--o{ TRANSACTION_PICTURE_INFO : "拥有"
    USER ||--o| TWO_FACTOR : "至多一条TOTP"
    USER ||--o{ TWO_FACTOR_RECOVERY_CODE : "恢复码"
    USER ||--o{ USER_EXTERNAL_AUTH : "第三方绑定"
    USER ||--o{ TOKEN_RECORD : "登录令牌"
    USER ||--o| USER_APPLICATION_CLOUD_SETTING : "云设置"
    USER ||--o{ USER_CUSTOM_EXCHANGE_RATE : "自定义汇率"
    USER ||--o{ USER_CUSTOM_ICON : "自定义图标"
    USER ||--o{ IMPORT_PRESET : "导入预设"
    USER ||--o{ INSIGHTS_EXPLORER : "透视配置"

    ACCOUNT ||--o{ ACCOUNT : "父子两层"
    ACCOUNT ||--o{ TRANSACTION : "源或目标账户"
    ACCOUNT ||--o{ TRANSACTION_TEMPLATE : "模板账户"

    TRANSACTION_CATEGORY ||--o{ TRANSACTION_CATEGORY : "父子两层"
    TRANSACTION_CATEGORY ||--o{ TRANSACTION : "分类"
    TRANSACTION_CATEGORY ||--o{ TRANSACTION_TEMPLATE : "模板分类"

    TRANSACTION_TAG_GROUP ||--o{ TRANSACTION_TAG : "归类"
    TRANSACTION_TAG ||--o{ TRANSACTION_TAG_INDEX : "被打标"
    TRANSACTION ||--o{ TRANSACTION_TAG_INDEX : "关联标签"
    TRANSACTION ||--o{ TRANSACTION_PICTURE_INFO : "附图"
    TRANSACTION |o--o| TRANSACTION : "转账对手行related_id"

    USER {
        bigint uid PK "用户ID"
        varchar username UK "登录名32"
        varchar email UK "邮箱100"
        bigint default_account_id "默认账户"
        boolean deleted "软删除"
    }
    ACCOUNT {
        bigint account_id PK "账户ID"
        bigint uid "用户ID"
        bigint parent_account_id "父账户0为一级"
        varchar currency "3位货币码"
        bigint balance "余额最小单位x100"
        blob extend "JSON扩展"
        boolean deleted "软删除"
    }
    TRANSACTION {
        bigint transaction_id PK "交易ID"
        bigint uid "用户ID"
        tinyint type "1-5交易类型"
        bigint category_id "分类"
        bigint account_id "源账户"
        bigint transaction_time UK "秒x1000+序号"
        bigint amount "源侧金额"
        bigint related_id "对手行"
        bigint related_account_amount "目标侧金额"
        boolean deleted "软删除"
    }
    TRANSACTION_CATEGORY {
        bigint category_id PK "分类ID"
        bigint uid "用户ID"
        tinyint type "1收入2支出3转账"
        bigint parent_category_id "父分类0为一级"
        int display_order "排序"
        boolean deleted "软删除"
    }
    TRANSACTION_TAG {
        bigint tag_id PK "标签ID"
        bigint uid "用户ID"
        bigint tag_group_id "分组"
        varchar name "名称64"
        boolean deleted "软删除"
    }
    TRANSACTION_TAG_GROUP {
        bigint tag_group_id PK "分组ID"
        bigint uid "用户ID"
        varchar name "名称64"
        boolean deleted "软删除"
    }
    TRANSACTION_TAG_INDEX {
        bigint tag_index_id PK "关联ID"
        bigint uid "用户ID"
        bigint tag_id "标签"
        bigint transaction_id "交易"
        bigint transaction_time "冗余交易时间"
        boolean deleted "软删除"
    }
    TRANSACTION_TEMPLATE {
        bigint template_id PK "模板ID"
        bigint uid "用户ID"
        tinyint template_type "1普通2定时"
        tinyint scheduled_frequency_type "0-5频率"
        varchar scheduled_frequency "CSV"
        varchar tag_ids "CSV标签ID"
        bigint amount "金额"
        boolean deleted "软删除"
    }
    TRANSACTION_PICTURE_INFO {
        bigint picture_id PK "图片ID"
        bigint uid "用户ID"
        bigint transaction_id "关联交易0为未挂载"
        varchar picture_extension "扩展名"
        boolean deleted "软删除"
    }
    TOKEN_RECORD {
        bigint uid PK "用户ID"
        bigint user_token_id PK "令牌ID"
        tinyint token_type "1-8类型"
        varchar secret "密钥10"
        blob context "JSON上下文"
        bigint expired_unix_time "过期时间"
    }
    TWO_FACTOR {
        bigint uid PK "用户ID"
        varchar secret "TOTP密钥80"
    }
    TWO_FACTOR_RECOVERY_CODE {
        bigint uid PK "用户ID"
        varchar recovery_code PK "恢复码64"
        boolean used "是否已用"
    }
    USER_EXTERNAL_AUTH {
        bigint uid PK "用户ID"
        varchar external_auth_type PK "provider32"
        varchar external_username UK "第三方用户名"
        varchar external_email UK "第三方邮箱"
    }
    USER_CUSTOM_EXCHANGE_RATE {
        bigint uid PK "用户ID"
        bigint deleted_unix_time PK "0为生效中"
        varchar currency PK "货币码3"
        bigint rate "汇率x1e8"
    }
    USER_CUSTOM_ICON {
        bigint icon_id PK "图标ID"
        bigint uid "用户ID"
        int display_order "排序"
        boolean deleted "软删除"
    }
    IMPORT_PRESET {
        bigint preset_id PK "预设ID"
        bigint uid "用户ID"
        varchar name "名称64"
        blob data "JSON配置"
        boolean deleted "软删除"
    }
    INSIGHTS_EXPLORER {
        bigint explorer_id PK "透视ID"
        bigint uid "用户ID"
        blob data "JSON配置"
        boolean deleted "软删除"
    }
    USER_APPLICATION_CLOUD_SETTING {
        bigint uid PK "用户ID"
        blob settings "JSON设置数组"
    }
```

图解要点：

- **星型结构**：`user` 是唯一的一级实体，16 条边从它辐射出去；所有业务表第一列都是 `uid`，这是多租户隔离的物理基础。
- **自引用三处**：`account.parent_account_id`、`transaction_category.parent_category_id`、`transaction.related_id`，全部用 `0` 或对端 ID 表示，没有 `NULL` 语义。
- **1:1 两处**：`two_factor`、`user_application_cloud_setting`（都以 `uid` 作 PK，天然唯一）。
- **多对多一处**：`transaction` ↔ `transaction_tag` 通过 `transaction_tag_index`，并额外冗余 `transaction_time`。

---

## 6. 枚举与状态字典

所有枚举都以 `byte`/`uint8` 为底层类型存 `TINYINT`，**没有独立的字典表**，取值含义硬编码在 Go 常量里。这意味着：新增枚举值不需要 DDL，但数据库里读到的数字离开代码就无法解释。

### 6.1 账户类

| 枚举 | 数值 | 含义 | 证据 |
|---|---|---|---|
| `AccountCategory` | 1 | 现金 | `reference/ezbookkeeping/pkg/models/account.go:18` |
| | 2 | 支票/活期账户（Checking） | `account.go:19` |
| | 3 | 信用卡（**负债**） | `account.go:20` |
| | 4 | 虚拟账户 | `account.go:21` |
| | 5 | 债务（**负债**） | `account.go:22` |
| | 6 | 应收款 | `account.go:23` |
| | 7 | 投资 | `account.go:24` |
| | 8 | 储蓄账户（Savings） | `account.go:25` |
| | 9 | 存单 | `account.go:26` |
| `AccountType` | 1 | 单一账户 | `account.go:68` |
| | 2 | 主账户 + 子账户 | `account.go:69` |
| `core.IconType` | 0 | 系统内置图标 | `reference/ezbookkeeping/pkg/core/icon.go:11` |
| | 1 | 用户上传图标 | `core/icon.go:12` |

资产/负债不是存储列，而是由 `category` 通过两张硬编码映射表推导（`account.go:29`–`51`），出参时计算 `isAsset`/`isLiability`（`account.go:254`–`255`）。

### 6.2 交易类

| 枚举 | 数值 | 含义 | 证据 |
|---|---|---|---|
| `TransactionType`（API 层） | 1 | 余额调整 | `reference/ezbookkeeping/pkg/models/transaction.go:24` |
| | 2 | 收入 | `transaction.go:25` |
| | 3 | 支出 | `transaction.go:26` |
| | 4 | 转账 | `transaction.go:27` |
| `TransactionDbType`（落库） | 1 | `MODIFY_BALANCE` 余额调整 | `transaction.go:59` |
| | 2 | `INCOME` 收入 | `transaction.go:60` |
| | 3 | `EXPENSE` 支出 | `transaction.go:61` |
| | 4 | `TRANSFER_OUT` 转出 | `transaction.go:62` |
| | 5 | `TRANSFER_IN` 转入 | `transaction.go:63` |
| `TransactionRelatedAccountType` | 1 | 转出方 | `transaction.go:50` |
| | 2 | 转入方 | `transaction.go:51` |

**关键点**：API 的 `TransactionType`（4 值）与库里的 `TransactionDbType`（5 值）不是同一套枚举，转账在库中被拆成 4/5 两行，双向转换见 `transaction.go:31`–`43` 与 `transaction.go:85`–`110`。若在库里只存 4 值，转账就无法用「一行一笔」的方式表达收付两侧。

### 6.3 分类 / 标签 / 模板 / 定时

| 枚举 | 数值 | 含义 | 证据 |
|---|---|---|---|
| `TransactionCategoryType` | 1 | 收入分类 | `reference/ezbookkeeping/pkg/models/transaction_category.go:13` |
| | 2 | 支出分类 | `transaction_category.go:14` |
| | 3 | 转账分类 | `transaction_category.go:15` |
| `TransactionTemplateType` | 1 | 普通模板 | `reference/ezbookkeeping/pkg/models/transaction_template.go:15` |
| | 2 | 定时模板 | `transaction_template.go:16` |
| `TransactionScheduleFrequencyType` | 0 | 禁用 | `transaction_template.go:24` |
| | 1 | 每周（`scheduled_frequency` 存星期几 CSV） | `transaction_template.go:25` |
| | 2 | 每月（存几号 CSV） | `transaction_template.go:26` |
| | 3 | 每天 | `transaction_template.go:27` |
| | 4 | 每年（存月-日 CSV） | `transaction_template.go:28` |
| | 5 | 每 N 天（存单个 N） | `transaction_template.go:29` |
| `ScheduledTransactionStatus` | 1 | 生效 | `transaction_template.go:36` |
| | 2 | 已禁用（频率=0） | `transaction_template.go:37` |
| | 3 | 已过期（`scheduled_end_time < now`） | `transaction_template.go:38` |

`ScheduledTransactionStatus` **不落库**，是读时按 `scheduled_frequency_type` 与 `scheduled_end_time` 计算出来的（`transaction_template.go:195`–`203`）。`TransactionTagGroup` **没有类型枚举**——只有名字与排序。

### 6.4 用户偏好与范围

| 枚举 | 数值 | 含义 | 证据 |
|---|---|---|---|
| `TransactionEditScope` | 0 | 不允许编辑 | `reference/ezbookkeeping/pkg/models/user.go:16` |
| | 1 | 全部可编辑 | `user.go:17` |
| | 2 | 今天及以后 | `user.go:18` |
| | 3 | 最近 24 小时及以后 | `user.go:19` |
| | 4 | 本周及以后 | `user.go:20` |
| | 5 | 本月及以后 | `user.go:21` |
| | 6 | 本年及以后 | `user.go:22` |
| | 7 | 上次对账时间及以后 | `user.go:23` |
| | 255 | 非法值 | `user.go:24` |
| `AmountColorType` | 0 | 默认 | `user.go:58` |
| | 1 | 绿 | `user.go:59` |
| | 2 | 红 | `user.go:60` |
| | 3 | 黄 | `user.go:61` |
| | 4 | 黑/白（跟随主题） | `user.go:62` |
| | 5 | 蓝 | `user.go:63` |
| | 255 | 非法值 | `user.go:64` |

### 6.5 令牌与外部认证

| 枚举 | 数值/取值 | 含义 | 证据 |
|---|---|---|---|
| `core.TokenType` | 1 | 普通登录令牌 | `reference/ezbookkeeping/pkg/core/token_claims.go:28` |
| | 2 | 待 2FA 验证的临时令牌 | `token_claims.go:29` |
| | 3 | 邮箱验证令牌 | `token_claims.go:30` |
| | 4 | 密码重置令牌 | `token_claims.go:31` |
| | 5 | MCP 访问令牌 | `token_claims.go:32` |
| | 6 | OAuth2 回调待验证令牌 | `token_claims.go:33` |
| | 7 | OAuth2 回调令牌 | `token_claims.go:34` |
| | 8 | API Key | `token_claims.go:35` |
| `core.UserExternalAuthType` | `oidc` | 通用 OIDC | `reference/ezbookkeeping/pkg/core/user_external_auth_type.go:9` |
| | `nextcloud` | Nextcloud | `user_external_auth_type.go:10` |
| | `gitea` | Gitea | `user_external_auth_type.go:11` |
| | `github` | GitHub | `user_external_auth_type.go:12` |

**2FA 没有类型枚举**：`two_factor` 表只有 `secret`，实现上固定为 TOTP（依赖 `pquerna/otp`，`reference/ezbookkeeping/go.mod:27`），既没有 `type` 列也没有「是否启用」列——行存在即启用。

### 6.6 仅存在于查询参数、不落库的枚举

| 枚举 | 数值 | 含义 | 证据 |
|---|---|---|---|
| `TransactionTagFilterType` | 0 | 含任一标签 | `reference/ezbookkeeping/pkg/models/transaction.go:120` |
| | 1 | 含全部标签 | `transaction.go:121` |
| | 2 | 不含任一 | `transaction.go:122` |
| | 3 | 不含全部 | `transaction.go:123` |

---

## 7. 关键设计专题

### 7.1 金额、精度与多币种

**标度：int64 + 固定 2 位小数（乘以 100）。**

- 解析入口 `utils.ParseAmount`：字符串按 `.` 切分，小数位**最多 2 位**，超过直接报错；返回值 `sign*integer*100 + sign*decimals`（`reference/ezbookkeeping/pkg/utils/converter.go:116`–`190`，关键行 `:163`–`166`、`:189`）。同时做了溢出防护：`integer > (MaxInt64-decimals)/100` 时拒绝（`converter.go:185`–`187`）。
- 格式化入口 `utils.FormatAmount`：整数串末尾两位插入小数点（`converter.go:105`–`108`、`:192`–`217`）。
- 取值范围：`±999,999,999,999,999`（`reference/ezbookkeeping/pkg/models/transaction.go:14`–`15`），即十进制 **±9,999,999,999,999.99**；校验器在入参即拦截（`reference/ezbookkeeping/pkg/validators/transaction_amount.go:14`）。
- **为什么不用 `DECIMAL`**：三种数据库对 `DECIMAL` 的驱动处理不一致（`lib/pq` 返回字符串、`go-sql-driver` 返回 `[]byte`），用 `BIGINT` 可让三种库的 Go 扫描结果一致，且加减无需精度上下文。代价是**所有金额必须由应用层保证不越界**——这正是 `updateAccountBalance` 里那三个 `Where` 条件存在的原因（`reference/ezbookkeeping/pkg/services/transactions.go:2885`–`2891`），溢出时返回 `ErrAccountBalanceOverflow`（`:2896`）。

**账户余额是物化列，用 SQL 原地加减：**

```go
updateSession.SetExpr("balance", fmt.Sprintf("balance+(%d)", delta)).Update(account)
```

（`reference/ezbookkeeping/pkg/services/transactions.go:2893`）先按 `delta` 正负加下/上界条件（`:2885`–`2891`），再原子 `UPDATE`，避免「读-改-写」竞态。余额来源是逐笔交易增量维护，代码里**没有**全量重算逻辑（全仓检索 `recalculat`/`rebuild` 无结果），一旦某次事务写失败而余额已改，只能靠人工修数据。

**统计用 `big.Int` 而不是 int64：**

`GetAccountsTotalIncomeAndExpense` 返回 `map[int64]*big.Int`（`transactions.go:2188`），因为「多账户同期求和」很容易超过单笔上限。聚合在 Go 里完成，而不是 SQL `SUM()`（`transactions.go:2361`–`2378` 分页取列 → `:2380` 起在内存累加），这样也规避了三库对 `SUM(BIGINT)` 溢出行为不一致的问题。

**多币种：交易表不带币种，汇率不留快照。**

- 币种只存在 `account.currency`（`reference/ezbookkeeping/pkg/models/account.go:88`），`transaction` 的 21 个字段里**没有任何 currency 列**（`transaction.go:127`–`149`）。一笔交易的币种 = 其账户的币种。
- 跨币种转账用**两个金额**表达：`amount`（源账户侧）与 `related_account_amount`（目标账户侧）（`transaction.go:136`、`:139`），因此天然支持「转出 100 USD / 到账 92 EUR」。
- 统计出参按币种分组，而不是折算成一个本位币：`amountsMap[account.Currency]`（`reference/ezbookkeeping/pkg/api/transactions.go:898`–`917`）。
- 汇率在 `user_custom_exchange_rate` 中以定点整数存，放大 `1e8`（`reference/ezbookkeeping/pkg/models/exchange_rate.go:9`、`:96`），读取时再做浮点除法（`exchange_rate.go:54`–`65`）。
- **风险**：因为交易表没有 `exchange_rate` 快照列，历史统计的折算结果依赖「当前」汇率，汇率一变历史报表就变。实际换算发生在前端（`reference/ezbookkeeping/src/stores/exchangeRates.ts:52`–`91` 维护汇率表，`src/stores/account.ts:7` 引用），数据库层面无法审计「当时用的是什么汇率」。

**时间也是定点整数**：`transaction_time = unix秒 * 1000 + 秒内序号`（`reference/ezbookkeeping/pkg/utils/datetimes.go:517`–`530`）。取秒用整除（`:530`），取当天范围用 `*1000` 与 `*1000+999`（`:517`–`527`）。这样一列同时承担「业务时间」「排序键」「唯一性」「分页游标」四个职责，代价是不可读（排查问题必须除以 1000），且**一秒内最多 1000 笔/用户**（`transactions.go:2744`–`2746` 的 `ErrTooMuchTransactionInOneSecond`）。

### 7.2 多租户隔离（Uid）与软删除

**隔离方式：共享表 + `uid` 列**（不是 schema 隔离、不是 database 隔离）。全部 18 张表中，16 张有 `uid` 列，且**每一个查询都把 `uid` 写进 WHERE**，例如：

- `WHERE uid=? AND deleted=?`（`reference/ezbookkeeping/pkg/services/accounts.go:53`）
- 条件构造器统一以 `uid=? AND deleted=?` 开头（`reference/ezbookkeeping/pkg/services/transactions.go:2987`）
- 按主键取单条时也带 `uid`：`sess.ID(transactionId).Where("uid=? AND deleted=?", ...)`（`transactions.go:507`）——这是防越权读的关键写法。

**软删除实现：`Deleted bool` + `DeletedUnixTime int64`**，不用 `deleted_at IS NULL`。全表统一：

| 表 | 软删除列 | 证据 |
|---|---|---|
| `user` | `deleted` + `deleted_unix_time` | `reference/ezbookkeeping/pkg/models/user.go:122`、`:126` |
| `account` | 同上 | `account.go:79`、`:95` |
| `transaction` | 同上 | `transaction.go:130`、`:148` |
| `transaction_category` / `transaction_tag` / `transaction_tag_group` / `transaction_template` / `transaction_picture_info` / `user_custom_icon` / `import_preset` / `insights_explorer` | 同上 | 各自模型对应行 |
| `token_record` / `two_factor` / `two_factor_recovery_code` / `user_external_auth` / `user_application_cloud_setting` | **无**（物理删除） | `token_record.go:9`–`20`、`two_factor.go:4`–`8` |
| `user_custom_exchange_rate` | 用 `deleted_unix_time` 做 PK 成员（版本化） | `exchange_rate.go:14` |

**软删除与唯一约束的冲突（真实存在，共 3 处）：**

1. **`user` 的 `UNIQUE(username)` / `UNIQUE(email)` 不含 `deleted`**（`user.go:92`–`93`）。`DeleteUser` 是软删除（`reference/ezbookkeeping/pkg/services/users.go:649`–`673`），而重名检查只看未删除行（`users.go:676`–`687`）。结果：用户 A 注销后，同名用户注册时 `ExistsUsername` 返回 false → 放行 → `INSERT` 触发唯一冲突，最终以数据库错误（而非友好的「用户名已存在」）失败。这是本设计最典型的「逻辑删除 + 物理唯一索引」错配。
2. **`transaction` 的 `UNIQUE(uid, transaction_time)` 不含 `deleted`**（`transaction.go:129`、`:134`）。所以软删的交易**仍然占用那一毫秒序号**。作者的应对很直接：插入失败 → 回滚到 savepoint → 查同秒内最大 `transaction_time` → `+1` 重试（`transactions.go:2716`–`2758`）。这既是「修复」也是「补偿」，代价是插入路径多一次查询与一次重试。
3. **`user_external_auth` 的唯一键是全局的**（`user_external_auth.go:8`–`10`），但解绑是物理删除（`reference/ezbookkeeping/pkg/services/user_external_auths.go:113`），**不会**留下占用记录——这里反而是安全的。

**相反的例子**：`transaction_tag`、`transaction_category`、`transaction_tag_group` 的名字唯一性**完全靠应用层**（`reference/ezbookkeeping/pkg/services/transaction_tags.go:466`–`472`），数据库没有唯一索引，所以「软删后同名重建」不会冲突。可见作者对不同表采取了不一致的策略。

**级联删除靠应用层逐表 `UPDATE`**，没有数据库级联：

- 删账户：账户 → 关联交易 → （余额清零）（`accounts.go:756`–`784`）
- 删交易：本行 → 转账对手行 → `transaction_tag_index` → `transaction_picture_info` → 账户余额回滚（`transactions.go:1946`–`1979`）
- 清空全部：四张表一起软删（`transactions.go:2078`–`2100`）

风险：任何一条 `UPDATE` 漏写（或分批处理中途失败），就会留下「交易已删、标签索引还在」这类悬挂数据；由于没有 FK，数据库不会报错。

### 7.3 多数据库兼容（SQLite / MySQL / PostgreSQL）

**同一份 struct 如何适配三库**——四条策略：

1. **只用「三种库都有且语义接近」的类型**。`BIGINT`/`INT`/`SMALLINT`/`TINYINT`/`VARCHAR(n)`/`BLOB`/`BOOLEAN` 是最大公约数；**不用** `JSON`、`ENUM`、`ARRAY`、`UUID`、`TIMESTAMP`、`SERIAL`、`AUTO_INCREMENT`。
2. **时间全部转 `int64` 秒**，绕开 `DATETIME`/`TIMESTAMP` 的时区与精度差异；交易甚至把精度再编码进整数（§7.1）。
3. **ID 由应用生成**（§1 的 63-bit 雪花），完全回避自增语义差异：MySQL 的 `AUTO_INCREMENT`、PG 的 `SERIAL/IDENTITY`、SQLite 的 `ROWID` 三套机制都不需要适配，`Sync2` 也不用处理序列。
4. **差异用「方言分支」隔离在一个文件里**，业务代码零感知（`reference/ezbookkeeping/pkg/datastore/`）。

**具体差异与处理：**

| 差异点 | 处理方式 | 证据 |
|---|---|---|
| 连接串 | 三套模板：MySQL `user:pass@tcp(host)/db?charset=utf8mb4&parseTime=true`；PG `postgres://...?sslmode=`；SQLite `file:...?cache=shared&mode=rwc` | `reference/ezbookkeeping/pkg/datastore/datastore_container.go:126`、`:141`、`:147` |
| MySQL unix socket | `host` 以 `/` 开头时协议改 `unix` | `datastore_container.go:122`–`124` |
| PG 必须带 `ssl_mode` | 仅 PG 读取 `ssl_mode` 配置项 | `reference/ezbookkeeping/pkg/settings/setting.go:785`–`787` |
| **事务内语句失败** | 只有 PG 会让整个事务进入 aborted 状态，因此**只有 PG 真正下发 `SAVEPOINT`/`ROLLBACK TO SAVEPOINT`**，MySQL/SQLite 分支直接 `return nil` | `reference/ezbookkeeping/pkg/datastore/database.go:71`–`89` |
| 大小写不敏感搜索 | 用 `LOWER(comment) LIKE LOWER(?)` 而不是 `ILIKE`（PG 专属） | `reference/ezbookkeeping/pkg/services/transactions.go:3135`–`3136` |
| 位运算 | `feature_restriction\|(N)`，三种库都支持 `\|` 运算符 | `reference/ezbookkeeping/pkg/services/users.go:569` |
| `bool` | 统一传 Go `bool` 作为绑定参数，由驱动转换（MySQL `TINYINT(1)` / PG `BOOLEAN` / SQLite 整数） | `transactions.go:2987`–`2990` |
| 大文本 | `MEDIUMBLOB`（MySQL 原生）在 PG/SQLite 由 xorm 映射为大二进制类型（**具体 DDL 待确认**）；`string` 与 `BLOB` 组合使用 | `reference/ezbookkeeping/pkg/models/import_preset.go:14`、`reference/ezbookkeeping/pkg/models/explorer.go:12` |

**索引名长度**：最长索引名 61 字符（`IDX_transaction_tag_index_uid_deleted_transaction_time_tag_id`），低于 PostgreSQL 的 63 字节标识符上限，因此不会发生截断冲突——这是一处「恰好安全」而非刻意设计的安全（`reference/ezbookkeeping/pkg/models/transaction_tag_index.go:6`）。

**SQLite 的并发/锁处理：几乎没有。**

- 连接串为 `file:%s?cache=shared&mode=rwc`（`datastore_container.go:147`）：共享缓存模式、读写创建，但**未开启 WAL**、**未设置 `busy_timeout`**（全仓检索 `journal_mode`/`busy_timeout`/`PRAGMA` 均无结果）。
- 连接池默认 `max_open_conn = 0`（不限制，`reference/ezbookkeeping/pkg/settings/setting.go:179`、`conf/ezbookkeeping.ini:67`），`max_idle_conn = 2`（`setting.go:178`）。
- 推论（**风险，未实机验证**）：在默认配置下，多个并发写事务会争抢 SQLite 的写锁并直接返回 `SQLITE_BUSY`，而不会排队等待。仓库里没有针对 SQLite 的连接数修正建议。若要用 SQLite，应显式设 `max_open_conn = 1` 并加 `_busy_timeout`。

### 7.4 索引设计与高频查询

**27 个二级索引全清单**（列顺序 = tag 在 struct 中出现的顺序；xorm 按字段声明顺序组装索引列）：

| # | 表 | 索引名 | 列（顺序） | 类型 | 证据 |
|---|---|---|---|---|---|
| 1 | `account` | `IDX_account_uid_deleted_parent_account_id_order` | uid, deleted, parent_account_id, display_order | 普通 | `account.go:78`–`84` |
| 2 | `transaction` | `UQE_transaction_uid_time` | uid, transaction_time | 唯一 | `transaction.go:129`、`:134` |
| 3 | `transaction` | `IDX_transaction_uid_deleted_time` | uid, deleted, transaction_time | 普通 | `transaction.go:129`–`134` |
| 4 | `transaction` | `IDX_transaction_uid_deleted_type_time` | uid, deleted, type, transaction_time | 普通 | `transaction.go:130`–`134` |
| 5 | `transaction` | `IDX_transaction_uid_deleted_type_account_id_time` | uid, deleted, type, account_id, transaction_time | 普通 | `transaction.go:130`–`134` |
| 6 | `transaction` | `IDX_transaction_uid_deleted_category_id_time` | uid, deleted, category_id, transaction_time | 普通 | `transaction.go:130`–`134` |
| 7 | `transaction` | `IDX_transaction_uid_deleted_account_id_time` | uid, deleted, account_id, transaction_time | 普通 | `transaction.go:130`–`134` |
| 8 | `transaction` | `IDX_transaction_uid_deleted_time_longitude_latitude` | uid, deleted, geo_longitude, geo_latitude | 普通 | `transaction.go:130`、`:142`–`143` |
| 9 | `transaction_category` | `IDX_category_uid_deleted_type_parent_category_id_order` | uid, deleted, type, parent_category_id, display_order | 普通 | `transaction_category.go:21`–`26` |
| 10 | `transaction_tag_group` | `IDX_tag_group_uid_deleted_order` | uid, deleted, display_order | 普通 | `transaction_tag_group.go:6`–`9` |
| 11 | `transaction_tag` | `IDX_tag_uid_deleted_group_order` | uid, deleted, tag_group_id, display_order | 普通 | `transaction_tag.go:6`–`10` |
| 12 | `transaction_tag_index` | `IDX_transaction_tag_index_uid_deleted_tag_id_transaction_id` | uid, deleted, tag_id, transaction_id | 普通 | `transaction_tag_index.go:6`–`10` |
| 13 | `transaction_tag_index` | `IDX_transaction_tag_index_uid_deleted_transaction_time_tag_id` | uid, deleted, transaction_time, tag_id | 普通 | `transaction_tag_index.go:6`–`9` |
| 14 | `transaction_tag_index` | `IDX_transaction_tag_index_uid_deleted_transaction_id` | uid, deleted, transaction_id | 普通 | `transaction_tag_index.go:6`–`10` |
| 15 | `transaction_template` | `IDX_transaction_template_uid_deleted_template_type_order` | uid, deleted, template_type, display_order | 普通 | `transaction_template.go:44`–`64` |
| 16 | `transaction_template` | `IDX_transaction_template_deleted_type_freqtype_scheduled_time` | deleted, template_type, scheduled_frequency_type, scheduled_start_time, scheduled_end_time, scheduled_at | 普通 | `transaction_template.go:45`–`55` |
| 17 | `transaction_picture_info` | `IDX_transaction_picture_uid_deleted_transaction_id_picture_id` | uid, deleted, transaction_id, picture_id | 普通 | `transaction_picture_info.go:12`–`15` |
| 18 | `transaction_picture_info` | `IDX_transaction_picture_uid_deleted_picture_id` | uid, deleted, picture_id | 普通 | `transaction_picture_info.go:12`–`15` |
| 19 | `user_custom_icon` | `IDX_user_custom_icon_uid_deleted_order` | uid, deleted, display_order | 普通 | `user_custom_icon.go:13`–`15` |
| 20 | `import_preset` | `IDX_import_preset_uid_deleted_order` | uid, deleted, display_order | 普通 | `import_preset.go:10`–`13` |
| 21 | `insights_explorer` | `IDX_insights_explorer_uid_deleted_order` | uid, deleted, display_order | 普通 | `explorer.go:8`–`11` |
| 22 | `token_record` | `IDX_token_record_uid_type_expired_time` | uid, token_type, expired_unix_time | 普通 | `token_record.go:11`–`18` |
| 23 | `token_record` | `IDX_token_record_expired_time` | uid, expired_unix_time | 普通 | `token_record.go:11`、`:18` |
| 24 | `user_external_auth` | `uqe_userexternalauth_authtype_username` | external_auth_type, external_username | 唯一 | `user_external_auth.go:8`–`9` |
| 25 | `user_external_auth` | `uqe_userexternalauth_authtype_email` | external_auth_type, external_email | 唯一 | `user_external_auth.go:8`、`:10` |
| 26 | `user` | （xorm 生成名，待确认） | username | 唯一（列级） | `user.go:92` |
| 27 | `user` | （xorm 生成名，待确认） | email | 唯一（列级） | `user.go:93` |

分布：`transaction` 独占 7 个（含唯一键），`transaction_tag_index` 3 个，`transaction_picture_info` 2 个，`transaction_template` 2 个，`token_record` 2 个，`user_external_auth` 2 个，`user` 2 个，其余 1 个或 0 个。

**高频查询覆盖率评估：**

| 查询场景 | 实际 SQL 形态 | 命中索引 | 评价 |
|---|---|---|---|
| 按用户 + 时间倒序翻页 | `WHERE uid=? AND deleted=? AND transaction_time<=? ORDER BY transaction_time DESC LIMIT n` | #3 完全覆盖，且索引序即排序序 | ✅ 优秀，无排序开销 |
| 按类型筛选 | 追加 `AND type=?` | #4 | ✅ |
| 按分类统计 | `AND category_id IN (...)` | #6 | ✅ |
| 单账户流水 | `AND account_id=?` | #7 | ✅ |
| 账户 + 类型 | `AND account_id=? AND type=?` | #5 | ✅ |
| 按标签筛选 | 子查询 `FROM transaction_tag_index WHERE uid=? AND deleted=? AND transaction_time BETWEEN ? AND ? AND tag_id IN (...)`，外层 `transaction_id IN (sub)` | #13（时间范围）+ #12（标签维度） | ⚠️ 部分覆盖：**缺少 `(uid, deleted, tag_id, transaction_time)`**，标签维度无法同时利用时间范围；「含全部标签」还要 `GROUP BY transaction_id HAVING COUNT(DISTINCT tag_id)>=n`（`transactions.go:3183`），属于聚合过滤，索引帮助有限 |
| 「无标签」筛选 | `NOT IN (SELECT transaction_id FROM transaction_tag_index ...)` | 反连接，无专用索引 | ⚠️ 大用户下退化明显（`transactions.go:3158`–`3159`） |
| 摘要/统计 | `SELECT type, category_id, account_id, related_account_id, transaction_time, timezone_utc_offset, amount` + 时间范围 | #3（范围），其余列需回表 | ⚠️ 非覆盖索引，统计要全量回表；作者选择在 Go 里聚合（§7.1） |
| 备注关键词搜索 | `LOWER(comment) LIKE LOWER('%kw%')` | 无（前后通配符） | ❌ 必然全表扫描（`transactions.go:3134`–`3141`） |
| 按经纬度找附近 | `WHERE uid=? AND deleted=? AND geo_longitude=? ...` | #8 | ⚠️ 无 B-tree 空间能力，等值查询意义有限（`transaction.go:142`–`143`） |
| 定时任务扫模板 | `WHERE deleted=? AND template_type=? AND scheduled_frequency_type IN (...) AND scheduled_at>=? AND scheduled_at<?` | #16（前 3 列）+ 过滤 | ⚠️ `scheduled_frequency_type IN` 之后 `scheduled_at` 无法走索引；且该索引**不含 uid**，是全库扫描索引（`transactions.go:784`–`797`） |
| 过期令牌清理 | `WHERE expired_unix_time<=?`（遍历 shard） | #23 前导列是 uid，**用不上** | ❌ 索引名与列不符：实际只能全表扫（`tokens.go:375`） |

**索引冗余分析**：`(uid, deleted, transaction_time)`（#3）与 `(uid, deleted, type, transaction_time)`（#4）不构成前缀关系（`type` 插在中间），两者都必须保留；同理 #4 与 #5、#6 与 #7 也各有存在理由。真正的冗余很轻微（#5 的 `(uid, deleted, type)` 前缀可被 #4 覆盖），但 `transaction` 单表 7 个索引意味着**每次插入要维护 7 棵 B-tree**，批量导入 10 万笔时的写放大不可忽视。

**转账目标账户的索引缺口**：`transaction.related_account_id`（转账目标账户）在条件里被大量使用（`transactions.go:3026`、`:3042`、`:1835`），但**没有任何以 `related_account_id` 为列的索引**——按目标账户筛选只能靠 `type` 索引 + 回表过滤。

### 7.5 扩展字段与 JSON/BLOB 列

本项目有 4 种「非结构化存储」手法，用途各不相同：

| 位置 | 列类型 | 序列化方式 | 用途 | 证据 |
|---|---|---|---|---|
| `account.extend` | `BLOB`〔tag〕 | 自定义类型 + `FromDB`/`ToDB` | 账户的可选属性：`lastReconciledTime`、`creditCardStatementDate`、`creditCardLimit` | `reference/ezbookkeeping/pkg/models/account.go:91`、`:99`–`103`、`:261`–`268` |
| `user_application_cloud_setting.settings` | `BLOB`〔tag〕 | 切片类型 + `FromDB`/`ToDB` | 前端约 45 个设置项，`[]ApplicationCloudSetting{key,value}` | `reference/ezbookkeeping/pkg/models/user_app_cloud_setting.go:87`、`:106`–`114` |
| `insights_explorer.data` | `MEDIUMBLOB`〔tag〕 | 服务层手动 `json.Marshal/Unmarshal`（列类型是 `string`） | 自定义透视配置，结构由前端定义 | `reference/ezbookkeeping/pkg/models/explorer.go:12`、`:71`–`89` |
| `import_preset.data` | `MEDIUMBLOB`〔tag〕 | 同上 | 导入映射/脚本配置，上限 16MB | `reference/ezbookkeeping/pkg/models/import_preset.go:5`、`:14`、`:78`–`93` |
| `token_record.context` | `BLOB`〔tag〕 | 字符串，按 token 类型约定 JSON 结构 | MCP 工具位掩码、OAuth2 回调身份 | `reference/ezbookkeeping/pkg/models/token_record.go:16`、`:23`–`32` |

**`ToDB`/`FromDB` 是 xorm 的自定义列序列化约定**：字段类型实现这两个方法后，xorm 读写该列时会自动调用，业务代码完全不用感知（`account.go:261`–`268`）。相比在每个 Service 里 `json.Marshal`，这种写法把序列化内聚到模型层。

**代价与边界**：

- 无法用 SQL 过滤/排序/聚合扩展列。例如「找出所有信用卡额度 > X 的账户」只能全表读回 Go 再筛。
- 无法加 `NOT NULL`/`CHECK` 约束，脏数据只能靠反序列化时报错暴露（`explorer.go:74`–`:80`）。
- `MEDIUMBLOB` 只在 MySQL 有原生类型；PG 上 xorm 会映射为大二进制（具体类型**待确认**），SQLite 上为 `BLOB`——跨库语义一致但**容量上限行为不同**（MySQL 16MB，SQLite 上限约 1GB，取决于 `SQLITE_MAX_LENGTH` 编译期设置）。
- `TransactionTemplate.TagIds` 与 `ScheduledFrequency` 是另一种反范式：**逗号分隔的 ID 串存 `VARCHAR`**（`reference/ezbookkeeping/pkg/models/transaction_template.go:52`、`:58`，解析在 `:181`–`192`）。它比 JSON 更省，但连「是不是合法 ID」都无法约束。

### 7.6 无迁移文件的 Schema 演进

**机制**：每次 `database update` 或 Web 启动（当 `auto_update_database=true`）时，对 18 张表**逐表**调用 `SyncStructs`，内部即 `engineGroup.Sync2(bean)`（`reference/ezbookkeeping/pkg/datastore/database.go:91`–`93`）。

- 触发点 1：`ezbookkeeping server run` 启动时（`reference/ezbookkeeping/cmd/webserver.go:53`–`60`）。
- 触发点 2：`ezbookkeeping database update` 子命令（`reference/ezbookkeeping/cmd/database.go:25`–`43`）。
- 配置开关：`auto_update_database`，默认 `true`（`reference/ezbookkeeping/pkg/settings/setting.go:801`、`conf/ezbookkeeping.ini:76`）。

**`Sync2` 能做什么 / 不能做什么**（结合 xorm 语义与本地代码用法，标注为「（xorm Sync2 行为推导）」）：

| 变更类型 | Sync2 行为 | 后果 |
|---|---|---|
| 新增表 | 自动 `CREATE TABLE` | ✅ 免迁移 |
| 新增列 | 自动 `ALTER TABLE ADD COLUMN` | ✅ 但对已有行，新列取零值（`NOT NULL` 且无默认值时，MySQL/PG 可能失败） |
| 新增索引 | 自动 `CREATE INDEX` | ✅ |
| 删除字段 | **不删列** | ⚠️ 旧列残留；若残留列是 `NOT NULL` 且无默认值，而新代码不再写它 → `INSERT` 直接失败 |
| 修改字段类型/长度 | **不改**（xorm 不比对类型差异做 `ALTER`） | ⚠️ 代码以为改了，库里还是旧类型，长度截断/精度丢失在运行期才暴露 |
| 重命名列 | 视为「删旧列 + 加新列」 | ⚠️ 数据丢失，且旧列还在 |
| 删除索引 | 一般不主动 `DROP` | ⚠️ 索引越积越多 |
| 改索引列顺序/名字 | 可能生成**新旧两个索引** | ⚠️ 写放大 |

**实际演进风险（按严重度排序）**：

1. **不可回滚**。没有 down 脚本，升级失败只能靠备份恢复。
2. **非原子**。18 次独立 `Sync2`（`cmd/database.go:48`–`184`），中途某张表失败会留下「一半新结构」的库；失败发生在启动阶段还会导致服务起不来（`webserver.go:55`–`59` 直接 return err）。
3. **无人值守执行 DDL**。默认 `auto_update_database=true`，意味着**滚动升级/多副本同时启动时会并发 DDL**，MySQL 上可能互相阻塞或报 `Duplicate column`。
4. **类型变更静默失效**。这是最隐蔽的一条：把 `VARCHAR(64)` 改成 `VARCHAR(128)` 只需改 tag，程序照跑，但库里仍是 64，超长字符串在 MySQL 严格模式下报错、非严格模式下被截断。
5. **无 schema 版本记录**。无法回答「这个库是哪个版本的结构」，排障只能靠 `DESCRIBE` 人工比对。

---

## 8. Schema 演进与运维

**升级流程（官方唯一路径）**：

```
备份数据库 → 停服 → 替换二进制 → （默认）启动时自动 Sync2 或手动 database update → 启动服务
```

- 备份：SQLite 直接拷 `data/ezbookkeeping.db`（路径来自 `db_path`，`conf/ezbookkeeping.ini:61`）；MySQL/PG 用外部工具。**项目不提供内置备份命令**。
- 结构升级：`ezbookkeeping database update`（`reference/ezbookkeeping/cmd/database.go:13`–`23`）。
- 若关闭自动升级（`auto_update_database=false`），必须手动执行上一步，否则新代码可能读写不存在的列。

**导出/导入相关**：数据库里**没有备份表、没有快照表、没有审计表**。

- 导出走 API 现算：`ExportTransactionDataRequest` 只是查询参数（`reference/ezbookkeeping/pkg/models/data_management.go:31`–`41`），数据从 `transaction` 实时读出转 CSV/其他格式。
- 「清空数据」是软删除四连（`transactions.go:2078`–`2100`），因此**清空后库文件不会变小**，长期使用需要外部 `VACUUM`（SQLite）/`OPTIMIZE`（MySQL）。
- 图片/图标二进制不在库里，备份必须**同时备份对象存储**（本地磁盘或 S3，路径规则见 `reference/ezbookkeeping/pkg/services/base.go:171`–`181`），否则恢复后图片全丢。

**定时任务与库的关系**（`reference/ezbookkeeping/pkg/cron/cron_jobs.go`）：

| 任务 | 周期语义 | 触及的表 | 证据 |
|---|---|---|---|
| `RemoveExpiredTokens` | 定期 | `token_record`（物理 `DELETE`） | `reference/ezbookkeeping/pkg/cron/cron_jobs.go:12`–`13`、`tokens.go:375` |
| `CreateScheduledTransaction` | 按分钟对齐 | 读 `transaction_template`，写 `transaction` / `transaction_tag_index` / `account.balance` | `reference/ezbookkeeping/pkg/cron/cron_jobs.go:24`–`25`、`transactions.go:765`–`838` |

**连接池运维参数**：

| 配置项 | 默认 | 说明 | 证据 |
|---|---|---|---|
| `max_idle_conn` | 2 | 空闲连接数，0 表示不保留 | `reference/ezbookkeeping/pkg/settings/setting.go:178`、`conf/ezbookkeeping.ini:64` |
| `max_open_conn` | 0（不限） | 最大连接数 | `setting.go:179`、`conf/ezbookkeeping.ini:67` |
| `conn_max_lifetime` | 14400 秒 | 连接最长存活 | `setting.go:180`、`conf/ezbookkeeping.ini:70` |
| `log_query` | false | 打印每条 SQL 与耗时 | `setting.go:800`、`conf/ezbookkeeping.ini:73` |

这些参数通过 `engineGroup.SetMaxIdleConns/SetMaxOpenConns/SetConnMaxLifetime` 生效（`reference/ezbookkeeping/pkg/datastore/datastore_container.go:102`–`104`）。

**多副本部署注意**：`xorm.NewEngineGroup(..., RoundRobinPolicy())` 只传了一个连接串（`datastore_container.go:93`–`96`），所谓「EngineGroup」在此退化为单引擎；多副本时每个进程各自持有独立连接池与独立的 UUID `serverId`（`reference/ezbookkeeping/pkg/uuid/internal_generator.go:18`–`19`、`:135`），因此 ID 不会冲突——这是分布式友好的一处设计。

---

## 9. 设计评价

### 9.1 优点

1. **金额用 int64 定点整数，跨库零歧义**。`BIGINT` + ×100 让 SQLite/MySQL/PG 的扫描结果完全一致（`reference/ezbookkeeping/pkg/utils/converter.go:189`），配合 `updateAccountBalance` 的上下界条件（`transactions.go:2885`–`2891`）避免溢出，比 `DECIMAL` 省心得多。
2. **ID 应用侧生成，彻底摆脱自增方言**。63-bit 结构里带 `serverId`（`reference/ezbookkeeping/pkg/uuid/internal_generator.go:132`–`139`），天然支持多实例写入与数据合并，也不需要 `Sync2` 处理序列。
3. **索引围绕「用户 + 删除标记 + 时间」统一设计**。几乎所有业务表的第一段索引都是 `(uid, deleted, ...)`，与「先按用户隔离、再排除软删」的查询范式严丝合缝（`account.go:78`–`84`、`transaction.go:129`–`134`）。列表查询因此能整段走索引且免排序（`accounts.go:53`）。
4. **`transaction_time` 一列四用**（时间、排序、唯一约束、分页游标），把「按时间翻页」做成了 O(1) 的键集分页，而不是 `OFFSET`（`transactions.go:54`–`71` 的 `maxTransactionTime` 递减循环）。
5. **软删除用 `bool` + `deleted_unix_time` 双列**，查询条件简单（`deleted=?` 可索引、可前置），比 `deleted_at IS NULL` 更容易被 B-tree 有效利用。
6. **`user_custom_exchange_rate` 的「时间戳入主键」版本化软删除**是很巧妙的低成本历史表方案（`exchange_rate.go:13`–`15`）：既能保留历史，又能让「当前值」以 `deleted_unix_time=0` 唯一命中。
7. **方言差异被压缩到一个包**。业务层完全不知道 PG/MySQL/SQLite 的区别，PG 专属的 savepoint 也被封装在 `XOrmDatabase` 里（`database.go:71`–`89`）。
8. **定时模板的扫描索引与用户索引分离**：`(deleted, template_type, scheduled_frequency_type, ...)` 专供全局 cron，避免为每个用户单独扫（`transaction_template.go:45`–`55`）。

### 9.2 风险与缺陷

1. **`user` 的软删除与唯一索引冲突**。`UNIQUE(username)`/`UNIQUE(email)` 不含 `deleted`（`user.go:92`–`93`），而 `DeleteUser` 是软删（`users.go:649`–`673`），重名注册会在 `INSERT` 阶段以数据库错误失败（`users.go:227`–`230`）。这是功能性 bug 级缺陷。
2. **`transaction` 的唯一约束把软删行也算进去**（`transaction.go:129`、`:134`），导致插入路径必须「失败→回滚→重查→重试」（`transactions.go:2716`–`2758`）。逻辑正确但把并发冲突变成了常规控制流，高并发下重试成本与秒内 1000 笔上限（`:2744`–`2746`）都会成为瓶颈。
3. **余额是物化列且无重算工具**。`account.balance` 由增量 `UPDATE` 维护（`transactions.go:2893`），代码中不存在全量重算逻辑；一旦某次写入部分成功（例如跨库/跨表非原子操作），余额会永久漂移且无法自愈。
4. **零外键 + 应用层级联**。删除路径依赖手写 `UPDATE` 序列（`transactions.go:1946`–`1979`、`accounts.go:756`–`784`），漏写即产生悬挂行；`transaction_tag_index` 这类「三处冗余」表尤其容易与主表不同步（`transaction_tag_index.go:8`）。
5. **`transaction` 没有 `related_account_id` 索引**。转账目标账户的筛选（`transactions.go:3026`、`:1835`）只能靠 `type` 索引回表过滤，大用户下明显劣化。
6. **`IDX_token_record_expired_time` 名不副实**。名字暗示单列过期索引，实际前导列是 `uid`（`token_record.go:11`、`:18`），cron 的 `WHERE expired_unix_time<=?`（`tokens.go:375`）用不上它，退化为全表扫描。
7. **索引名 `IDX_transaction_uid_deleted_time_longitude_latitude` 不含 `transaction_time`**，与命名不符（`transaction.go:130`、`:142`–`:143`）；同时该索引对「附近搜索」几乎没有实际价值。
8. **无迁移文件导致类型变更静默失效**（§7.6）。改 tag 不会改库，升级后可能出现「代码以为 128、库里还是 64」的截断事故。
9. **每次启动执行 18 次 `Sync2`，非原子且默认开启**（`cmd/database.go:48`–`184`、`webserver.go:53`–`60`），多副本同时启动会并发 DDL。
10. **`user_external_auth` 归类错误**：认证表被放进 `UserDataStore`（`cmd/database.go:176`），与同域的 `user`/`two_factor` 分属不同 store，一旦真的按 store 分库，跨库事务将无法保证。
11. **反范式字段缺乏约束**：`transaction_template.tag_ids` 是 CSV 字符串（`transaction_template.go:58`），标签删除后模板里留悬空 ID，只能靠运行时过滤。
12. **`MEDIUMBLOB` 存整块 JSON**（`explorer.go:12`、`import_preset.go:5`）让扩展性极好但完全放弃可查询性，长期看是「把 schema 问题推迟到应用层」。

### 9.3 值得借鉴

1. **「结构即代码」+ 启动同步**适合早期产品：没有迁移文件负担，加字段只改一处，能极快迭代。where_my_money 在 0→1 阶段可以采用「代码定义 schema」的思路，但要配版本号表（见 §10）。
2. **金额一律 int64 最小单位**，且把「解析/格式化/边界校验」收敛到 `pkg/utils/converter.go` 一处（`converter.go:105`–`217`）——单一真源，避免各 Service 各自 `float64` 一把。
3. **多租户统一前缀 `(uid, deleted, ...)`** 的索引范式，可以直接照搬到「多账本」场景（把 `uid` 换成 `book_id`）。
4. **`transaction_time` 作为键集分页游标**的设计（`transactions.go:54`–`71`），比 `OFFSET` 稳定，适合移动端无限滚动。
5. **`ToDB`/`FromDB` 自定义列序列化**（`account.go:261`–`268`）是把 JSON 扩展字段内聚到模型层的好写法，xorm/Drift 都有等价机制。
6. **方言差异集中在一个包**：`datastore/` 只有 5 个文件、719 行就吃下三种数据库，业务层零分支，这个边界划得很干净。
7. **`user_custom_exchange_rate` 的版本化主键**可用于任何「需要保留历史 + 只查当前」的配置表（如预算、目标）。
8. **定时任务的全局扫描索引与用户查询索引分开**（`transaction_template.go:44`–`55`），避免为了 cron 把 `uid` 放到索引首列。

### 9.4 不建议照搬

1. **不要照搬「软删除 + 无版本迁移 + 唯一索引不含删除标记」这个组合**。三者叠加正是 `user` 表那个 bug 的根因（§9.2 第 1 条）。
2. **不要照搬单表 7 个索引**。`transaction` 的索引数量是「按查询逐个加」的结果，写放大明显；移动端本地库写入更敏感，应合并为 3–4 个。
3. **不要照搬 `transaction_time` 的 `秒×1000+序号` 编码**。它不可读、不可直接用日期函数、且有「一秒 1000 笔」硬上限；用「毫秒时间戳 + 自增/ULID 次序」能达到同样效果且更好排查。
4. **不要照搬「余额物化列 + 无重算」**。要么有后台重算任务，要么用视图/汇总表按需计算。
5. **不要照搬「转账存两行」**。两行方案让「一笔转账」在列表、统计、删除、编辑四处都要特殊处理（`transactions.go:1955`–`1963`、`:3026`），移动端更简单的方案是单行 + `from/to` 双列 + `group_id`。
6. **不要照搬用 `MEDIUMBLOB` 存配置 JSON**。SQLite 上无优势，Flutter 端应优先 `TEXT` + `json_extract`，或拆 key-value 表。
7. **不要照搬默认 `max_open_conn=0` 去跑 SQLite**（§7.3），那是 `SQLITE_BUSY` 的温床。
8. **不要照搬「每次启动 18 次 Sync2」**。启动即 DDL 在多副本、灰度发布场景下不可控。

---

## 10. 对 where_my_money 的落地建议

> 前提假设：where_my_money 是 Flutter 单机记账 App（`lib/` 目前只有 `main.dart`），本地库大概率为 SQLite（sqflite/drift）。以下建议按「先立骨架、再谈优化」排序，每条都落到底层表/字段。

1. **先定「多账本」维度，而不是照抄 `uid`。**
   在**所有**业务表加 `book_id INTEGER NOT NULL`（本地默认 1），并把索引统一做成 `(book_id, deleted_at, occurred_at)`。理由：ezBookkeeping 靠 `uid` 做隔离（`account.go:78`、`transaction.go:129`），移动端将来支持「家庭共享/多套账」时，`uid` 语义不成立，而 `book_id` 可以平滑扩展成同步维度。**不要**在本地库引入 `uid` 再改，代价是全部索引重写。

2. **金额用 `amount_minor INTEGER NOT NULL` + `currency TEXT NOT NULL`，并把汇率快照进交易表。**
   - 金额：整数最小单位（分），`CHECK (amount_minor BETWEEN -999999999999999 AND 999999999999999)`（SQLite 支持 `CHECK`，比 ezBookkeeping 只在 Go 里校验更稳，`validators/transaction_amount.go:14`）。
   - 币种：ezBookkeeping 把币种放在账户上、交易不存（`transaction.go:127`–`149`），历史统计会随汇率漂移（§7.1）。建议 `transaction` 直接带 `currency TEXT NOT NULL`、`fx_rate_micros INTEGER`（汇率×1e6）、`base_amount_minor INTEGER`，一次写入固化历史口径。

3. **软删除用 `deleted_at INTEGER NULL` + 部分唯一索引，避开 ezBookkeeping 的坑。**
   - 用 `deleted_at IS NULL` 表示存活，配合 SQLite 部分索引：`CREATE UNIQUE INDEX ux_user_name ON user(name) WHERE deleted_at IS NULL`。
   - 这样「软删后可重建同名」且「存活行唯一」同时成立，正好修掉 `user` 表那个 bug（§9.2 第 1 条）；也避免 `transaction` 的「插入失败再重试」（`transactions.go:2716`–`2758`）。

4. **交易时间用「毫秒时间戳 + 次序」，不要 `秒×1000+序号`。**
   `occurred_at INTEGER NOT NULL`（Unix 毫秒）+ `seq INTEGER NOT NULL DEFAULT 0`，唯一键 `UNIQUE(book_id, occurred_at, seq)`；翻页游标用 `(occurred_at, seq) < (?, ?)`。ezBookkeeping 的 `transaction_time/1000` 取秒（`datetimes.go:530`）意味着每次查询都要做除法、无法直接用日期函数，排查成本高。

5. **转账用单行建模，不要两行。**
   `transaction` 表加 `transfer_group_id INTEGER NULL`、`to_account_id INTEGER NULL`、`to_amount_minor INTEGER NULL`，`type` 增加 `transfer`。比对：ezBookkeeping 用 `related_id` 互指两行（`transaction.go:137`–`139`），编辑/删除/统计每处都要判 `TRANSFER_OUT/IN`（`transactions.go:1955`–`1963`）。单行方案少一半行数、少一半索引维护。

6. **标签用真正的关联表，禁止 CSV。**
   `tag(id, book_id, group_id, name, sort_order, deleted_at)` + `transaction_tag(transaction_id, tag_id, PRIMARY KEY(transaction_id, tag_id))`，并建 `INDEX(book_id, tag_id)`、`INDEX(transaction_id)`。ezBookkeeping 的 `transaction_tag_index` 冗余了 `transaction_time`（`transaction_tag_index.go:8`），换来「按时间+标签」的子查询，但引入了三处同步点；本地库数据量小，用干净的两表 + 两个索引即可，等有性能问题再考虑冗余。

7. **从第一版就上版本化迁移，别用 `onCreate/onUpgrade` 之外的隐式同步。**
   - drift 用 `schemaVersion` + 显式 `MigrationStrategy`，每次改表写一段 `fromNToN+1`，并保留 `exportSchema` 生成的 schema JSON 做回归测试。
   - 反例就是 ezBookkeeping 的 `Sync2`：只能加列、改类型静默失效（§7.6）。语义上等价于「只有 up、没有 down、且 up 不保证执行」。

8. **索引只建 4 个，按真实查询验证。**
   首批建议：
   - `transaction(book_id, deleted_at, occurred_at DESC)` —— 流水列表/统计；
   - `transaction(book_id, deleted_at, category_id, occurred_at)` —— 分类统计；
   - `transaction(book_id, deleted_at, account_id, occurred_at)` —— 账户流水；
   - `transaction_tag(book_id, tag_id, transaction_id)` —— 标签筛选。
   对比 ezBookkeeping 的 7 个索引（`transaction.go:129`–`143`），先少后加，并用 `EXPLAIN QUERY PLAN` 确认每个索引都被真实查询命中，避免「建了不用」和「用了不建」。

---

## 附录 A 证据索引

按文件汇总本文引用的关键位置（行号为本次只读快照的实际行号）。

**`cmd/`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/cmd/database.go:13`–`23` | `database update` 子命令定义 |
| `reference/ezbookkeeping/cmd/database.go:25`–`43` | 手动升级入口，调用 `updateAllDatabaseTablesStructure` |
| `reference/ezbookkeeping/cmd/database.go:45`–`192` | 18 次 `SyncStructs`，含每张表的 store 归属 |
| `reference/ezbookkeeping/cmd/webserver.go:53`–`60` | 启动时按 `auto_update_database` 自动同步结构 |
| `reference/ezbookkeeping/cmd/initializer.go:16`–`76` | 配置加载 → `datastore.InitializeDataStore` |

**`pkg/datastore/`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/pkg/datastore/datastore_container.go:21`–`25` | `DataStoreContainer` 三个 store 字段 |
| `reference/ezbookkeeping/pkg/datastore/datastore_container.go:33`–`61` | 三个 store 共享同一个 `*XOrmDatabase` |
| `reference/ezbookkeeping/pkg/datastore/datastore_container.go:63`–`110` | 连接串分派、EngineGroup、连接池参数 |
| `reference/ezbookkeeping/pkg/datastore/datastore_container.go:119`–`148` | 三套连接串模板（MySQL/PG/SQLite） |
| `reference/ezbookkeeping/pkg/datastore/datastore.go:23`–`26` | `Choose(key)` 恒返回 `databases[0]`（分片未启用） |
| `reference/ezbookkeeping/pkg/datastore/datastore.go:39`–`51` | `SyncStructs` 遍历所有 shard |
| `reference/ezbookkeeping/pkg/datastore/database.go:42`–`69` | `DoTransaction` 事务边界 |
| `reference/ezbookkeeping/pkg/datastore/database.go:71`–`89` | savepoint 仅 PG 生效 |
| `reference/ezbookkeeping/pkg/datastore/database.go:91`–`93` | `Sync2` 调用点 |
| `reference/ezbookkeeping/pkg/datastore/database_session.go:75`–`196` | xorm Session 的最小封装 |
| `reference/ezbookkeeping/pkg/datastore/query_context.go:34`–`40` | 查询日志携带 requestId |

**`pkg/models/`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/pkg/models/user.go:90`–`128` | `user` 全字段 |
| `reference/ezbookkeeping/pkg/models/user.go:92`–`93` | username/email 列级 UNIQUE |
| `reference/ezbookkeeping/pkg/models/user.go:15`–`25` | `TransactionEditScope` 枚举 |
| `reference/ezbookkeeping/pkg/models/user.go:58`–`64` | `AmountColorType` 枚举 |
| `reference/ezbookkeeping/pkg/models/account.go:18`–`26` | `AccountCategory` 1–9 |
| `reference/ezbookkeeping/pkg/models/account.go:68`–`69` | `AccountType` 1–2 |
| `reference/ezbookkeeping/pkg/models/account.go:76`–`96` | `account` 全字段 |
| `reference/ezbookkeeping/pkg/models/account.go:78`–`84` | account 复合索引 4 列 |
| `reference/ezbookkeeping/pkg/models/account.go:91` | `extend` BLOB |
| `reference/ezbookkeeping/pkg/models/account.go:99`–`103` | `AccountExtend` JSON 结构 |
| `reference/ezbookkeeping/pkg/models/account.go:261`–`268` | `FromDB`/`ToDB` 序列化 |
| `reference/ezbookkeeping/pkg/models/transaction.go:14`–`15` | 金额上下限常量 |
| `reference/ezbookkeeping/pkg/models/transaction.go:24`–`27` | `TransactionType` 4 值 |
| `reference/ezbookkeeping/pkg/models/transaction.go:59`–`63` | `TransactionDbType` 5 值 |
| `reference/ezbookkeeping/pkg/models/transaction.go:127`–`149` | `transaction` 全字段，无 currency 列 |
| `reference/ezbookkeeping/pkg/models/transaction.go:129`–`143` | 6 个普通索引 + 1 个唯一索引的 tag |
| `reference/ezbookkeeping/pkg/models/transaction_category.go:19`–`35` | `transaction_category` 全字段与索引 |
| `reference/ezbookkeeping/pkg/models/transaction_tag.go:4`–`15` | `transaction_tag` 全字段与索引 |
| `reference/ezbookkeeping/pkg/models/transaction_tag_group.go:4`–`13` | `transaction_tag_group` 全字段，无类型列 |
| `reference/ezbookkeeping/pkg/models/transaction_tag_index.go:6`–`10` | 三索引分组与冗余 `transaction_time` |
| `reference/ezbookkeeping/pkg/models/transaction_template.go:42`–`69` | `transaction_template` 26 字段 |
| `reference/ezbookkeeping/pkg/models/transaction_template.go:44`–`55` | 模板两条索引（含无 uid 的全局索引） |
| `reference/ezbookkeeping/pkg/models/transaction_template.go:58` | `tag_ids` CSV 列 |
| `reference/ezbookkeeping/pkg/models/transaction_template.go:181`–`192` | CSV → `[]int64` 解析 |
| `reference/ezbookkeeping/pkg/models/transaction_template.go:195`–`203` | 定时状态为计算值 |
| `reference/ezbookkeeping/pkg/models/transaction_picture_info.go:11`–`21` | 图片元数据表与 `transaction_id=0` 约定 |
| `reference/ezbookkeeping/pkg/models/token_record.go:9`–`20` | `token_record` 9 列、复合 PK、无软删列 |
| `reference/ezbookkeeping/pkg/models/token_record.go:11`–`18` | 两条索引（第二条名不副实） |
| `reference/ezbookkeeping/pkg/models/two_factor.go:4`–`8` | 2FA 仅存 secret，无类型列 |
| `reference/ezbookkeeping/pkg/models/two_factor_recovery_code.go:4`–`10` | 恢复码复合 PK + `used` |
| `reference/ezbookkeeping/pkg/models/user_external_auth.go:6`–`12` | 两个全局唯一键 |
| `reference/ezbookkeeping/pkg/models/exchange_rate.go:9` | 汇率放大因子 1e8 |
| `reference/ezbookkeeping/pkg/models/exchange_rate.go:12`–`19` | 汇率表复合 PK（版本化软删除） |
| `reference/ezbookkeeping/pkg/models/explorer.go:6`–`17` | `insights_explorer` 与 `MEDIUMBLOB` |
| `reference/ezbookkeeping/pkg/models/import_preset.go:5`、`:8`–`18` | 预设表与 16MB 上限 |
| `reference/ezbookkeeping/pkg/models/user_app_cloud_setting.go:84`–`89` | 云设置表 3 列 |
| `reference/ezbookkeeping/pkg/models/user_custom_icon.go:11`–`19` | 自定义图标元数据表 |
| `reference/ezbookkeeping/pkg/models/data_management.go:31`–`41` | 导出为查询参数，无备份表 |
| `reference/ezbookkeeping/pkg/models/imported_transaction.go:6`–`15` | 导入 DTO 不建表 |

**`pkg/services/`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/pkg/services/base.go:30`–`62` | `UserDB/TokenDB/UserDataDB` 访问入口 |
| `reference/ezbookkeeping/pkg/services/base.go:171`–`181` | 图片/图标存储路径规则（文件不入库） |
| `reference/ezbookkeeping/pkg/services/users.go:205`–`230` | 盐、UID 生成、INSERT |
| `reference/ezbookkeeping/pkg/services/users.go:533`–`569` | `feature_restriction` 位运算更新 |
| `reference/ezbookkeeping/pkg/services/users.go:649`–`673` | `DeleteUser` 为软删除 |
| `reference/ezbookkeeping/pkg/services/users.go:676`–`698` | 重名检查只看未删除行（与唯一索引冲突） |
| `reference/ezbookkeeping/pkg/services/accounts.go:47`–`57` | 账户列表查询与排序 |
| `reference/ezbookkeeping/pkg/services/accounts.go:300`–`363` | 建账户 + 初始交易 + savepoint 重试 |
| `reference/ezbookkeeping/pkg/services/accounts.go:673`–`788` | 删账户：引用检查 + 级联软删 + 余额清零 |
| `reference/ezbookkeeping/pkg/services/transactions.go:2049`–`2105` | 清空全部数据（四表软删） |
| `reference/ezbookkeeping/pkg/services/transactions.go:2361`–`2380` | 统计分页取列后在 Go 聚合 |
| `reference/ezbookkeeping/pkg/services/transactions.go:2716`–`2758` | 唯一冲突 → savepoint 回滚 → 序号 +1 重试 |
| `reference/ezbookkeeping/pkg/services/transactions.go:2878`–`2900` | 余额原子加减 + 溢出保护 |
| `reference/ezbookkeeping/pkg/services/transactions.go:2986`–`3144` | 交易查询条件统一构造（uid+deleted 前缀） |
| `reference/ezbookkeeping/pkg/services/transactions.go:3146`–`3194` | 标签筛选子查询与 `NOT IN` 反连接 |
| `reference/ezbookkeeping/pkg/services/transactions.go:784`–`797` | 定时模板全局扫描 |
| `reference/ezbookkeeping/pkg/services/transaction_tags.go:466`–`472` | 标签重名仅应用层校验 |
| `reference/ezbookkeeping/pkg/services/transaction_tags.go:475`–`492` | 冗余 `transaction_time` 的同步入口 |
| `reference/ezbookkeeping/pkg/services/user_custom_exchange_rates.go:33`、`:48`–`97` | 汇率「当前值」查询与版本化写入 |
| `reference/ezbookkeeping/pkg/services/tokens.go:283`–`308` | 按复合 PK 精确删除令牌 |
| `reference/ezbookkeeping/pkg/services/tokens.go:373`–`388` | 过期令牌清理（跨 shard） |
| `reference/ezbookkeeping/pkg/services/user_external_auths.go:113` | 解绑为物理删除 |

**`pkg/utils`、`pkg/uuid`、`pkg/settings`、`conf`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/pkg/utils/converter.go:105`–`108` | `FormatAmount` |
| `reference/ezbookkeeping/pkg/utils/converter.go:116`–`190` | `ParseAmount`（×100、最多 2 位小数、溢出保护） |
| `reference/ezbookkeeping/pkg/utils/datetimes.go:517`–`530` | 交易时间 `×1000` / `÷1000` |
| `reference/ezbookkeeping/pkg/uuid/internal_generator.go:12`–`25` | ID 位宽定义 |
| `reference/ezbookkeeping/pkg/uuid/internal_generator.go:63`–`110` | 每秒最多 524,287 个 ID/类型 |
| `reference/ezbookkeeping/pkg/uuid/internal_generator.go:132`–`139` | 时间+类型+serverId+序列拼接 |
| `reference/ezbookkeeping/pkg/settings/setting.go:60`–`62` | 三种数据库类型常量 |
| `reference/ezbookkeeping/pkg/settings/setting.go:221`–`236` | `DatabaseConfig` 字段 |
| `reference/ezbookkeeping/pkg/settings/setting.go:769`–`804` | 数据库配置项解析（含默认值） |
| `reference/ezbookkeeping/conf/ezbookkeeping.ini:47`–`76` | `[database]` 全部配置项 |
| `reference/ezbookkeeping/pkg/core/token_claims.go:28`–`36` | `TokenType` 1–8 |
| `reference/ezbookkeeping/pkg/core/icon.go:11`–`12` | `IconType` 0–1 |
| `reference/ezbookkeeping/pkg/core/user_external_auth_type.go:9`–`12` | 四个 OAuth2 provider |
| `reference/ezbookkeeping/pkg/validators/transaction_amount.go:14` | 金额范围校验 |
| `reference/ezbookkeeping/pkg/cron/cron_jobs.go:12`–`25` | 两个与库相关的定时任务 |
| `reference/ezbookkeeping/src/stores/exchangeRates.ts:52`–`91` | 前端持有汇率并做换算（DB 无快照） |

**`go.mod` / `package.json`**

| 位置 | 证明内容 |
|---|---|
| `reference/ezbookkeeping/go.mod:3` | Go 1.27.4 |
| `reference/ezbookkeeping/go.mod:19`–`23` | gin / 三个数据库驱动 |
| `reference/ezbookkeeping/go.mod:38`–`39` | builder / xorm 版本 |
| `reference/ezbookkeeping/package.json:3`、`:46`、`:72`–`73` | 版本号与前端栈 |


