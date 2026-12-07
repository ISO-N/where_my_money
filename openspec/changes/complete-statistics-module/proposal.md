# Proposal

## Why

现有统计只提供「期间总览 + 分类构成 + 收支趋势」三段固定视图，仓库接口只接受期间、不接受任何维度过滤（`lib/domain/repositories/statistics_repository.dart:18,24`）：用户无法按账户或标签看构成、无法自定义区间、无法与上一期对比、无法从任一数字下钻到流水，也没有资产与净值走势。参考 ezBookkeeping 的统计模块（剔除依赖浏览器/ECharts/iframe 沙箱的部分）后，可以在**不改动任何已锁死口径**（按 `local_date` 归属、收支之外不进净额、按币种分列不折算、隐藏项计入、统计只读）的前提下把模块补完整。

## What Changes

- **事实层重构**：统计仓库从「每视图一条固定形状 SQL」改为「可配置粒度的事实读取 + 纯 Dart 派生」。新增四类事实：流量事实（按日 × 流向 × 币种 × 账户 × 分类）、标签事实（标签不能进流量粒度）、逐笔金额分布事实（分位数/Top5 类指标）、每日余额重放事实。
- **统计过滤器**：统计接受与流水列表相同的组合过滤（账户、账户组、分类、分类根、标签三模式、备注关键字、币种），并把列表与统计共用的 SQL 谓词构造从 `DriftTransactionRepository` 私有方法抽成共享构件；统计三条腿分别套用（转入腿匹配目标账户与目标币种）。
- **维度与指标**：账户维度构成、标签维度构成、区间预设与自定义区间、上一期对比与同比环比、派生指标（笔均、最大单笔、日均、中位数、P90、Top5 占比）。
- **明细下钻**：统计中的数字、分类行、趋势柱与图元可跳转到流水列表并预填同一过滤器（只读跳转，复用既有 `LedgerPage(initialFilter:)` 范式）。
- **资产与净值走势**：按账户每日开/收盘余额重放，资产、负债与净值按币种分列，桶内取 `Last` 并前向填充；与 `AccountBalanceReader` 用属性测试证明同值。
- **图表**：引入图表库替换现有自绘条形与占比条；桑基、日历热力、箱线/蜡烛类统计量以自绘呈现；图元点击即下钻。
- **概览仪表盘**：账户页顶部新增可自定义组件区，采用「组件声明数据需求 → 预取并集与依赖闭包 → 参数折叠」的模型，布局可增删、复制、移动、调尺寸与配参数并持久化。
- **隐藏余额**：全局隐私开关，金额在统计与概览中打码。
- **数据库**：`schemaVersion` 6 → 7，新增统计与过滤所需索引，并扩展设置存储（概览布局、统计默认项、隐藏余额）。
- **BREAKING**：`StatisticsRepository` 接口改为事实读取 + 过滤器入参；`TransactionFilter` 新增币种维度；「与流水列表同口径」的定义由「同一期间 + 同一币种」扩展为「同一过滤器 + 同一期间」。
- **文档**：修正 `README.md:269` 与 PRD 的范围冲突；为交互设计与技术架构文档补统计章节。
- **明确不做**：Insights Explorer 自定义查询、自定义图表脚本与 AI 生成、导出与分享、按统计时区重切、跨币种折算、统计页内的任何写路径（编辑、删除、批量）。

## Capabilities

### New Capabilities

- `asset-trends`: 账户余额时间序列与资产、负债、净值走势；每日开/收盘余额的重放口径、负债取负、按币种分列与桶内取值规则。
- `overview-dashboard`: 账户页顶部的可自定义概览组件区；组件类型与数据需求声明、批量预取推导、布局归一化与碰撞压缩、布局编辑与持久化。

### Modified Capabilities

- `statistics`: 新增过滤器、账户与标签维度、自定义区间与区间预设、上一期对比、派生指标、明细下钻、图表类型与图元交互、隐藏余额；并把「与流水列表同口径」的要求扩展到过滤器维度。
- `ledger-transactions`: 流水筛选新增币种维度；流水列表接受来自统计的同一过滤器作为初始筛选。
- `ui-layout`: 统计页的信息架构（分析类型、数据类型、图表类型、排序、范围的选择方式）与账户页概览区域的版面与触控约定。

## Impact

- **代码**：`lib/domain/models/statistics.dart`、`lib/domain/services/statistics_rules.dart`、`lib/domain/models/transaction_filter.dart`、`lib/domain/repositories/statistics_repository.dart`、`lib/data/repositories/drift_statistics_repository.dart`、`lib/data/repositories/drift_transaction_repository.dart`（抽出共享谓词构造）、`lib/data/repositories/account_balance_reader.dart`（对齐重放）、`lib/ui/features/statistics/**`、`lib/ui/features/accounts/**`、`lib/ui/core/**`、`lib/app/ledger_store.dart`。
- **数据库**：`lib/data/database/tables.dart` 与 `app_database.dart` 升版，`drift_schemas/` 快照、`onUpgrade` 迁移与 `test/drift/` 迁移测试同步提交。
- **依赖**：新增一个图表库（`fl_chart` 为候选，需先验证与 Flutter 3.50.1 / `material_ui` 的兼容性）；不引入状态管理、路由或国际化库。
- **测试**：`test/domain`、`test/data`、`test/widget`、`test/drift` 四层；补齐隐藏项与跨时区归属用例，重写查询计划断言，新增「重放余额 == 余额读取器」属性测试。
- **文档**：`docs/where-my-money-prd.md`、`docs/where-my-money-interaction-design.md`、`docs/where-my-money-technical-architecture.md`、`docs/where-my-money-database-design.md`、`docs/frontend-spec.md`、`README.md`。
