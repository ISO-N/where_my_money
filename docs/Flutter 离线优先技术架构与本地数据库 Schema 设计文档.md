# Flutter 离线优先技术架构与本地数据库 Schema 设计文档

版本：设计稿 v1.1（Schema v2 / P1-5A）；日期：2026-12-19；项目：`where_my_money`；首发平台：Android。

本文定义新项目的实现目标，当前仓库仍是 Flutter 起始工程，以下目录、表、接口和验收用例不代表已经实现。依据为仓库中的《开源参考项目功能矩阵-ezBookkeeping.md》第 3、5、6、7 节。用户提及的“(2)”后缀文件在当前工作区未找到，使用这份包含所需章节的文件；后续如出现另一版本，应先核对差异。

参考矩阵中的双行转账、服务器 ID、秒内时间槽、服务端登录和 cron 不直接沿用。本项目采用 Flutter + Riverpod + Drift/SQLite + go_router：一笔转账一行、本地独立生成 UUIDv7、金额固定 ×100、本地提交后更新界面。

## 1. P0 范围、关键决策与不变量

### 1.1 P0 的 12 项闭环与交付映射

| 矩阵编号 | P0 交付 | 主要落点 | 里程碑 |
| --- | --- | --- | --- |
| 01-01 | 固定首页：资产、负债、净资产、本月收支与结余、近期账单、记账入口 | 首页、统计查询 | M3 |
| 02-01 | 收入、支出、单行转账、期初余额的新增/修改/删除 | 交易领域服务、本地事务 | M2 |
| 02-02 | 日期分组列表、分页、详情、月合计 | 账单页、查询仓库 | M2 |
| 02-03 | 日期、类型、账户、分类、原币金额、备注组合筛选 | 统一查询条件 | M2 |
| 03-01 | 独立叶子账户、币种、名称、内置图标、隐藏、排序 | 账户页、accounts | M1 |
| 03-02 | 期初余额、可重建余额投影、资产/负债符号、总额 | opening 交易、余额投影 | M2/M3 |
| 04-01 | 收入/支出/转账两级分类、内置预设、维护与引用校验 | 分类页、transaction_categories | M1 |
| 06-01 | 日期/账户范围下的分类和账户收支、排行、占比、下钻 | 统计页、统一统计服务 | M3 |
| 07-05 | CSV 导出；另补完整本地备份和空库恢复 | 数据管理页、备份服务 | M4 |
| 08-01 | 原币账户、双原币金额转账、默认展示币种、缺汇率降级 | Money、估值服务 | M2/M3 |
| 11-01 | 中文首发、账本时区、日期/金额格式、每周起始日 | 本地设置、日期边界服务 | M1/M3 |
| 11-02 | 金额显隐、文字适配、常用选择、持久化草稿 | 设置页、交易编辑器 | M2/M3 |

手工报价及报价日期是 08-02 前置到 P0 的最小子集，不增加第 13 项。完整备份、迁移、完整性检查属于工程基础补充，不借用 CSV 名义。日历/图库、附件、组合账户、标签、模板、计划、导入、对账、趋势归 P1；自动汇率、可选同步/账号、AI、地图和云调度归 P2。

### 1.2 必须始终成立的约束

1. **SQLite 是运行时唯一事实源。** 交易、账户和设置以 SQLite 为准；Riverpod 只保存查询结果、输入和提交状态。云端、文件、内存缓存均通过本地提交才能影响已入账数据。
2. **一笔逻辑交易一行。** `transactions.kind='transfer'` 同时保存双方账户、币种和金额；不得落成 TransferOut/TransferIn 两笔业务交易。账户流水的两侧由只读视图派生。
3. **事实与投影分离。** 余额以存活交易的贡献和为准，`account_balance_projections` 是本机可重建缓存；账户元数据不保存另一个可编辑余额。
4. **一次业务命令一个本地写事务。** 交易、双方余额、P1 标签关系/计划发生记录一起提交或一起回滚。事务内重新读旧值和引用，不能依赖编辑页打开时的快照。
5. **整数金额。** 每种币种均固定两位存储尺度，`12345` 表示 `123.45`；不用 double/REAL 写金额或汇率。暂不支持第三位小数或按币种变换尺度。
6. **同步基础字段从首版建立。** 所有核心业务表（含关系表、P1 预留表和 v2 新表）均有 `created_at / updated_at / deleted_at / revision`；软删除写墓碑，并推进 `updated_at` 和 `revision`。`import_batches` 整批撤销只把 `status` 改为 `reverted` 并保持 `deleted_at IS NULL`；唯一允许更新墓碑的专用维护操作是 `transaction_attachments.purged_at`，且只能作用于已软删行。
7. **隐藏只影响可见性。** `is_hidden` 与 `include_in_statistics` 独立；首页与统计页复用显式范围，缺汇率始终返回不完整标志。
8. **可带走、可验证。** CSV 可读；完整备份保留全部账务、墓碑、引用和必要设置，空库恢复后重建余额并验证统计。

## 2. 工程目录与分层设计

### 2.1 建议目录

```text
lib/
  main.dart
  app/
    bootstrap.dart                     # 打开/迁移数据库、首启流程
    app.dart                           # ProviderScope、MaterialApp.router
    di/providers.dart                  # 装配 Data 实现与 Domain 接口
    router/app_router.dart             # go_router、启动守卫、路由解析
  core/
    ids/uuid_v7_generator.dart
    money/money_parser.dart            # 十进制文本与 ×100 整数互转
    time/clock.dart                    # 可替换时钟
    time/ledger_calendar.dart          # IANA 时区、当地日期边界
    errors/app_failure.dart
  domain/
    entities/                          # Account、LogicalTransaction、Category
    value_objects/                     # Money、MoneyLegs、ReportScope、Revision
    repositories/                      # 只读查询接口
    ports/                             # LedgerUnitOfWork、写端口、Clock、IdGenerator
    services/
      transaction_service.dart         # 业务校验、旧/新贡献和 CAS 规则
      account_service.dart
      category_service.dart
      balance_projection_service.dart  # 纯贡献计算、全量校验/重建规则
      statistics_service.dart
      valuation_service.dart           # 纯有理数折算、缺报价处理
      backup_service.dart              # 格式契约、校验、空库恢复编排
      schedule_service.dart            # P1：发生键、补记规则
  data/
    local/
      app_database.dart                # 唯一数据库实例、迁移入口
      schema/ledger.drift              # 本文 DDL 的实现来源
      dao/                             # 原始查询、CAS、投影写入
      migrations/                      # 版本化步骤与 schema 快照
    mappers/                           # Drift 行与 Domain 对象映射
    repositories/                      # 查询接口实现
    unit_of_work/drift_ledger_uow.dart  # 唯一业务写入口、写队列、transaction
    backup/                            # JSONL/ZIP、散列、文件读写适配器
    export/csv_exporter.dart
    remote/                            # P2：报价/同步/AI 适配器，P0 不接入
  presentation/
    shared/                            # 金额、账户、错误、范围提示组件
    features/
      onboarding/
      overview/
      transactions/                    # pages、widgets、providers、controllers
      accounts/
      categories/
      statistics/
      exchange_rates/
      settings/
      data_management/
test/
  domain/                              # 贡献、符号、舍入、日期、范围
  data/                                # SQLite 约束、事务、迁移、备份
  presentation/                        # Riverpod 状态与关键组件
integration_test/                      # M1～M4 Android 真机流程
docs/
  开源参考项目功能矩阵-ezBookkeeping.md
  Flutter 离线优先技术架构与本地数据库 Schema 设计文档.md
```

### 2.2 职责和依赖边界

| 层 | 负责 | 允许依赖 | 边界 |
| --- | --- | --- | --- |
| Presentation | 页面、表单、路由、加载/错误/提交状态、金额显隐、筛选输入 | Domain 接口；Riverpod；Flutter | 不直接调用 DAO，不计算最终余额，不在多个 Provider 中分别写转账两侧 |
| Domain | 交易约束、金额贡献、引用删除规则、报表范围、估值口径、用例编排 | 纯 Dart、实体、端口 | 不导入 Drift、Flutter、HTTP 或平台文件 API；明确跨仓库命令需要事务 |
| Data | Drift 表/DAO、端口实现、写事务、CAS、查询和文件适配 | Domain；Drift/SQLite；平台插件 | 负责把 Domain 决策原子落库，SQL 不另定义一套与 Domain 不同的余额算法 |
| App | 生命周期、依赖装配、路由、数据库初始化 | 三层公开接口 | 在这里把 Data 实现注入 Domain 和 Riverpod |

依赖方向：`Presentation → Domain ← Data`；运行时：`Controller → Domain Service → LedgerUnitOfWork(Data) → SQLite`。

```mermaid
flowchart TD
  W[Flutter 页面 / Riverpod Controller] --> S[Domain 业务服务]
  S --> U[Data: LedgerUnitOfWork]
  U --> T[Drift 本地事务]
  T --> F[业务事实表: transactions / accounts / categories]
  T --> P[可重建余额投影]
  F --> Q[本地查询 / 统计 / 估值]
  P --> Q
  Q --> R[Drift watch → Riverpod StreamProvider]
  R --> W
  N[P2 在线报价 / 同步结果] --> S
```

Riverpod 采用 `Provider` 装配依赖，`StreamProvider.family` 订阅 SQLite 查询，`Notifier/AsyncNotifier` 处理筛选和显式提交；Provider 本身具备缓存和依赖失效能力，但本设计不把 Provider 持久化作为账本存储。[S1]

事务外创建的 Drift watch 流在事务完成后才发布变更，因此交易与双方余额应作为一个事务写入；首页多项指标还应由一次一致查询/读快照生成一个 `OverviewSnapshot`，避免拼接独立流的不同版本。[S2]

### 2.3 本地事务与余额投影的边界

- `LedgerUnitOfWork.run` 在一个共享写队列中执行 `db.transaction`；所有业务写入、后台写入、报价写入、恢复提交和重建都经过同一队列。队列必须覆盖整个事务的 Future，而非只串行单条 SQL。
- Domain 在该回调内用事务端口重新读旧交易、账户、分类和相关引用，计算贡献；Data 实现所有 CAS、INSERT/UPDATE 和投影写入。禁止先提交交易、再异步补余额。
- `BalanceProjector` 为事务内部协作者，不能被页面直接调用。UI 不提供“手动编辑投影余额”；修改期初余额也要改 `opening` 交易。
- 业务写事务内不做网络、ZIP、文件选择、图片压缩或用户交互；必须 `await` 所有数据库调用。[S2]
- 数据库在 Drift 后台 isolate 上运行，共享同一个逻辑数据库连接；P0 不让独立后台进程另开一个不受队列管理的写连接。独立 Drift 实例的 watch 不会自动互相同步。[S3]
- 完整备份使用独占维护任务中的只读快照；其文件 IO 与普通业务写事务分离，详见第 7 节。

## 3. 全局数据约定

### 3.1 ID、时间、修订和删除

| 项 | 本项目约定 |
| --- | --- |
| ID | 独立业务实体、关系行均使用小写规范 UUIDv7 `TEXT(36)`；投影主键复用账户 ID。由客户端注入的生成器产生，不用自增和设备号拼接。UUIDv7 的时间部分来自 Unix 毫秒，但不承担业务发生时间和冲突裁决。[S4] |
| SQL ID 校验 | DDL 检查长度、版本位和 variant；完整十六进制、连字符位置、小写规范由统一 `UuidV7` 值对象及备份导入校验器检查 |
| 时间 | 所有 `*_at` 均为 UTC Unix 毫秒 `INTEGER`，`scheduled_local_date` 等明确例外使用当地日期文本；Drift 映射成整数再转换，不使用其默认秒级 dateTime 映射。[S5] |
| 业务时间 | `occurred_at` 与 `created_at` 分离；列表稳定排序 `(occurred_at DESC, id DESC)`，不创建时间唯一约束，不分配秒内槽 |
| 时区 | 设置保存 IANA 名称；交易保存发生时偏移分钟作解释。P0 统计统一按账本时区，不提供固定偏移/账本时区混合模式 |
| 新建 | `created_at=updated_at=nowMs`，`deleted_at=NULL`，`revision=1` |
| 修改 | `revision=old+1`；`updated_at=max(clock.nowMs, old.updated_at+1)`；`created_at`、ID 不变 |
| 软删除 | 同一次写入设置 `deleted_at=updated_at=nextWriteMs`，`revision=old+1`；关联墓碑在同一事务生成 |
| 多行命令 | 取 `nextWriteMs=max(nowMs, 所有待修改业务行的 updated_at+1)` 作为本次共同时间；毫秒/修订溢出时报错 |
| CAS | 更新条件含 `id、revision=expected、deleted_at IS NULL`；影响行数不为 1 时整笔回滚 |
| 删除保留 | P0 不物理删除业务行、不自动回收墓碑、不提供回收站；备份包含墓碑 |
| 读取 | 默认只查 `deleted_at IS NULL`；导出完整备份、引用审计和诊断显式读取全部行 |

P0 单账本、单本机所有者，一份 SQLite 文件一个数据空间，无云用户 ID 依赖。账本 UUID 保存在 `app_settings` 的 `ledger.identity` 中并写入备份 manifest；P2 账号绑定另建本地系统表，不用登录账号覆盖业务主键。

### 3.2 金额与计算精度

- SQLite 金额落库为有符号 int64，投影余额范围 `[-9223372036854775808, 9223372036854775807]`。
- 单笔金额限制 `[-999999999999999, 999999999999999]`；转账双方限制 `[0, 999999999999999]`，同币种必须相等；期初、普通收支允许零与负值。
- 输入 `12.34 → 1234`，`-12.34 → -1234`；超过两位小数直接报错，不静默截断。必须从十进制字符串解析，不能 `double.parse(text)*100`。
- 贡献计算、差额合并、乘除、统计累加和全量重算均使用 Dart `BigInt`。写回单个余额前验证 int64 范围，再转换绑定整数；统计合计可以保持 BigInt，不能为了展示强行塞回 int64。
- 禁止依靠 `balance + delta` 的原生 SQL 运算自动发现溢出：SQLite 的整数算术可能在溢出后改用浮点，`SUM(INTEGER)` 也可能中途溢出；不使用 `TOTAL()` 绕过金额精度问题。[S6][S7]
- JSON/JSONL 中金额、汇率分子分母、修订号采用十进制字符串，避免未来 Web/服务端 JSON 数字精度损失。

### 3.3 SQLite/Drift 基线

采用 SQLite `STRICT` 表，最低引擎能力为 SQLite 3.37.0；Android 打包并验收实际使用的 SQLite 引擎，不假定系统版本。`STRICT` 支持 `INTEGER/TEXT/...`，不接受自造 `UUID`、`DATETIME` 或 `INT64` 类型名。[S8]

建议以 `.drift` 为表结构单一实现来源，使用下列标准 SQLite DDL 和生成查询；Drift 支持 SQL 表定义。[S9] 本文 SQL 的 `INTEGER` 在 Android 对应 Dart int；领域中间运算转 BigInt。未来 Web 支持另验证映射和精确传输，不能直接把 STRICT 表字段改成 SQL `INT64`。[S5][S8]

每个实际连接在事务外开启 `PRAGMA foreign_keys=ON`；外键只保证物理存在，不保证引用对象未软删除。[S10] 数据库初始化还设置 WAL、`synchronous=FULL` 与合理 busy timeout；迁移前后检查实际 PRAGMA 值。

```sql
-- 连接初始化，不能嵌在业务 transaction 回调中。
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;
PRAGMA synchronous = FULL;
PRAGMA busy_timeout = 5000;
```

## 4. SQLite / Drift Schema

### 4.1 表总览及公共约束

| 表 | 阶段 | 定位 |
| --- | --- | --- |
| accounts | P0；字段预留 P1 | 账户元数据，P0 只有独立叶子账户 |
| transaction_categories | P0 | 两级、三种业务分类树 |
| exchange_rates | P0 手工；P2 在线 | 有日期/来源的有理数报价历史 |
| app_settings | P0 | 本地设置、账本身份、草稿 |
| transactions | P0 | 唯一账务事实；opening/income/expense/transfer |
| account_balance_projections | P0 | 余额派生数据；不独立同步 |
| tags / transaction_tags | P1 预留 | 标签及交易多对多关系 |
| templates / template_tags | P1 预留 | 普通/计划模板及标签关系 |
| scheduled_occurrences | P1 预留 | 逐次发生身份、执行状态、防重记录 |
| account_postings（VIEW） | P0 | 从单行交易派生账户视角的金额贡献 |
| import_presets | v2 / P1-5A | 可复用、纯声明式的导入配置；无业务外键，不阻塞账户/分类删除 |
| import_batches | v2 / P1-5A | 成功提交或撤销的导入批次摘要、来源文件散列与计数 |
| transaction_import_links | v2 / P1-5A | 来源身份到本地交易的多对多/拆分/合并链接与去重身份 |
| transaction_attachments | v2 / P1-5A | 交易图片元数据、内容寻址散列与 blob 生命周期 |

下列 DDL 按出现顺序可在新库建立；P1 预留表在 v1 一并建立空表，P0 不开放操作入口。预留表示数据契约，不表示已实现功能。全部业务表都显式包含四个公共字段和基本时间约束。投影表和 VIEW 是可再生结构，不属于待同步业务事实，无业务 revision/墓碑。

索引中 `WHERE deleted_at IS NULL` 只覆盖存活行；同步墓碑扫描索引不可带该条件。外键统一 `ON DELETE RESTRICT`，不借助物理级联实现软删除。各类状态值存稳定字符串，不依赖 Dart enum 序号。

### 4.2 accounts：账户

`nature` 决定资产/负债归类，余额本身始终使用相同符号：持有资金为正，欠款为负；信用卡欠款 `-50000` 表示欠 `500.00`。容器账户、信用卡补充字段在 P1 才启用。

```sql
CREATE TABLE accounts (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  kind TEXT NOT NULL DEFAULT 'leaf' CHECK (kind IN ('leaf','group')),
  parent_id TEXT REFERENCES accounts(id) ON DELETE RESTRICT,
  account_type TEXT NOT NULL CHECK (account_type IN
    ('cash','bank','credit_card','investment','receivable','payable','other')),
  nature TEXT NOT NULL CHECK (nature IN ('asset','liability')),
  currency_code TEXT CHECK (currency_code IS NULL OR
    (length(currency_code)=3 AND currency_code NOT GLOB '*[^A-Z]*')),
  icon_key TEXT NOT NULL DEFAULT 'wallet',
  color_argb INTEGER NOT NULL DEFAULT 4283215696
    CHECK (color_argb BETWEEN 0 AND 4294967295),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_hidden INTEGER NOT NULL DEFAULT 0 CHECK (is_hidden IN (0,1)),
  include_in_statistics INTEGER NOT NULL DEFAULT 1
    CHECK (include_in_statistics IN (0,1)),
  note TEXT NOT NULL DEFAULT '' CHECK (length(note)<=1000),
  statement_day INTEGER CHECK (statement_day BETWEEN 1 AND 31),
  credit_limit_minor INTEGER CHECK (credit_limit_minor>=0),
  reconciled_until_at INTEGER CHECK (reconciled_until_at>=0),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  UNIQUE (id, currency_code),
  CHECK (parent_id IS NULL OR parent_id<>id),
  CHECK ((kind='leaf' AND currency_code IS NOT NULL) OR
    (kind='group' AND currency_code IS NULL AND parent_id IS NULL))
) STRICT;

CREATE UNIQUE INDEX ux_accounts_live_name
  ON accounts(COALESCE(parent_id,''), name_key) WHERE deleted_at IS NULL;
CREATE INDEX ix_accounts_live_order
  ON accounts(parent_id, sort_order, id) WHERE deleted_at IS NULL;
```

`name_key` 统一用 trim + Unicode NFKC + case folding 生成，恢复时重新验证；账户同父层级存活名称不重复。P0 限定 `kind='leaf' AND parent_id IS NULL`；P1 子账户只能挂顶层 group，且与父级 nature 一致，父级不直接记账。

账户币种一旦被任意交易（含墓碑）或模板引用就不可修改；名称、图标、隐藏可修改。组合币种外键进一步防止账户换币后旧交易被重新解释。`statement_day/credit_limit_minor/reconciled_until_at` 在 P0 留空。

### 4.3 transaction_categories：两级交易分类

```sql
CREATE TABLE transaction_categories (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  kind TEXT NOT NULL CHECK (kind IN ('income','expense','transfer')),
  level INTEGER NOT NULL CHECK (level IN (1,2)),
  parent_id TEXT,
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  icon_key TEXT NOT NULL DEFAULT 'category',
  color_argb INTEGER NOT NULL DEFAULT 4283215696
    CHECK (color_argb BETWEEN 0 AND 4294967295),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_hidden INTEGER NOT NULL DEFAULT 0 CHECK (is_hidden IN (0,1)),
  note TEXT NOT NULL DEFAULT '' CHECK (length(note)<=1000),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  UNIQUE (id, kind),
  FOREIGN KEY (parent_id, kind) REFERENCES transaction_categories(id, kind)
    ON DELETE RESTRICT,
  CHECK ((level=1 AND parent_id IS NULL) OR
    (level=2 AND parent_id IS NOT NULL AND parent_id<>id))
) STRICT;

CREATE UNIQUE INDEX ux_categories_live_name
  ON transaction_categories(kind, COALESCE(parent_id,''), name_key)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_categories_live_tree
  ON transaction_categories(kind, parent_id, sort_order, id)
  WHERE deleted_at IS NULL;
```

业务服务额外检查二级的父级必须是存活一级，不允许环或第三层；普通交易和转账都必须选择类型匹配的二级分类。预设包含三类的默认二级项，在“创建新账本”时生成 UUIDv7 后一次性落库，不在每次启动重建 ID。

### 4.4 exchange_rates：本地报价

一行含义：`1 base_currency = numerator / denominator quote_currency`。例如 CNY→USD 为 `14/100`；反向使用精确倒数。汇率本身不是金额，不套用 ×100。

```sql
CREATE TABLE exchange_rates (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  base_currency TEXT NOT NULL CHECK (length(base_currency)=3
    AND base_currency NOT GLOB '*[^A-Z]*'),
  quote_currency TEXT NOT NULL CHECK (length(quote_currency)=3
    AND quote_currency NOT GLOB '*[^A-Z]*'),
  numerator INTEGER NOT NULL CHECK (numerator>0),
  denominator INTEGER NOT NULL CHECK (denominator>0),
  quoted_at INTEGER NOT NULL CHECK (quoted_at>=0),
  source TEXT NOT NULL CHECK (source IN ('manual','provider')),
  source_ref TEXT,
  note TEXT NOT NULL DEFAULT '' CHECK (length(note)<=1000),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  CHECK (base_currency<>quote_currency)
) STRICT;

CREATE INDEX ix_rates_live_pair_time
  ON exchange_rates(base_currency, quote_currency,
    quoted_at DESC, updated_at DESC, id DESC) WHERE deleted_at IS NULL;
```

P0 只接受 `source='manual'`，输入最多 12 位小数，解析为约分后的正有理数，分子/分母各自通过 int64 上界校验；零、负值、NaN、Infinity 均拒绝。报价可以保留历史行，更新一条已有报价必须增 revision。相同时点用 `updated_at、id` 消除并列；P2 数据源去重及人工覆盖优先级需随在线来源策略补充，不默认让旧人工报价永久压过新报价。

### 4.5 app_settings：必要设置和草稿

```sql
CREATE TABLE app_settings (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  setting_key TEXT NOT NULL CHECK (length(setting_key) BETWEEN 1 AND 128),
  value_json TEXT NOT NULL,
  value_version INTEGER NOT NULL DEFAULT 1 CHECK (value_version>=1),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;

CREATE UNIQUE INDEX ux_settings_live_key ON app_settings(setting_key)
  WHERE deleted_at IS NULL;
```

| setting_key | JSON 值约定 | 默认/规则 |
| --- | --- | --- |
| ledger.identity | `{ledgerId: UUIDv7}` | 创建/恢复时确定，普通设置页不可修改 |
| display.currency | 币种字符串 | CNY；修改只改变估值目标，不改原币金额 |
| ledger.timezone | IANA 时区名字符串 | 首次默认设备时区并持久化，之后不随系统静默变化 |
| locale | 语言代码字符串 | P0 zh-CN |
| format.preferences | 日期格式、小数/分组显示、weekStartsOn | 周起始 1～7（周一～周日） |
| ui.preferences | hideAmounts、themeMode、文字相关偏好 | 字号跟随系统，金额显隐不改数据 |
| overview.layout | `{schemaVersion: 1, cards: [{id, visible}]}` 有序白名单卡片与显隐开关 | 卡片 ID 仅限当前总览模块；无重复、结构严格且至少保留 1 张可见卡片；缺失时运行期回落全部可见的默认布局，非法 JSON/未知 ID 由设置策略与备份恢复校验拒绝 |
| entry.preferences | 最近类型、常用账户/分类 ID | 引用失效时回退选择器 |
| draft.transaction.&lt;uuid&gt; | 完整表单草稿，金额为字符串 | 只保存草稿，不参与余额/统计；成功提交后同事务软删草稿 |
| reports.default_scope | 默认账户范围/分类排除项 | 不以 is_hidden 推导范围 |

JSON 的语法、类型、字段白名单和版本由设置仓库验证，DDL 不依赖可选 JSON 扩展。引用型草稿/最近选择不是已入账引用，不阻塞账户/分类删除；加载时显示失效并要求重新选择。总览布局只保存白名单卡片 ID 与显示开关，不建立业务外键；任何展示偏好 ID 均不会阻塞对应账户、分类或标签的删除或隐藏。它们仍是 SQLite 中的本地状态，备份保留。设备令牌、系统文件 URI 权限和未来解锁密钥不放入此业务设置表。

### 4.6 P1 预留：tags、templates、scheduled_occurrences

先建立以下表，以便后面的交易来源外键直接成立。

```sql
CREATE TABLE tags (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_hidden INTEGER NOT NULL DEFAULT 0 CHECK (is_hidden IN (0,1)),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE UNIQUE INDEX ux_tags_live_name ON tags(name_key)
  WHERE deleted_at IS NULL;

CREATE TABLE templates (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  template_kind TEXT NOT NULL CHECK (template_kind IN ('normal','scheduled')),
  transaction_kind TEXT NOT NULL CHECK
    (transaction_kind IN ('income','expense','transfer')),
  account_id TEXT NOT NULL,
  currency_code TEXT NOT NULL,
  amount_minor INTEGER NOT NULL CHECK
    (amount_minor BETWEEN -999999999999999 AND 999999999999999),
  counter_account_id TEXT,
  counter_currency_code TEXT,
  counter_amount_minor INTEGER,
  category_id TEXT NOT NULL REFERENCES transaction_categories(id)
    ON DELETE RESTRICT,
  note TEXT NOT NULL DEFAULT '' CHECK (length(note)<=1000),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_hidden INTEGER NOT NULL DEFAULT 0 CHECK (is_hidden IN (0,1)),
  schedule_enabled INTEGER NOT NULL DEFAULT 0 CHECK (schedule_enabled IN (0,1)),
  schedule_rule_json TEXT,
  schedule_timezone TEXT,
  starts_at INTEGER CHECK (starts_at>=0),
  ends_at INTEGER CHECK (ends_at>=0),
  rule_version INTEGER NOT NULL DEFAULT 1 CHECK (rule_version>=1),
  scanned_through_local_date TEXT,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  FOREIGN KEY (account_id, currency_code) REFERENCES accounts(id, currency_code)
    ON DELETE RESTRICT,
  FOREIGN KEY (counter_account_id, counter_currency_code)
    REFERENCES accounts(id, currency_code) ON DELETE RESTRICT,
  CHECK ((transaction_kind IN ('income','expense')
      AND counter_account_id IS NULL AND counter_currency_code IS NULL
      AND counter_amount_minor IS NULL) OR
    (transaction_kind='transfer' AND amount_minor>=0
      AND counter_account_id IS NOT NULL AND counter_account_id<>account_id
      AND counter_currency_code IS NOT NULL AND counter_amount_minor IS NOT NULL
      AND counter_amount_minor BETWEEN 0 AND 999999999999999
      AND (currency_code<>counter_currency_code OR amount_minor=counter_amount_minor))),
  CHECK (ends_at IS NULL OR (starts_at IS NOT NULL AND ends_at>=starts_at)),
  CHECK ((template_kind='normal' AND schedule_enabled=0
      AND schedule_rule_json IS NULL AND schedule_timezone IS NULL
      AND starts_at IS NULL AND ends_at IS NULL
      AND scanned_through_local_date IS NULL) OR
    (template_kind='scheduled' AND schedule_rule_json IS NOT NULL
      AND schedule_timezone IS NOT NULL AND starts_at IS NOT NULL))
) STRICT;
CREATE INDEX ix_templates_live_account ON templates(account_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_templates_live_counter ON templates(counter_account_id)
  WHERE deleted_at IS NULL AND counter_account_id IS NOT NULL;
CREATE INDEX ix_templates_live_category ON templates(category_id)
  WHERE deleted_at IS NULL;

CREATE TABLE scheduled_occurrences (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  template_id TEXT NOT NULL REFERENCES templates(id) ON DELETE RESTRICT,
  scheduled_local_date TEXT NOT NULL CHECK (length(scheduled_local_date)=10),
  slot_key TEXT NOT NULL DEFAULT 'main' CHECK (length(slot_key)>0),
  scheduled_at INTEGER NOT NULL CHECK (scheduled_at>=0),
  timezone_name TEXT NOT NULL,
  rule_version INTEGER NOT NULL CHECK (rule_version>=1),
  status TEXT NOT NULL DEFAULT 'pending' CHECK
    (status IN ('pending','applied','skipped','failed','cancelled')),
  attempt_count INTEGER NOT NULL DEFAULT 0 CHECK (attempt_count>=0),
  last_error_code TEXT,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  UNIQUE (template_id, scheduled_local_date, slot_key)
) STRICT;
CREATE INDEX ix_occurrences_due ON scheduled_occurrences(status, scheduled_at)
  WHERE deleted_at IS NULL AND status IN ('pending','failed');
```

`tags` 首期不加标签组，P1 如需分组再迁移新增 group 表/外键；标签名在整个账本存活集合内唯一。模板金额结构复用交易双方金额校验，不能用 JSON/CSV 保存标签 ID；普通模板用于生成待确认草稿，不直接贡献余额。

发生键为 `(template_id, scheduled_local_date, slot_key)`，不含 `rule_version`，唯一性覆盖墓碑。P1 首期每天至多一个 `main` 槽；修改规则或时区不自动为已枚举日期创建新槽。计划枚举、执行状态、失败/跳过和补记规则见第 8 节。

### 4.7 transactions：单行逻辑交易

```sql
CREATE TABLE transactions (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  kind TEXT NOT NULL CHECK (kind IN ('opening','income','expense','transfer')),
  account_id TEXT NOT NULL,
  currency_code TEXT NOT NULL,
  amount_minor INTEGER NOT NULL CHECK
    (amount_minor BETWEEN -999999999999999 AND 999999999999999),
  counter_account_id TEXT,
  counter_currency_code TEXT,
  counter_amount_minor INTEGER,
  category_id TEXT REFERENCES transaction_categories(id) ON DELETE RESTRICT,
  occurred_at INTEGER NOT NULL CHECK (occurred_at>=0),
  utc_offset_minutes INTEGER NOT NULL CHECK
    (utc_offset_minutes BETWEEN -840 AND 840),
  note TEXT NOT NULL DEFAULT '' CHECK (length(note)<=1000),
  hide_amount INTEGER NOT NULL DEFAULT 0 CHECK (hide_amount IN (0,1)),
  scheduled_occurrence_id TEXT REFERENCES scheduled_occurrences(id)
    ON DELETE RESTRICT,
  creation_hash TEXT NOT NULL CHECK (length(creation_hash)=64),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  FOREIGN KEY (account_id, currency_code) REFERENCES accounts(id, currency_code)
    ON DELETE RESTRICT,
  FOREIGN KEY (counter_account_id, counter_currency_code)
    REFERENCES accounts(id, currency_code) ON DELETE RESTRICT,
  CHECK ((kind='opening' AND category_id IS NULL
      AND scheduled_occurrence_id IS NULL) OR
    (kind IN ('income','expense','transfer') AND category_id IS NOT NULL)),
  CHECK ((kind IN ('opening','income','expense')
      AND counter_account_id IS NULL AND counter_currency_code IS NULL
      AND counter_amount_minor IS NULL) OR
    (kind='transfer' AND amount_minor>=0
      AND counter_account_id IS NOT NULL AND counter_account_id<>account_id
      AND counter_currency_code IS NOT NULL AND counter_amount_minor IS NOT NULL
      AND counter_amount_minor BETWEEN 0 AND 999999999999999
      AND (currency_code<>counter_currency_code OR amount_minor=counter_amount_minor)))
) STRICT;

CREATE INDEX ix_tx_live_time ON transactions(occurred_at DESC, id DESC)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_tx_live_account_time
  ON transactions(account_id, occurred_at DESC, id DESC) WHERE deleted_at IS NULL;
CREATE INDEX ix_tx_live_counter_time
  ON transactions(counter_account_id, occurred_at DESC, id DESC)
  WHERE deleted_at IS NULL AND counter_account_id IS NOT NULL;
CREATE INDEX ix_tx_live_category_time
  ON transactions(category_id, occurred_at DESC, id DESC)
  WHERE deleted_at IS NULL AND category_id IS NOT NULL;
CREATE INDEX ix_tx_live_kind_time
  ON transactions(kind, occurred_at DESC, id DESC) WHERE deleted_at IS NULL;
-- 期初基线一旦建立便保留身份；软删除后也不能另建第二个期初。
CREATE UNIQUE INDEX ux_tx_opening_account ON transactions(account_id)
  WHERE kind='opening';
-- 包含软删除行；删除已生成交易不能让同次发生再次入账。
CREATE UNIQUE INDEX ux_tx_occurrence ON transactions(scheduled_occurrence_id)
  WHERE scheduled_occurrence_id IS NOT NULL;
```

| 类型 | account_id / amount_minor | counter_* | 分类 | 余额贡献 |
| --- | --- | --- | --- | --- |
| opening | 账户 / 期初差额，有符号 | 全 NULL | NULL | 主账户 +amount |
| income | 账户 / 收入，有符号 | 全 NULL | income 二级分类 | 主账户 +amount |
| expense | 账户 / 支出，有符号 | 全 NULL | expense 二级分类 | 主账户 −amount |
| transfer | 来源账户 / 来源原币非负金额 | 目标账户、目标币种、目标非负金额 | transfer 二级分类 | 来源 −amount；目标 +counter_amount |

币种快照由组合外键绑定账户币种，转账不查询汇率，不把双方金额比值写成公共报价，不引入 related_id。手续费用额外的 expense 交易，P0 无隐含汇差/手续费自动入账。

`creation_hash` 为首次创建命令规范化内容的 SHA-256，创建后不可修改，用于相同 UUID 重试校验；它不是当前行内容散列。其规范包含类型、账户/币种、金额、分类、发生时间、备注等原始命令字段，不包含自动写入的 created/updated/revision。P1 来源发生键也纳入规范。

### 4.8 P1 关系表

```sql
CREATE TABLE transaction_tags (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE RESTRICT,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE UNIQUE INDEX ux_tx_tags_live_pair
  ON transaction_tags(transaction_id, tag_id) WHERE deleted_at IS NULL;
CREATE INDEX ix_tx_tags_live_tag ON transaction_tags(tag_id, transaction_id)
  WHERE deleted_at IS NULL;

CREATE TABLE template_tags (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  template_id TEXT NOT NULL REFERENCES templates(id) ON DELETE RESTRICT,
  tag_id TEXT NOT NULL REFERENCES tags(id) ON DELETE RESTRICT,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE UNIQUE INDEX ux_template_tags_live_pair
  ON template_tags(template_id, tag_id) WHERE deleted_at IS NULL;
CREATE INDEX ix_template_tags_live_tag ON template_tags(tag_id, template_id)
  WHERE deleted_at IS NULL;
```

关系软删后重新添加生成新的 UUIDv7；P2 要定义关系集合的并发添加/移除策略，当前部分唯一索引不等于跨设备冲突已经解决。

### 4.9 余额投影与账户流水视图

```sql
CREATE TABLE account_balance_projections (
  account_id TEXT NOT NULL PRIMARY KEY REFERENCES accounts(id) ON DELETE RESTRICT,
  balance_minor INTEGER NOT NULL DEFAULT 0,
  calculated_at INTEGER NOT NULL CHECK (calculated_at>=0)
) STRICT;

CREATE VIEW account_postings AS
  SELECT id AS transaction_id, account_id, currency_code, occurred_at, kind,
    CASE kind
      WHEN 'expense' THEN -amount_minor
      WHEN 'transfer' THEN -amount_minor
      ELSE amount_minor
    END AS delta_minor,
    'primary' AS leg
  FROM transactions WHERE deleted_at IS NULL
  UNION ALL
  SELECT id AS transaction_id, counter_account_id AS account_id,
    counter_currency_code AS currency_code, occurred_at, kind,
    counter_amount_minor AS delta_minor, 'counter' AS leg
  FROM transactions WHERE deleted_at IS NULL AND kind='transfer';
```

投影仅为每个叶子账户建立一行；即使账户已软删除也保留该投影行且余额应为 0，group 不建投影。`calculated_at` 是维护时间，不参与业务修订/同步。账户普通修改不会写投影，交易更新不会推进账户元数据 revision，避免“余额变化等同账户资料冲突”。

VIEW 可以为一笔 transfer 返回两条账户贡献，这只是派生视角。全局账单查询仍直接查 transactions，每笔只显示一次；筛选两个账户时也不能因 UNION ALL 重复计算一笔逻辑转账。

### 4.10 公共变更索引、查询索引取舍与跨表校验

每个业务表建立**非部分**索引 `ix_<table>_changes(updated_at, id)`，包括墓碑：

```sql
CREATE INDEX ix_accounts_changes ON accounts(updated_at, id);
CREATE INDEX ix_transaction_categories_changes
  ON transaction_categories(updated_at, id);
CREATE INDEX ix_exchange_rates_changes ON exchange_rates(updated_at, id);
CREATE INDEX ix_app_settings_changes ON app_settings(updated_at, id);
CREATE INDEX ix_tags_changes ON tags(updated_at, id);
CREATE INDEX ix_templates_changes ON templates(updated_at, id);
CREATE INDEX ix_scheduled_occurrences_changes
  ON scheduled_occurrences(updated_at, id);
CREATE INDEX ix_transactions_changes ON transactions(updated_at, id);
CREATE INDEX ix_transaction_tags_changes ON transaction_tags(updated_at, id);
CREATE INDEX ix_template_tags_changes ON template_tags(updated_at, id);
```

`updated_at` 索引用于本地变更枚举/诊断和同步准备，不能把客户端时间游标当成完整同步协议。P2 仍需持久化 outbox/远端游标，防止晚到更新因本机时间偏差漏扫。

P0 备注关键词使用绑定参数的 `LIKE ... ESCAPE`，转义 `%/_/\`；普通 B-tree 不加速 `%关键词%`，不为此建立无效索引。金额先按账户/币种与日期缩小范围；需要金额全局过滤时显式指定币种。P1 依据真实数据量评估 FTS。账户两侧检索可分别使用两个索引后 UNION 主键，或使用 OR 查询并用 `EXPLAIN QUERY PLAN` 验证；分页游标为 `(occurred_at,id)`，不使用深 OFFSET。

下列约束由领域服务在同一本地写事务内保证，恢复时全量验证；不能误写成 CHECK 已保证：

| 跨行/跨表约束 | 检查方式 |
| --- | --- |
| 交易账户必须存活且为 leaf；币种属于支持的三位代码目录 | 服务重新读账户；币种值对象；组合 FK 兜底 |
| 分类存活、二级、类型匹配；父级存活且为一级 | 服务查分类和父级 |
| 新增不可选隐藏账户/分类；历史编辑/删除仍可处理隐藏对象 | 创建校验与历史维护校验分开 |
| 每个 leaf 有且仅有一个终身 opening 身份；不可换账户、改类型或改发生时刻 | 创建账户同事务建立；编辑比较旧/新值；恢复校验 |
| 不得新增/回溯到相关账户期初之前 | 比较该账户唯一 opening（含已删身份）的 occurred_at |
| 账户/分类删除不留活引用 | 第 5.5 节引用检查 |
| 元数据单调、ID/created_at 不变，软删推进时间和 revision | 统一 mutation writer + CAS；测试覆盖所有业务表 |
| occurrence 状态与生成交易一致，模板/标签关系不失效 | P1 原子提交与恢复审计 |
| 投影等于所有存活交易贡献和 | 增量原子更新 + 全量重算 |

初始化设置和恢复的 INSERT 可以保留历史元数据；普通修改不得通过 UPSERT 绕过 CAS 或软删除规则。

### 4.11 Schema v2：导入溯源与附件元数据

v2 只新增以下四张 `STRICT` 表及索引，不修改 v1 已发布的十张业务表、`account_balance_projections` 或 `account_postings` 视图；因此升级不需要回填旧行或重建投影。完整 DDL 与设计依据见 `docs/Schema v2 与多来源账单导入技术方案.md`，仓库中的唯一可执行 schema 来源为 `lib/data/local/schema/ledger.drift`。

```sql
CREATE TABLE import_presets (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  config_version INTEGER NOT NULL CHECK (config_version>=1),
  config_json TEXT NOT NULL CHECK (length(config_json) BETWEEN 2 AND 65536),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE UNIQUE INDEX ux_import_presets_live_name
  ON import_presets(name_key) WHERE deleted_at IS NULL;
CREATE INDEX ix_import_presets_changes ON import_presets(updated_at, id);

CREATE TABLE import_batches (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  parser_version INTEGER NOT NULL CHECK (parser_version>=1),
  normalization_version INTEGER NOT NULL CHECK (normalization_version>=1),
  source_file_sha256 TEXT NOT NULL CHECK
    (length(source_file_sha256)=64
      AND source_file_sha256 NOT GLOB '*[^0-9a-f]*'),
  source_file_bytes INTEGER NOT NULL CHECK (source_file_bytes>0),
  source_file_name TEXT CHECK
    (source_file_name IS NULL OR length(source_file_name) BETWEEN 1 AND 255),
  source_encoding TEXT NOT NULL CHECK (length(source_encoding) BETWEEN 1 AND 32),
  source_timezone TEXT NOT NULL CHECK (length(source_timezone) BETWEEN 1 AND 64),
  configuration_json TEXT NOT NULL CHECK
    (length(configuration_json) BETWEEN 2 AND 262144),
  status TEXT NOT NULL CHECK (status IN ('committed','reverted')),
  source_row_count INTEGER NOT NULL CHECK (source_row_count>=1),
  created_transaction_count INTEGER NOT NULL CHECK (created_transaction_count>=0),
  linked_existing_transaction_count INTEGER NOT NULL
    CHECK (linked_existing_transaction_count>=0),
  emitted_transaction_count INTEGER NOT NULL
    CHECK (emitted_transaction_count=
      created_transaction_count+linked_existing_transaction_count),
  skipped_source_row_count INTEGER NOT NULL CHECK (skipped_source_row_count>=0),
  excluded_source_row_count INTEGER NOT NULL CHECK (excluded_source_row_count>=0),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE INDEX ix_import_batches_file
  ON import_batches(source_file_sha256, created_at DESC, id DESC);
CREATE INDEX ix_import_batches_changes ON import_batches(updated_at, id);

CREATE TABLE transaction_import_links (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  batch_id TEXT NOT NULL REFERENCES import_batches(id) ON DELETE RESTRICT,
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  source_identity_hash TEXT NOT NULL CHECK
    (length(source_identity_hash)=64
      AND source_identity_hash NOT GLOB '*[^0-9a-f]*'),
  effect_key TEXT NOT NULL CHECK (length(effect_key) BETWEEN 1 AND 32),
  content_fingerprint_hash TEXT NOT NULL CHECK
    (length(content_fingerprint_hash)=64
      AND content_fingerprint_hash NOT GLOB '*[^0-9a-f]*'),
  created_transaction INTEGER NOT NULL CHECK (created_transaction IN (0,1)),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;
CREATE UNIQUE INDEX ux_import_links_live_identity
  ON transaction_import_links(source_identity_hash, effect_key)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_batch
  ON transaction_import_links(batch_id, transaction_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_transaction
  ON transaction_import_links(transaction_id) WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_fingerprint
  ON transaction_import_links(content_fingerprint_hash, transaction_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_changes ON transaction_import_links(updated_at, id);

CREATE TABLE transaction_attachments (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  original_name TEXT NOT NULL CHECK (length(original_name)<=255),
  media_type TEXT NOT NULL CHECK (length(media_type) BETWEEN 3 AND 127),
  byte_length INTEGER NOT NULL CHECK (byte_length>0),
  sha256 TEXT NOT NULL CHECK
    (length(sha256)=64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  width_px INTEGER NOT NULL CHECK (width_px>0),
  height_px INTEGER NOT NULL CHECK (height_px>0),
  sort_order INTEGER NOT NULL DEFAULT 0,
  purged_at INTEGER,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  CHECK (purged_at IS NULL OR
    (deleted_at IS NOT NULL AND purged_at>=deleted_at
      AND purged_at<=updated_at))
) STRICT;
CREATE UNIQUE INDEX ux_attachment_live_transaction_blob
  ON transaction_attachments(transaction_id, sha256)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_attachment_live_transaction
  ON transaction_attachments(transaction_id, sort_order, id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_attachment_retained_blob
  ON transaction_attachments(sha256) WHERE purged_at IS NULL;
CREATE INDEX ix_attachments_changes ON transaction_attachments(updated_at, id);
```

**默认值、空值与回填语义**

- v2 迁移只建空表，不回填、不播种预设、历史批次或附件；旧行和新表字段全部保持默认值语义：`revision=1`、`transaction_attachments.sort_order=0`，可空列为 `deleted_at`、`source_file_name`、`purged_at`。
- 时间均为 UTC 毫秒。`deleted_at IS NULL` 表示存活；`import_batches` 不进入墓碑，撤销只更新 `status='reverted'`、`updated_at` 与 `revision`。
- 附件 `purged_at IS NULL` 表示仍保留 blob（包括“已软删但未 purge”的行）；`purged_at` 非空必须是墓碑且满足 `deleted_at <= purged_at <= updated_at`。正常删除先软删元数据，只有没有任何其他保留引用时才由维护操作 CAS 写 `purged_at` 并推进 `revision/updated_at`，随后回收物理 blob。
- 交易或期初软删时，同一写事务内软删其全部存活附件元数据；附件 blob 继续保留到 GC 确认无任何 `purged_at IS NULL` 引用后再回收。
- `source_format` 与 `media_type` 在 DDL 中不枚举，领域层当前白名单为 PNG / JPEG / WebP；历史预设或来源格式在备份恢复时原样保留，不由恢复器自动改写。

**附件 blob 与失败语义**

- blob 只存于应用私有目录 `attachments/sha256/<前2位>/<64位小写hex>.bin`，由 SHA-256 内容寻址；数据库不保存绝对路径或 URI。相同内容去重共享；读取必须完整校验长度与散列。
- 写入顺序为先原子落 blob、后在同一共享写队列事务写元数据；数据库回滚最多留下无引用 blob，由 GC 按 `purged_at` / 元数据引用回收，不能出现已提交元数据缺文件。
- 删除是软删元数据且不立即删除物理文件；GC 在共享维护队列中按散列成组处理，只有不存在存活引用时可批量 CAS 全部墓碑的 `purged_at`，提交后再删除物理文件（事务失败不提前毁坏保留 blob）。
- 附件审计检查每个 `purged_at IS NULL` 引用均有完整、头部匹配的 blob，且 `purged_at` 非空行不再指向现存 blob；孤儿、缺失、损坏、尺寸/媒体类型/扩展名不符均报告完整性错误。

## 5. 核心领域服务、事务规则与余额校验

### 5.1 接口契约

以下为接口形状，命令/DTO 的详细构造器在实现时展开；错误统一返回 `Result<T, LedgerFailure>`，取消文件选择等非故障结果单独建模。只读查询接口与写端口分离，UI 不能取得事务内部写端口。

```dart
abstract interface class LedgerUnitOfWork {
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body);
}

abstract interface class TransactionService {
  Future<Result<MutationReceipt, LedgerFailure>> create(CreateTransaction command);
  Future<Result<MutationReceipt, LedgerFailure>> update(
    TransactionId id, Revision expectedRevision, ReplaceTransaction command);
  Future<Result<MutationReceipt, LedgerFailure>> delete(
    TransactionId id, Revision expectedRevision);
}

abstract interface class AccountService {
  // accounts + 期初交易（即使为零）+ 余额投影：同一事务。
  Future<Result<AccountId, LedgerFailure>> create(CreateAccountWithOpening command);
  Future<Result<void, LedgerFailure>> update(UpdateAccount command);
  Future<ReferenceReport> inspectDelete(AccountId id);
  Future<Result<void, LedgerFailure>> delete(AccountId id, Revision expected);
  Future<Result<void, LedgerFailure>> updateOpening(UpdateOpening command);
}

abstract interface class CategoryService {
  Future<Result<CategoryId, LedgerFailure>> create(CreateCategory command);
  Future<Result<void, LedgerFailure>> update(UpdateCategory command);
  Future<ReferenceReport> inspectDelete(CategoryId id);
  Future<Result<void, LedgerFailure>> delete(CategoryId id, Revision expected);
}

abstract interface class BalanceProjectionService {
  Future<BalanceAudit> auditAll();
  Future<Result<BalanceAudit, LedgerFailure>> rebuildAll();
}

abstract interface class LedgerQueries {
  Stream<Page<LogicalTransaction>> watchTransactions(TransactionQuery query);
  Stream<LogicalTransaction?> watchTransaction(TransactionId id);
  Stream<List<AccountWithBalance>> watchAccounts(AccountQuery query);
}

abstract interface class StatisticsService {
  Stream<OverviewSnapshot> watchOverview(ReportRequest request);
  Future<IncomeExpenseReport> incomeExpense(ReportRequest request);
  Future<CategoryReport> byCategory(ReportRequest request);
  Future<AccountReport> byAccount(ReportRequest request);
  Future<AssetReport> assets(AssetReportRequest request);
}

abstract interface class ValuationService {
  // 不联网；快照内含取价时点、报价 ID/revision 和实际报价日期。
  Future<ValuationSnapshot> loadSnapshot(Currency target, Instant valuationAsOf);
  ConversionResult convert(Money amount, ValuationSnapshot snapshot);
}

abstract interface class ExchangeRateService {
  Future<Result<RateId, LedgerFailure>> saveManual(ManualRate command);
  Future<Result<void, LedgerFailure>> delete(RateId id, Revision expected);
}

abstract interface class BackupService {
  Future<Result<ExportReceipt, LedgerFailure>> exportCsv(CsvExportRequest request);
  Future<Result<BackupReceipt, LedgerFailure>> createFullBackup(BackupTarget target);
  Future<Result<RestorePreview, LedgerFailure>> validateBackup(BackupSource source);
  Future<Result<RestoreReceipt, LedgerFailure>> restoreIntoEmpty(RestoreRequest request);
}
```

`LedgerTx` 只提供事务绑定的读取、CAS、插入、投影写入和关系维护能力；Domain 不持有原始 SQL。`MutationReceipt` 包含实际交易 ID、最终 revision、`created/updated/deleted/alreadyApplied/alreadyDeleted` 状态，供重复点击/崩溃恢复解释结果。

主要错误至少区分：`ValidationFailure`、`ReferenceNotFound`、`ReferenceDeleted`、`ReferenceInUse`、`InvalidCategory`、`InvalidOpeningBoundary`、`SameAccountTransfer`、`CurrencyMismatch`、`AmountOverflow`、`BalanceOverflow`、`RevisionConflict`、`IdempotencyConflict`、`IntegrityFailure`、`BackupIncompatible`、`RestoreTargetNotEmpty`、`StorageFailure`。UI 按错误码给出具体字段或引用数量，不能统一显示“保存失败”。

### 5.2 统一贡献函数

令存活逻辑交易 t 对账户 a 的贡献为 `C(t,a)`；墓碑/不存在的交易贡献为 0。

```text
C(opening,a)  = [a=t.account] × t.amount
C(income,a)   = [a=t.account] × t.amount
C(expense,a)  = −[a=t.account] × t.amount
C(transfer,a) = −[a=t.account] × t.amount
                +[a=t.counter_account] × t.counter_amount

新增：Δ(a) = C(new,a)
修改：Δ(a) = C(new,a) − C(old,a)
删除：Δ(a) = −C(old,a)

B_new(a) = B_old(a) + Δ(a)
```

方括号为条件成立取 1，否则取 0。全部金额运算转 BigInt；按账户 ID 先归并差额，再对每个账户计算一次最终余额。这样换账户、交换方向、修改类型等情形都使用同一套规则，也避免多步冲销造成无必要的中间溢出。

跨币种没有可以直接相加的“来源数值+目标数值守恒”断言。检查的是每个账户自己的原币贡献，禁止先按报价折算后再写余额。允许余额为负，不默认实施“余额不足不能转出”。

### 5.3 新增、修改、删除跨币种转账

设旧转账为 `S_old → D_old`，来源金额 `x_old`，目标金额 `y_old`。

| 操作 | 来源账户贡献/余额 | 目标账户贡献/余额 |
| --- | --- | --- |
| 新增 S→D，x/y | `B(S)−x` | `B(D)+y` |
| 修改金额，双方账户不变 | `B(S)+x_old−x_new` | `B(D)+y_new−y_old` |
| 删除 | `B(S)+x_old` | `B(D)−y_old` |

换账户时，对所有旧/新账户的并集执行：

```text
Δ(a) = [a=S_old]×x_old − [a=D_old]×y_old
       −[a=S_new]×x_new + [a=D_new]×y_new
```

例如 S 的 CNY 余额为 `100000`，D 的 USD 余额为 `20000`，单位均为 ×100：

| 操作 | 单行交易 amount / counter_amount | S（CNY） | D（USD） |
| --- | --- | --- | --- |
| 初始 | — | 100000 | 20000 |
| 新增转账 | 10000 / 1400 | 90000 | 21400 |
| 修改金额 | 12000 / 1680 | 88000 | 21680 |
| 删除修改后的交易 | 同一行写墓碑 | 100000 | 20000 |

单笔写入流程如下，任何阶段异常都回滚：

1. 创建命令在提交前固定交易 UUIDv7 和 `creation_hash`；重复点击沿用同一 ID。进入共享写队列与 Drift 事务。
2. 事务内重读已有交易（含墓碑）。新增若发现相同 ID/hash，返回 `alreadyApplied` 和当前行状态，既不重写已修改版本，也不恢复墓碑；hash 不同报 `IdempotencyConflict`。
3. 修改/删除重读当前交易，校验 expectedRevision；创建/替换验证双方存活叶子账户、币种、二级分类、时间和金额。S≠D；x/y≥0；同币种 x=y。
4. 修改先保留旧快照，再计算新旧贡献差。读取受影响账户投影；缺少投影视作完整性故障，不能静默当作 0。
5. 用 BigInt 按账户归并 Δ，算出所有最终余额。任一个超出 int64 即失败；必须在写任何投影前把全部结果检查完。
6. INSERT 新交易，或 CAS 更新完整逻辑交易/墓碑；一次事务中写所有新余额。可以按旧投影值条件更新并核对影响行数，防止意外旁路写入。
7. 同事务处理 P1 标签关系、计划发生状态、P0 已提交草稿墓碑；更新各业务行元数据。
8. 提交成功后返回 receipt；页面由 SQLite 查询刷新。文件分享、在线请求或导航发生在提交之后。

重复删除已经有墓碑的 ID 返回 `alreadyDeleted`，不再冲销余额或增加 revision；“活行但 expectedRevision 过期”报冲突。修改被删除的交易直接报 `ReferenceDeleted`。修改请求提交后收不到响应、重试返回冲突时，重新读详情供用户确认，不盲目叠加。

不同新 UUID 的相同业务内容视为两笔交易；创建 hash 只验证同 ID 重试，不做内容相同即去重。P1 导入来源去重另建来源键。

P0 普通收入/支出/转账允许互转，均使用统一替换和贡献公式；opening 不允许与其他类型互转。只改备注/时间也推进交易 revision；Δ=0 时无需重写余额。时间改变仍须验证双方期初边界。

### 5.4 期初余额和负债符号

- 创建账户在一个事务内写 accounts、零起点投影和一条 opening（零值也保存），投影最终为该 opening.amount；不能先把初始余额写两次。账户页面的“初始余额”是创建这条事实的输入。
- opening.amount 是相对零基线的有符号**实际差额**，不保存可随重放重新计算的“目标当前余额”。P0 不支持任意时点新增盘点调差。
- opening.occurred_at 固定为创建时选定的期初时刻，账户以后所有业务交易必须严格晚于该时刻。同一普通业务毫秒可有多笔交易，用 UUID 排序；不得用 UUID 推断实际先后关系。
- 修改期初 `old → new` 只为该账户增加 `new−old`，保留后续交易；不可换账户/改时间。删除期初冲销其贡献，后续流水继续保留。
- opening 身份/时间边界在软删除后仍保留，不允许为该账户重新插入第二条期初；P0 无撤销删除入口。删除前明确说明余额影响，后续如要恢复作为独立用例设计。
- 信用卡期初 `−50000`、消费 expense `20000` 后余额 `−70000`；银行向信用卡还款 transfer 的信用卡侧 `+10000` 后为 `−60000`，还款不再算支出。

### 5.5 删除引用校验

`inspectDelete` 用于预览；最终删除必须在写事务中重新检查，不能复用预览结果。隐藏对象和排除统计对象仍然是引用。

| 对象 | 必查范围 | 允许删除时的原子动作 |
| --- | --- | --- |
| 叶子账户 | 所有存活 transactions 的 `account_id OR counter_account_id`；所有存活 templates 的双方账户；P1 未终结 occurrence 的模板 | 仅允许无普通交易、最多唯一 opening；同事务软删 opening、账户及相关可删关系，重置其投影为 0 |
| P1 group | 自身和全部子账户的上述范围 | 采用整组校验后整组软删，不自动迁移；允许按上述范围单个软删子账户，清空全部存活子账户后允许软删父级组合账户 |
| 一级分类 | 自身及所有二级分类的活交易/模板引用 | 无引用才可同事务软删整棵两级子树 |
| 二级分类 | 活交易 category_id、所有活模板 category_id | 无引用才软删自身 |
| P1 标签 | 活 transaction_tags、template_tags；同时检查关联交易/模板状态 | 有活引用则拒绝；如发现活关系指向已删对象，先报告完整性错误，不静默放行 |
| 手工报价 | 无已入账交易外键引用；只影响估值快照 | 可软删，随后报表重算并可能出现缺报价；不改原币余额 |

**统一采用更保守的模板策略：所有未删除模板都阻塞账户/分类/标签删除，包括隐藏、停用和过期计划。** 用户须先删除模板或改引用，避免参考实现中停用模板留下失效引用。模板删除时在同事务中取消未执行发生记录并软删标签关系；已生成交易仍为独立账务事实，保留其发生记录。

已删交易和其已删关系不阻塞父对象软删除，但引用的账户/分类/标签行仍物理保留，完整备份可解释历史。无任何自动“转未分类”、自动解绑、自动迁移或级联删除普通交易。账户已隐藏时，历史交易仍可编辑/删除；增加新账户引用时不得选隐藏对象，避免无法清理的历史交易。

category.kind/level/parent 移动必须验证子树、旧类型活引用与模板；被引用的类型/层级不允许改变。删除设置中的无效草稿/常用选择不影响账务事实，加载时做失效提示。

### 5.6 余额全量重算和校验

审计独立于投影计算，不能以“重新读取投影”证明投影正确。

```text
expectedBalance[a] = Σ C(t,a)，t 为全部未删除交易
actualBalance[a]   = account_balance_projections[a].balance_minor
diff[a]           = actualBalance[a] − expectedBalance[a]
```

`auditAll()` 进入共享维护队列，在一致读快照内读取账户、全部存活交易、必要墓碑边界及投影；逐行/分页用 BigInt 归并，验证以下内容：

1. 所有业务字段和引用合法；一笔 transfer 有两侧且币种对应，不接受失效活引用。
2. 每个叶子账户有且仅有一个投影和一个终身 opening 身份（opening 可为墓碑）；group 没有投影或 opening，存活业务交易晚于期初边界。
3. 每个 expectedBalance 可落 int64；墓碑账户无活贡献，其余额为 0。
4. 返回账户 ID、币种、expected/actual/diff、缺失/多余投影、孤立关系及总错误数；不得跨币种加出一个无单位差额。

`rebuildAll()` 在同一维护事务中先完整校验事实，再覆盖所有叶子投影；写后再按同一快照比对。事实无效或任一账户溢出则整笔回滚，不以“修复投影”掩盖坏交易。只修投影不修改任何业务行的 updated_at/revision。

审计触发：M1/M2 测试、版本迁移之后、完整备份之前、恢复提交之前及恢复完成后；日常可在设置提供诊断入口。全量重算不在每个输入框变化时执行。

## 6. 统计、时间范围与缺汇率折算

### 6.1 统一请求和响应

`ReportRequest` 至少含：账本时区、当地日期区间、账户集合或默认范围、分类层级/排除项、目标币种、`valuationAsOf`。请求的日期范围转换成 UTC `[startInclusive, endExclusive)`；结束时间是下一当地日期起点，不用固定 `+24h` 处理夏令时。

账户范围为空集合表示“明确无账户”，缺省表示“所有存活 leaf 且 include_in_statistics=1”。`is_hidden` 不参与默认统计过滤；隐藏账户若参与统计，范围提示应可见。分类隐藏同样只影响选择器。分类排除先展开到二级 ID，首页/排行/明细复用同一规则。

`ValuedAmount` 统一返回：

```text
targetCurrency
knownSubtotalMinor: BigInt              # 可折算部分，可能为负
byOriginalCurrency: Map<Currency, BigInt>
unconverted: [{currency, amountMinor, itemIds, reason}]
isComplete: bool
valuationAsOf
quotesUsed: [{id, revision, quotedAt, source, inverted}]
```

未折算金额即使跨多项正负相抵为零，也保留缺报价项身份；不能因为净额抵消就宣称覆盖完整。原币为零的单项可直接换为零，无需报价；同币种直接恒等折算。

### 6.2 指标口径

| 指标 | 包含类型 | 公式/范围 |
| --- | --- | --- |
| 期间收入 I | income | 有符号 amount 之和 |
| 期间支出 E | expense | 有符号 amount 之和；负支出抵扣支出 |
| 期间结余 | income、expense | I−E；任一分项不完整则结余不完整 |
| 分类/账户收支 | 同上 | 同一范围归并，转账和 opening 排除 |
| 当前资产 A | nature=asset 的叶子投影 | 原始有符号余额的估值和 |
| 当前负债 L | nature=liability 的叶子投影 | 原始有符号余额估值和后取反 |
| 当前净资产 N | 全部所选叶子投影 | N=A−L；不对单账户做 abs/max(0) |
| P1 范围现金流 | income/expense、转账边界侧 | 转账双方都在范围内时不计总流量，只有一侧在内才计边界流量 |
| P1 趋势 | 收支按期间 Sum；余额按期末 Last | 日终余额从全部历史贡献重建，不把每日余额相加 |

当前资产使用全部**已入账**存活交易，包括用户主动保存的未来日期交易；P0 不把未来保存行当“待执行计划”。本月收支按完整当地月份过滤，也可能包含本月未来日期的已入账交易，界面标为“本月已入账（含未来日期）”。如需截至某时刻余额，另从 `occurred_at≤cutoff` 的贡献计算，不能拿当前投影冒充历史余额。

账户性质按当前元数据归类，P0 不承诺恢复历史账户分类。负债账户正余额会形成负负债显示，例如信用卡溢缴款；可增加解释文案，不静默取绝对值。

负值收支和占比统一在最终分类净额归组后处理。对同一可见范围已折算的分类净额 `g_i`：

```text
netTotal = Σ g_i
positiveBase = Σ max(g_i, 0)
percentage_i = g_i / positiveBase，若 g_i>0 且 positiveBase>0
percentage_i = 不参与正向占比，若 g_i≤0
```

饼图弧长、条形列表和文字占比使用同一 positiveBase；中心标注“净额”和“正向占比分母”两个不同含义。零/负值仍在明细显示；分母为 0 时显示“无正向占比”，不除零。排行截断/折叠时把其余正值归入“其他”，避免前 N 项悄悄更换分母。

例：分类净额 `10000、-2000、3000` 时净支出 `11000`、正向分母 `13000`，第一类占 `76.92%`；负分类保留 `-20.00`，不画负扇区。缺报价时标题明确“已折算部分”，未折算项单列，图形与文字不宣称全量。

### 6.3 取价、舍入和一致性

P0 采用**当前本地报价估值**，即使统计过去月份也使用本次 `valuationAsOf` 的本地快照；不宣称历史交易日汇率或汇兑损益。刷新/新增报价会改变默认币种统计，原币账务不变。

取价步骤：

1. 同币种或金额为零直接返回；其他情况只查本地存活报价，要求 `quoted_at≤valuationAsOf`，未来报价不提前生效。
2. 从直接货币对和反向货币对中统一按 `quoted_at DESC, updated_at DESC, id DESC` 取最新一条，反向取分子分母倒数。
3. P0 不做隐含多跳/三角折算；没有这对报价就返回缺失，并引导补录相应货币对。所有使用的报价均展示日期/来源。
4. 设置页可显示报价已过期提醒（按明确阈值），旧报价仍能用于“按该日期估值”，不能默默换成 1:1。

折算 `amountMinor × numerator / denominator` 使用 BigInt 有理数运算，结果按最小存储单位**四舍五入，正负恰好半单位均远离零**。例如 `1×1/2→1`，`−1×1/2→−1`；分子/分母为正，先处理绝对值再还原符号。

为保证总览、分类、账户与下钻一致，期间收支统一**逐逻辑交易折算后累加**；汇总查询必须保留逐项精度，不能先 SQL SUM 再折算。资产则逐账户余额折算后求和，净资产复用同一资产/负债分项，不能另外对原币总额折算一次。

同一次报表在一致读快照中读交易/投影、元数据、设置、报价；结果携带 quotesUsed，不在生成分类一半时重新取价。P1 如加报表缓存，键至少含范围、时区、目标币种、报价修订及事实变更代次。

缺报价时始终保留原币分组与未折算项，已折算部分可以显示正负合计，但不得标成完整总额。收入/支出/结余/资产/负债/净资产、排行与下钻各自携带完整性状态；不使用含义模糊的加号代替解释。

### 6.4 列表与筛选语义

- 全局账单和 CSV 一笔逻辑交易一行。账户明细显示“转出/转入”只是由查看账户推导的方向，链接仍指向同一个交易 ID。
- 账户条件匹配任一侧；选多个账户的结果按交易 ID 去重。金额区间明确是原币金额：普通交易匹配 amount；转账可以选择“来源/目标/任一匹配侧”，必须同时携带币种。
- 日期按统一账本时区；列表、月合计、统计下钻和导出筛选共用 `TransactionQuery/ReportScope`，避免页面各自拼 SQL。
- 普通详情显示分类、账户、原币、符号与备注；转账同时显示两侧，不用估值汇率覆盖实际目标金额。hide_amount 只控制视觉遮罩。

## 7. CSV 导出、完整本地备份、空库恢复与迁移

### 7.1 CSV 导出

CSV 是可读交换文件，不承担完整恢复。默认导出全部存活逻辑交易，也可按当前统一筛选范围导出；界面显示实际范围、条数、生成时间和是否隐藏金额。文件含真实金额，分享前明确这一点；视觉遮罩不等于删改导出金额。

CSV v1 字段：

```text
schema_version,transaction_id,kind,occurred_at_utc,ledger_timezone,
account_id,account_name,currency,amount_minor,amount,
counter_account_id,counter_account_name,counter_currency,
counter_amount_minor,counter_amount,
category_id,category_path,note,created_at_utc,updated_at_utc,revision
```

金额同时提供精确整数文本和固定两位小数文本；transfer 两侧在同一行；opening 单独标类型。使用 UTF-8（可选 BOM）、双引号转义、明确换行，备注中的逗号、双引号、换行和中文须往返正确。用户可控文本列提供表格公式防护：若首个有效字符为 `=、+、-、@` 等则加文本前缀；金额列由程序格式化，不套用备注的前缀规则。

导出在一致读快照中取值，不在分页之间混入修改；先生成应用私有临时文件，再由 Android 系统文件选择器保存/分享。不以固定公共路径为前提；取消选择、拒绝授权、空间不足不修改账本。P0 不承诺重新导入 CSV 恢复全部元数据。

### 7.2 完整备份包 v1

采用版本化 ZIP 逻辑快照包，例如 `ledger-<ledgerId>-<utcTime>.wmmbackup`。每张表一个 JSONL 文件，包含所有行（含 deleted_at 墓碑）；保持 ID、创建/修改/删除时间、revision、creation_hash，不重新分配 ID。

```text
manifest.json
data/
  accounts.jsonl
  transaction_categories.jsonl
  exchange_rates.jsonl
  app_settings.jsonl
  tags.jsonl
  templates.jsonl
  scheduled_occurrences.jsonl
  transactions.jsonl
  transaction_tags.jsonl
  template_tags.jsonl
checks/
  balances.jsonl                      # 各叶子账户预期原币余额
  reports.json                       # 备份时固定请求与统计指纹
attachments/                         # P1 启用后加入清单和散列
```

`manifest.json` 至少包含：

```text
backupFormatVersion=1
databaseSchemaVersion=1
appVersion、ledgerId、createdAtUtc、snapshotAtUtc
amountScale=100、idFormat=uuidv7、timeUnit=unix_ms
每个文件的路径、字节数、行数、SHA-256
规范化算法版本、报价估值时点、统计校验请求
P1 附件的相对路径/大小/散列（v1 为空）
```

金额、修订、汇率整数序列化为十进制字符串；NULL 显式保存。JSON 解析后按 schema 验证，不执行包内 SQL、脚本或路径。manifest 的散列用于完整性检查，不宣称来自可信签名。备份文件含完整明文财务数据，界面在保存/分享处直接说明；P1 如加密码加密应升级包格式和恢复流程。

投影表不作为可导入业务数据；`checks/balances.jsonl` 只存校验值。恢复必须从 transactions 重建投影。P1 预留表即使为空也写文件/行数 0，避免恢复器把缺文件与空表混淆。未来 P1 附件的 SQLite 元数据及文件必须同一备份批次引用，缺文件时不能声称完整备份成功。

#### 7.2.1 `.wmmbackup` v2（P1-5A）

当前应用导出 `backupFormatVersion=2`、`databaseSchemaVersion=2`。v1 包继续按第 7.2 节冻结语义只读；v2 应用先完整执行 v1 manifest、十张表、空附件列表和事实审计，再把旧行原样导入空 v2 库，四张 v2 新表保持为空，不得补造批次、预设或默认设置。

v2 包在 v1 结构上增加四张表的 `data/*.jsonl` 与结构化附件清单：

```json
{
  "backupFormatVersion": 2,
  "databaseSchemaVersion": 2,
  "attachments": [
    {
      "path": "attachments/sha256/ab/<64位hash>.bin",
      "bytes": 123456,
      "sha256": "<64位hash>"
    }
  ]
}
```

- 每个 `purged_at IS NULL` 的不同 `sha256` 必须在清单中出现且最多一次，并对应包内唯一规范路径文件；`purged_at` 非空的墓碑不得对应 blob；清单集合必须恰好等于保留散列集合，既不能缺文件，也不能出现无引用 blob。
- 包内所有文件集合必须恰好等于 `manifest.json`、16 个规范 JSONL/检查文件与清单附件路径的并集；任何未知文件、缺件、重复项、绝对路径、穿越路径、符号链接、超过数量/单文件/总解压上限的包都在触碰目标库前拒绝。
- 每个 blob 校验清单长度与 SHA-256，再用纯 Dart 解析 PNG / JPEG / WebP 魔数、完整头部结构、宽高与文件名扩展名，并逐行核对 `media_type`、`byte_length`、`width_px`、`height_px`、`sha256`。畸形、伪造扩展名或元数据不符均拒绝。
- 恢复仍在目标库外完成 staging SQLite 外键、约束、余额与统计指纹校验。合法包进入共享维护队列后先复核目标为空，再把 blob 原子安装到私有内容寻址目录；随后在同一个目标写事务内再次复核空库，导入全部 14 张表、重建投影并复核外键/完整性/余额/统计/附件引用；提交失败只可能留下无引用 blob，由 GC 回收。
- 严格拒斥 `backupFormatVersion > 2`、`databaseSchemaVersion > 2`、两版本不一致、v1 外的降级伪造或任何篡改；拒斥后目标库仍为空且不安装目标 blob。WMM CSV 仍只是交换格式，不承担完整恢复。

### 7.3 生成一致快照

1. 进入共享维护队列，等待已授权写事务结束，阻止新写任务进入。记录快照时点，并在同一个只读事务内执行全量事实校验、投影比对和全部表快照读取。
2. 按主键稳定排序导出到应用私有临时目录；可在该只读快照保持期间分块序列化，所有读取均来自同一快照，完整 await。快照关闭后释放写队列，再在事务外压缩、计算文件散列和完成包。
3. `checks/reports.json` 保存固定估值时点、默认范围、本月收支、资产/负债/净资产、原币分组和缺报价列表；统计指纹只纳入确定性业务结果，排除运行耗时/生成时间等字段。
4. 校验临时包可完整读回后，才交给系统保存目标；保存失败/取消则清理临时文件，不登记成成功备份。

普通文件复制不能自行保证打开数据库的一致快照；SQLite 官方提供在线备份 API 等快照方式。[S12] P0 采用上述逻辑快照，避免把活动中的单个 `.sqlite` 文件当作完整备份；后续若增加数据库文件快照格式，应单独定义 WAL/连接处理和版本兼容。

### 7.4 空库恢复：预检、校验、原子提交

**空库定义：** 全部业务表（v1 为 10 张，v2 为 14 张）和余额投影表均无行，只有 schema/索引/迁移系统信息；含墓碑也不算空库。首次引导先提供“创建新账本 / 从备份恢复”，只有选择创建才初始化预设和设置。恢复不覆盖已有账本、不按名称合并、不补写一套重复预设。

恢复步骤：

1. 复制输入至应用私有临时位置，校验扩展包格式/版本、必需文件、条数、大小、散列、重复路径和路径穿越；设定总解压大小/文件数上限，拒绝未知更高版本，不降级猜测。
2. 解析到临时 staging SQLite，验证全部 UUIDv7、int64/单笔范围、时间、revision、支持币种、JSON 版本、唯一性、分类层级、引用、双方币种、同币种金额及期初边界。引用墓碑的墓碑行可保留；存活交易/模板不能引用已删对象。
3. 按明确旧包迁移规则升级到当前 schema，再执行外键检查、完整性检查和 BigInt 全量余额重建。
4. 固定使用包内统计请求、账本时区和估值时点，比较各账户原币余额、账单行数/规范内容指纹、分类统计、资产/负债/净资产和缺报价列表；不能使用恢复当天的新月份或在线新报价作比较。包内 ledger.identity 必须与 manifest 的 ledgerId 一致，必要设置必须齐全，不能用静默默认值覆盖。
5. 显示 `RestorePreview`：账本、版本、日期、各表行数/墓碑数、余额与统计校验结果。预检失败不触碰目标库。用户发起的恢复操作本身已授权执行有效包的恢复，无额外重复确认层。
6. 进入共享维护队列，在**目标库同一个写事务内再次检查空库条件**；按依赖顺序导入全部业务事实，保留原始元数据；重建投影；再次运行 `foreign_key_check`、`integrity_check`、余额和统计指纹校验。全部通过才 commit，任一失败 rollback，目标仍为空。
7. 关闭 staging、清理临时资源；SQLite 查询重新发出恢复后的快照。断电/进程终止由本地事务保证目标只出现“仍为空 / 全部恢复”两种业务状态。重试已提交恢复时返回目标非空，不能重复导入。

依赖顺序：账户 group→leaf、分类一级→二级、报价/设置/标签、模板、发生记录、交易、标签关系；v2 再导入导入预设、导入批次，随后导入来源链接与附件元数据。即使所有行最终都有，导入顺序仍需满足外键；不得通过永久关闭外键来跳过坏引用。

### 7.5 数据库迁移

v1 导出 Drift schema 快照，建立逐版本迁移和迁移验证；Drift 提供迁移测试和结构验证工具，可用于新旧 schema 的比较。[S13]

新增/修改字段必须定义历史默认值、回填和空值语义；涉及金额贡献或账户结构时，在迁移事务内校验事实并重建投影。迁移失败保持旧库可恢复，不删除数据库重新创建。应用遇到更高 schema 的数据库/备份应明确拒绝读取写入，不把未知表忽略后继续记账。

**v1 → v2（P1-5A）：** 当前 `schemaVersion=2`，`drift_schema_v1.json` 与 v1 生成快照保持冻结，`drift_schema_v2.json` 为新增结构快照。`onUpgrade` 只接受 `1 → 2`：先在事务外配置并复验连接 PRAGMA，再在迁移事务内按依赖顺序固定执行四张表与全部索引 DDL；迁移前后均运行 `foreign_key_check`、`integrity_check` 与全量事实/投影审计，发现旧投影缺陷直接失败而不是静默修复。v2 是纯追加结构，不重建投影、不修改旧行；任何 DDL/校验失败使迁移事务整体回滚且 `user_version` 保持 1，修复冲突后可重试。任何降级（如 `2 → 1`）或未知高版本（`>=3`）均明确拒绝，不改写原库。

## 8. P1/P2 扩展边界

### 8.1 标签、模板与计划发生

P1 普通模板加载后生成草稿；确认时重新校验账户、分类、币种和金额，经同一 TransactionService 记账。模板不是事实源，改模板不会重写已生成交易。

计划规则 JSON 至少版本化保存频率（日/周/月/年或每 N 当地日）、当地时分、选择的日期、起止、月底规则与补记策略；用 IANA 时区库计算，不用 `N×24小时` 代替当地天数。P1 可先限定每日/每月并明确不支持的频率，不能仅有字段就宣称全部实现。

发生执行分两类事务：

1. **枚举事务：** 从 `scanned_through_local_date` 到本次目标日枚举；按发生键 INSERT pending，已存在则复用；持久化所有 pending 和扫描水位同事务提交。水位表示“已枚举”，不表示“已全部入账”。失败项不被水位跳过。
2. **入账事务：** 读取发生记录、模板与版本，校验 status；生成交易 ID 只在首次需要时固定；在同一事务完成交易 INSERT、双方余额、标签关系、occurrence→applied。执行失败则全部回滚，再用独立小事务写 occurrence→failed、attempt_count 和错误码。

重复触发读取相同发生键；已有关联交易（包括墓碑）时不再新增。删除已生成交易时把 occurrence 改为 cancelled（或保留明确已入账后删除的等价状态），不清空发生身份、不重开 pending。手工“再记一笔”是新的普通交易，不能冒用原发生键。

修改规则/时区增加 rule_version；既有发生键和 scheduled_at 不被静默改写，未执行项由用户选择保留或跳过，后续日期按新规则枚举。过往未扫描日期也必须先明确补记规则，不能用版本号造出第二份同日期发生。

P1 首期每天一个 main 槽；夏令时不存在的当地时刻取当日下一个有效时刻，重复时刻取较早实例；整日不存在则持久化 skipped，保留原因。打开/恢复应用时扫描；后台任务只优化触发，不承诺应用关闭后严格准点入账。大量漏记先给出范围/数量并由用户选择补记，不自动生成无限历史交易。

### 8.2 其余 P1

| 扩展 | 预留方式 |
| --- | --- |
| 组合账户 | accounts.kind/parent_id；父级容器不产生余额事实，不对父子重复汇总 |
| 对账 | reconciled_until_at + 独立对账会话/勾选表迁移；所有修改入口统一遵守本地截止规则 |
| 附件 | 新 attachments 元数据表含四公共字段、相对路径、散列、状态、交易引用；文件持久化成功后提交元数据，垃圾回收有独立规则；备份格式扩展 |
| 导入/预设 | 新 import_batches/import_rows/source_links，持久化来源行键；预览、行错误、映射、重复检测、提交结果同时交付 |
| 多选/迁移 | 显式选择整批事务或逐笔结果；所有账务变更复用贡献规则，不批量直接改 account_id |
| 趋势 | 重用 account_postings、账本时区和快照估值；流量 Sum、余额 Last |
| 应用锁 | 系统安全存储与 UI 状态独立；凭据不进业务备份，无联网依赖 |

应用锁是设备本地能力，不是账本事实，不新增 Schema 表、不写 `app_settings`，也不进入 `.wmmbackup` 的导出或恢复：

- 领域端口 `AppLockStoragePort`、`BiometricAuthPort`、`ScreenPrivacyPort` 与 `ExternalPickerGuard` 隔离平台实现；`AppLockController` 在纯 Dart 中管理 6 位数字 PIN 校验、失败锁定、自动锁定和外部选择器宽限。
- PIN 使用每用户独立 16 字节随机盐的 `PBKDF2-HMAC-SHA256`（不少于 100,000 次迭代，派生 32 字节）与常时间字节比较，不保存明文或裸散列。连续失败 5/8/10 次触发 30/120/300 秒阶梯冷却并持久化失败数与截止时刻；冷启动、冷却期或系统时钟回拨均 fail-closed。
- 自动锁定支持立即（0 秒）、1 分钟、5 分钟、15 分钟四档；应用进入 `hidden` / `paused` 记录时间，恢复前台达到阈值或时钟回拨立即锁定。SAF（备份导出/恢复、账单导入/CSV）与相册/拍照系统选择器运行期间存在有界、单次消费的外部选择器宽限窗口，普通切后台仍按超时锁定。
- Android 生产实现在 `where_my_money/app_lock` MethodChannel 中完成：Android Keystore 生成 AES-256-GCM 密钥并加密应用锁 JSON，密文仅写入 `noBackupFilesDir/app_lock/state.v1.json`；`BiometricManager` / `BiometricPrompt` 返回结构化认证结果；`WindowManager.LayoutParams.FLAG_SECURE` 在锁屏期间强制开启，并按用户“隐私防截屏保护”开关全局同步。`MainActivity` 使用 `FlutterFragmentActivity` 与 AppCompat 主题，既有 `where_my_money/platform_files` SAF、相册多选、拍照和 `FileProvider` 通道保持兼容。
- `MaterialApp.builder` 根部挂载全屏锁屏覆盖层，锁定期间拦截底层点击、焦点、语义与系统返回键；解锁后保留原路由栈和未保存表单状态。`/settings/app-lock` 提供开启/关闭、修改 PIN、生物识别开关、四档超时与防截屏开关。
- `07-06` 全量清空只清账本业务数据及受管附件/缓存/临时目录，不清除设备本地应用锁配置；恢复合法 `.wmmbackup` 也不覆盖当前设备的应用锁状态。非 Android 平台使用明确不可用的存储/生物识别回退，不宣称跨平台已交付。

### 8.3 P2 同步与在线增强

四个公共字段只是同步准备。`revision` 是本地单行 CAS 版本，不是跨设备全局顺序；不同设备的 revision 相同不表示相同内容，也不能只按 updated_at 选胜者。UUIDv7 解决身份，不解决冲突。

P2 需新建本地系统表 `outbox_operations / inbox_operations / sync_cursors / conflicts`，并定义远端账本绑定、持久化 operation UUIDv7、基线版本、依赖、重试和确认水位。启用同步后，业务事务同时写 outbox；远端整笔逻辑交易的新修订先进入 inbox，校验引用/冲突后按旧新贡献差原子应用到 SQLite。

- 转账整体接受/拒绝，不能一端采用设备甲版本、另一端采用设备乙版本。
- 账户资料可同步，余额投影不合并、不上传成权威余额。冲突解决完成后重算本地投影。
- 远端删除账户与本地迟到引用冲突时，保留墓碑和冲突记录；不得因接收顺序把活交易挂到已删账户。需显式恢复引用对象或重定向交易的业务决策。
- 计划发生语义键在远端也唯一，多设备可能生成不同 occurrence UUID，但须映射到同一语义发生；冲突交易不能凭 UUID 各自当作一次成功。
- 墓碑回收要等所有同步参与者确认或另有快照协议，P0/P1 不先行清理。
- 自动报价先存 exchange_rates，再由本地估值查询刷新；AI 只给待确认草稿；网络断开不阻塞手工写账。退出在线账号不自动删除本地账本。

## 9. P0 最小页面路由表

采用单一长生命周期 GoRouter；底部导航使用 `StatefulShellRoute.indexedStack` 保持首页、账单、账户、统计、设置各自的导航状态。[S11] 全屏新建/编辑页放根 Navigator；选择器和筛选面板可为本页 Sheet，不为每个弹层建独立路由。

| 路径 | 页面/用途 | 关键参数或行为 |
| --- | --- | --- |
| /bootstrap | 打开数据库、迁移、检查恢复状态 | 完成前阻止业务页；迁移错误有可解释状态 |
| /onboarding | 创建新账本或从完整备份恢复 | 无网络可用；设置默认币种/账本时区/首个账户 |
| /overview | 可配置首页 | 按 `overview.layout` 顺序/显隐渲染；显示范围、报价日期、未折算金额与完整性；提供布局编辑入口 |
| /transactions | 账单列表/日历/图库、搜索/筛选/月合计 | 三视图共享 TransactionQuery；日历按账本 IANA 时区有界加载当前月，固定 valuationAsOf 折算并支持点选日期查看/新建 |
| /transactions/new | 收入/支出/转账 | query kind/accountId/date 仅作为初值；可加载草稿 |
| /transactions/:id | 单笔详情 | UUIDv7；墓碑显示“已删除”，不再提供修改 |
| /transactions/:id/edit | 修改交易 | 读当前 revision，提交 CAS；opening 受专门限制 |
| /accounts | 账户列表 | 原币余额、排序、隐藏可见开关、资产/负债分类 |
| /accounts/new | 新建账户+期初 | 一个命令保存；日期边界清楚 |
| /accounts/:id | 账户详情和该账户交易 | 复用统一账单查询；显示转入/转出方向 |
| /accounts/:id/edit | 账户元数据/期初维护 | 隐藏、统计参与分开；已引用币种锁定 |
| /categories | 分类维护 | kind 切换、两级树、预设/增改/排序/删除 |
| /statistics | 分类/账户收入支出与下钻 | 明确日期、账户范围；缺报价与负净额解释 |
| /settings | 设置入口 | 总览布局、应用锁与隐私保护、数据量与清空、数据管理、报价、分类、显示与地区偏好 |
| /settings/overview-layout | 总览布局编辑 | 卡片显隐、上移/下移、恢复默认；保存经 UoW 写入 `overview.layout` |
| /settings/app-lock | 应用锁与隐私保护设置 | 6 位 PIN 开启/修改/验证关闭、生物识别解锁、后台自动锁定四档与隐私防截屏；配置仅在设备安全存储，不进入 SQLite 或备份 |
| /settings/preferences | 币种、时区、格式、金额显隐等 | 持久化 app_settings；修改时区刷新日期边界 |
| /settings/exchange-rates | 本地手工报价列表/录入/修改 | 原币对、分子分母、报价时间；无在线依赖 |
| /settings/data | 数据量、全量清空、CSV、完整备份、恢复、校验入口 | 显示文件生成/校验/成功/失败状态；可进入独立数据量页与存储管理页 |
| /settings/data/volume | 数据量查看与全量清空 | 14 张业务表存活/墓碑分项、存储摘要；强二次确认后清空账本与受管缓存并回到空库引导 |
| /restore | 选包、预检、恢复进度和结果 | 仅空库可提交；从 onboarding 或数据管理进入 |

静态路由 `new` 在动态 `:id` 匹配前注册，路由解析层校验 UUID 和参数；`new/edit` 不承担登录守卫。不存在、已删除和正在恢复是独立页面状态；Android 返回键必须保留/明确丢弃草稿。路由携带的账户/分类 ID 再次从 SQLite 读取，不信任过期对象。

统计下钻构造与报告完全相同的筛选条件并跳到 /transactions，保留币种/类型和日期；底部切换不能重建数据库连接或清空提交状态。

## 10. M1～M4 单元测试与 Android 真机验收

这是后续实现的交付门槛，下面复选框尚未执行。单元/数据层测试采用真实 SQLite 内存或临时文件库执行约束和回滚，领域公式用纯 Dart 测试；不能只 mock DAO 声称事务可靠。迁移和崩溃重启须用临时文件数据库/真机，内存库不能覆盖持久性。

### 10.1 M1：工程骨架、Schema、账户与分类

单元/数据测试：

- [ ] UUIDv7 规范、同毫秒批量生成、注入时钟回拨；ID 不作业务时间；主键冲突不覆盖旧行。
- [ ] 金额字符串解析 0、负数、边界、非法文本、第三位小数、地区分隔格式；金额不经过 double。
- [ ] 全部表在空库建立；foreign_keys=ON、STRICT、CHECK、唯一/部分索引有效；P1 空表可建；组合币种外键拒绝错币。
- [ ] 账户、两级分类预设只初始化一次；同父/类型重名、第三层、环、父子不同类型、无效币种被拒绝。
- [ ] 所有业务表走统一 mutation writer，修改和软删推进 updated_at/revision；时钟回拨也满足单调约定；软删重名后可创建新 ID。
- [ ] 非法 CAS 不落库；所有 SQL 条件绑定；旧 schema 迁移快照可验证，迁移失败不重置数据库。

真机验收：

- [ ] 飞行模式首次启动可创建账本、默认设置、账户和分类，无账号和联网等待。
- [ ] 强制结束应用再打开，账户/分类/设置与排序仍在；预设不重复。
- [ ] 更改系统时区/时间不静默改账本时区，不造成主键碰撞或元数据回退。
- [ ] 系统大字体、深色/浅色、软键盘与 Android 返回键下，基础页面可用；空库恢复入口在初始化种子前可达。

完成标准：Schema/迁移可执行，引用与元数据规则集中，后续功能可通过 Domain 接口访问本地数据。

### 10.2 M2：完整账务写入、查询、投影

单元/数据测试：

- [ ] opening、正/负/零收入和支出贡献正确；创建账户零初始也保留 opening；修改/删除期初不抹掉后续流水。
- [ ] 同币种 S≠D、x=y；跨币种双金额不查报价；零转账可保存，负值转账拒绝；负余额允许。
- [ ] 验证第 5.3 节数值：100000/20000 → 90000/21400 → 88000/21680 → 100000/20000；数据库始终只增加一行逻辑交易。
- [ ] 修改转账来源/目标到不同账户、交换方向、旧新角色重合、改成收入/支出，按账户归并后余额正确。
- [ ] 写交易后/写第一侧投影后注入异常，整个事务回滚，事务外 watch 不发布半笔余额。
- [ ] 接近 int64 上下界的余额加减/期初替换、多个小额累加；BigInt 计算后越界整笔回滚，不落 REAL。
- [ ] 同 ID/hash 双击或重启重试不重复入账；同 ID 不同 hash 拒绝；已改/已删后的 create 重放不覆盖当前状态；重复删除不再次冲销。
- [ ] 同一 revision 两次修改只有一次成功；陈旧删除回滚；隐藏对象的历史交易仍可维护，新引用不能选隐藏项。
- [ ] 删除账户检查 transfer 两侧；只有 opening 时原子删除清零，有普通引用时报具体数量；分类整树引用阻止删除。
- [ ] 随机生成创建/替换/删除操作序列，用独立参考贡献实现重算，逐笔比较投影；人为破坏投影可检出并重建，坏事实拒绝重建。
- [ ] 列表跨账户筛选不重复 transfer；同毫秒分页无重漏；日期/类型/币种金额/分类/关键词组合与详情一致。

真机验收：

- [ ] 全程断网完成期初→收支→同/跨币种转账→编辑换账户→删除→检索详情。
- [ ] 真机压力触发连续保存/快速双击，旋转/返回/进后台再回来，已提交交易只入账一次；草稿仍可恢复。
- [ ] 在实际提交过程中强制杀进程多次，重启后只存在完整成功或完整未写入状态，全量余额校验为零差额。
- [ ] 中文、含换行备注和大量同毫秒账单可查询分页；信用卡消费/还款的符号符合第 5.4 节。

完成标准：不借助网络即可维护交易；事实、查询、双方投影和全量重算一致。

### 10.3 M3：总览、统计、手工报价、偏好

单元/数据测试：

- [ ] 收支排除 opening/transfer，信用卡支出不反转类型；负收支净额、负债正/负余额、净资产公式正确。
- [ ] 隐藏与 include_in_statistics 独立：首页/统计/下钻范围一致；明确空集合不回退成全选。
- [ ] 归组净额 10000/−2000/3000 的净额 11000、正分母 13000；文字/图形同一分母；分母 0、排行“其他”处理正确。
- [ ] 手工报价正有理数解析、约分、直接/反向最新取价、未来报价排除；非法/零报价拒绝；正负半单位远离零舍入。
- [ ] 逐交易折算后求和，与分类/账户/下钻一致；资产按逐账户估值，净资产复用分项。
- [ ] 缺来源/目标货币对、正负未折算相抵、零金额、同币种、旧报价场景均返回正确 isComplete、原币分组与 quotesUsed。
- [ ] 刷新报价/目标币种仅改变展示估值，不修改交易/余额；所有报告采用同一个报价快照。
- [ ] 账本时区月界、闰年、夏令时 23/25 小时日、未来已入账交易，列表/月合计/报表区间一致。
- [ ] 持久化草稿、金额显隐、最近选择、失效选择回退不污染事实；提交草稿墓碑与入账原子。

真机验收：

- [ ] 飞行模式可看首页和统计，录入手工报价后同步刷新本地估值；无报价也能保存双金额转账。
- [ ] 增加一个缺报价币种：首页/排行/结余均醒目显示未折算项，原币余额持续可见。
- [ ] 隐藏账户后账单历史仍可查，统计按显式参与选项保持正确；统计点击可下钻相同范围。
- [ ] 切换默认币种、账本时区、金额显隐和大字体，重启后保存，金额无 double 尾差。
- [ ] 用含正负收支、信用卡、期初和跨币种交易的固定样例，与手算结果逐项核对。

完成标准：P0 12 项除文件导出恢复外全部闭合，用户能解释金额、范围、符号、报价时点和缺失项。

### 10.4 M4：CSV、完整备份、空库恢复与发布门槛

单元/数据测试：

- [ ] CSV 一笔转账一行；整数/小数字段准确；中文、逗号、引号、换行、公式前缀和筛选范围正确；CSV 不被识别为完整备份。
- [ ] 全备包含 10 业务表的活行/墓碑/空表、公共字段、必要设置、创建 hash 和格式版本；一致快照不混入中途修改。
- [ ] 生成→空库恢复→逐表规范化内容/ID/revision/墓碑比较一致；投影独立重建；固定时点统计、缺报价列表和余额指纹一致。
- [ ] 损坏散列、缺文件、重复 ID/发生键、非法 UUID/金额/JSON、活引用墓碑、错币、错误分类、第三层、未知高版本和 ZIP 路径穿越全部拒绝，目标不变。
- [ ] 暂存校验后目标变非空、含种子/墓碑的非空目标、重复恢复均拒绝；提交中任一失败 rollback 后目标仍为空。
- [ ] 磁盘不足、目标写失败、读取中断、取消保存、恢复中断不生成“成功”记录；已提交备份可重新读取验证。
- [ ] 版本迁移后再备份恢复仍通过事实/投影/统计检查；存量坏事实必须诊断，不能静默抹除。

真机验收：

- [ ] 完全断网，完成创建账户→记账→统计→CSV 保存/分享→完整备份导出。
- [ ] 用系统文件选择器保存至可重新读取位置；在一份全新安装/全新数据目录的空库恢复，账单/余额/统计/设置与墓碑核对一致。保留原安装作为比对来源。
- [ ] 恢复期间强制结束进程并重开：目标为空或全部恢复，不能只有一侧余额或部分表；重复恢复不复制交易。
- [ ] 空间不足/授权取消/坏包/版本不兼容有具体反馈，随后仍可正常离线记账。
- [ ] 项目选定的最低受支持 Android 设备和一台当前主力 Android 设备均通过上述流程，记录机型/API/引擎版本；最低版本在 M1 固化。
- [ ] 建议基线：10,000 笔混合账单下，参考设备首屏账单 P95≤300ms、首页/基础统计 P95≤1s；记录冷/热启动与备份恢复耗时。指标在设备选定后确认，本文不声称已有实测结果。

完成标准：12 项 P0 及本地基础工程全部验收通过；断网可操作、崩溃后不出现半笔账、完整备份可在空库重建相同事实与结果。P1/P2 入口不作为 P0 发布前置。

## 11. 参考与验证边界

业务范围依据：[开源参考项目功能矩阵-ezBookkeeping.md](./开源参考项目功能矩阵-ezBookkeeping.md) 第 3 节（事实/投影、ID、金额、时间、同步），第 5 节（转账、期初、删除、计划），第 6 节（统计、符号、报价、降级），第 7 节（12 项 P0 和离线基础能力）。本文规则是新项目决策，不代表参考项目已有实现。

技术资料均为官方来源，用于核对 SQLite/Drift/Riverpod/go_router 的行为，不作为依赖版本锁定表。实现时选择兼容的稳定版本并提交 lockfile，CI 验证生成代码、迁移和真机引擎能力。

| 引用 | 官方资料 | 用途 |
| --- | --- | --- |
| S1 | `https://riverpod.dev/docs/concepts2/providers` | Provider 状态/缓存边界 |
| S2 | `https://drift.simonbinder.eu/dart_api/transactions/` | 事务原子性、await、事务外流的更新 |
| S3 | `https://drift.simonbinder.eu/isolates/` | 后台 isolate、共享连接、独立实例限制 |
| S4 | `https://www.rfc-editor.org/rfc/rfc9562.html#section-5.7` | UUIDv7 格式与时间部分 |
| S5 | `https://drift.simonbinder.eu/dart_api/tables/` | int/BigInt 映射、时间映射 |
| S6 | `https://www.sqlite.org/lang_expr.html` | 整数算术溢出和浮点提升 |
| S7 | `https://www.sqlite.org/lang_aggfunc.html` | SUM 溢出与 TOTAL 精度 |
| S8 | `https://www.sqlite.org/stricttables.html` | STRICT 版本、类型约束 |
| S9 | `https://drift.simonbinder.eu/sql_api/drift_files/` | SQL 定义 Drift 表/索引/查询 |
| S10 | `https://www.sqlite.org/foreignkeys.html` | 外键开启时机、组合外键 |
| S11 | `https://pub.dev/documentation/go_router/latest/topics/Configuration-topic.html` | 路由配置和 StatefulShellRoute |
| S12 | `https://www.sqlite.org/backup.html` | 数据库一致快照与在线备份 |
| S13 | `https://drift.simonbinder.eu/migrations/tests/` | schema 迁移测试和验证 |

本文包含可执行 SQLite DDL、Drift 落地约定和接口契约；尚未生成 Drift 代码，也未运行 Flutter 单元测试或 Android 真机验收。实现时必须逐项完成 M1～M4，不能把设计清单当作通过记录。

编写阶段已执行的验证（2026-12-16）：从本文提取 SQL，在 SQLite 3.45.1 临时内存库建立 10 张业务表、1 张投影表、1 个 VIEW 和 32 个显式索引；外键与 integrity_check 通过。额外验证了同账户转账、同币种金额不等、负转账、缺目标金额、错币、错误 UUID 版本、非法删除时间的拒绝；验证了单行转账产生两侧派生贡献、期初身份/计划发生键/生成交易唯一性覆盖墓碑，以及示例增改删算术和注入异常后的事务回滚。此验证只覆盖文中 SQLite 结构与示例规则，尚未验证 Drift 代码生成和移动端运行行为。
