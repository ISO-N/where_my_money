# Tasks

## 1. 事实层与过滤器地基

- [ ] 1.1 在 `lib/data/database/tables.dart` 增加 `transactions(local_date, kind)`、`transactions(source_account_id, local_date)`、`transactions(destination_account_id, local_date)` 三个索引与 `AppSettings` 的概览布局、隐藏余额、统计偏好列，把 `AppDatabase.schemaVersion` 提到 7，重新生成 `.g.dart` 与 schema 快照，在 `onUpgrade` 中单事务建索引并补默认值，新增 v6 → v7 迁移测试；验证：`timeout 30s flutter test test/drift/app_database/migration_test.dart` 通过且 `PRAGMA foreign_key_check` 为空
- [ ] 1.2 给 `TransactionFilter` 增加币种维度并在流水列表筛选中生效（跨币种转账按转出或转入币种命中时整笔返回一次）；验证：`timeout 30s flutter test test/data/transaction_repository_test.dart` 中新增的币种筛选用例通过
- [ ] 1.3 把账户、账户组、分类、分类根、标签三模式、备注关键字与币种的 SQL 谓词构造从 `DriftTransactionRepository` 抽成共享纯函数构件，支持按「腿」区分源侧与目标侧映射，并让列表改用它；验证：新增 `test/data/transaction_predicate_test.dart` 覆盖三腿映射与变量顺序，`timeout 30s flutter test test/data/transaction_predicate_test.dart` 通过
- [ ] 1.4 把统计仓库的总览/趋势读取改为可配置粒度的流量事实读取（按 `local_date` × 流向 × 币种 × 账户 × 根分类 × 分类），沿用高低 31 位精确求和，并更新查询计划断言；验证：`timeout 30s flutter test test/data/statistics_repository_test.dart` 通过且三条腿仍命中索引
- [ ] 1.5 在 `StatisticsRules` 中实现账户维度折叠、任意区间分桶（跨度 ≤62 天按日、≤24 个月按月、更长按年）、三级排序（金额 → 显示顺序 → 名称）与占比；验证：`timeout 30s flutter test test/domain/statistics_rules_test.dart` 通过
- [ ] 1.6 补齐统计的隐藏项计入与跨时区归属用例（规则层与事实层各一组）；验证：两个统计测试文件中新增用例通过
- [ ] 1.7 更新 `docs/where-my-money-database-design.md` 的索引与查询计划结论，并修正 `README.md` 中「报表与统计不在首期范围」与 PRD 的冲突；验证：文档差异与实际 schema 一致，README 不再与 `docs/where-my-money-prd.md` 冲突

## 2. 统计视图能力

- [ ] 2.1 实现区间预设（今日、近 7 天、近 30 天、本季、上月）与自定义起止日，并在起始日晚于结束日时拒绝；验证：规则层与视图模型新增用例通过
- [ ] 2.2 让统计读取接受 `TransactionFilter` 并在统计页提供过滤器入口（复用既有筛选页），过滤器作用于全部指标与视图；验证：`timeout 30s flutter test test/data/statistics_repository_test.dart` 与 `timeout 30s flutter test test/widget/statistics_page_test.dart` 中新增用例通过
- [ ] 2.3 新增标签事实读取与标签维度构成（多标签各计一次、「无标签」分组、占比之和可超过百分之百），以及账户维度构成（账户组可展开）；验证：事实层、规则层与页面层新增用例通过
- [ ] 2.4 实现上一期对比（差值与变化率，基期为零时不显示百分比）与趋势同比叠加；验证：规则层与页面层新增用例通过
- [ ] 2.5 新增金额分布事实读取并实现笔均、最大单笔、有流水日均、中位数、P90 与前五大占比，按币种分列，并断言分布事实之和等于流量事实同口径合计；验证：事实层与规则层新增用例通过
- [ ] 2.6 实现明细下钻：总览金额、分类行、账户行、标签行与趋势桶跳转到 `LedgerPage` 并预填同一期间与过滤器，列表展示已生效筛选摘要且可继续修改；验证：`timeout 30s flutter test test/widget/statistics_page_test.dart` 中下钻用例通过，且统计视图内不存在任何写入口
- [ ] 2.7 实现隐藏余额全局开关与 `MoneyText` 掩码模式，笔数、占比与图表形状保持可见；验证：页面层新增用例通过
- [ ] 2.8 实现统计视图偏好（期间、过滤器、指标、维度、排序、图表类型）的持久化与恢复；验证：视图模型与页面层新增用例通过
- [ ] 2.9 重构统计页信息架构为「期间与过滤器 + 分析类型 + 数据类型/维度/排序/图表类型」，窄屏单列、宽屏双栏；验证：窄屏无溢出的页面用例与宽屏双栏用例通过
- [ ] 2.10 在 `docs/frontend-spec.md` 与 `docs/where-my-money-interaction-design.md` 补齐统计页结构、过滤器、下钻与图表交互；验证：文档描述与页面行为一致

## 3. 图表

- [ ] 3.1 做图表库兼容性 spike（Flutter 3.50.1、`material_ui` 约定、点击回调与 `ledgerPageRoute` 衔接），把结论写入 `design.md` 的决策备注；验证：spike 结论明确「采用某库」或「回退自绘」，并记录判断依据
- [ ] 3.2 封装统计图表组件（分类：饼、环、条形；趋势：柱状、折线、面积；资产：折线、柱状），数值全部来自规则层且按币种分别呈现；验证：切换图表类型后金额、笔数与占比不变的页面用例通过
- [ ] 3.3 实现图元点击下钻并保证可点击图元有效触控区不小于 `48dp`、放大字号时坐标标签与图例不裁切；验证：页面层新增用例通过
- [ ] 3.4 实现图表不可用时的文字列表回退与重试入口；验证：页面层新增用例通过

## 4. 资产与净值走势

- [ ] 4.1 实现余额事实读取：按 `(occurred_at_ms, id)` 升序重放全部已提交流水，Dart 侧 `BigInt` 累加，产出每账户每日的期初与期末余额，符号沿用 `BalanceRules`；验证：新增 `test/data/asset_trends_repository_test.dart` 覆盖余额调整、跨币种转账与超出 64 位范围的精确性
- [ ] 4.2 增加「重放期末余额等于 `AccountBalanceReader.balanceOf`」的属性测试；验证：`timeout 30s flutter test test/data/asset_trends_repository_test.dart` 中属性用例通过
- [ ] 4.3 在规则层实现资产、负债与净值（负债取负、按币种分列、隐藏账户计入）与桶内取值（余额类取 `Last`、空桶前向填充、区间起点前的余额作为首桶期初）；验证：`timeout 30s flutter test test/domain/asset_trends_rules_test.dart` 通过
- [ ] 4.4 在规则层实现桶内分布统计量（期初、期末、最小、最大、四分位）与空桶沿用；验证：规则层新增用例通过
- [ ] 4.5 实现资产走势分析页（分析类型入口、图表、期间按保存的本地日期归属、只读）；验证：页面层新增用例通过且查看后账本不变
- [ ] 4.6 在 `docs/where-my-money-technical-architecture.md` 与 `docs/where-my-money-database-design.md` 记录重放口径与「结构看当前时点、走势看重放」的一致性约束；验证：文档与实现一致

## 5. 概览仪表盘

- [ ] 5.1 定义概览组件模型与数据需求声明，实现「按布局求并集、补齐依赖闭包、折叠组件参数」的预取推导纯函数；验证：新增 `test/domain/overview_layout_rules_test.dart` 通过
- [ ] 5.2 实现概览组件（资产汇总、账户余额列表、本月概览、本月支出进度、期间收支与净额、收支趋势、净值走势、支出分类排行、最近流水、交易日历、日历热力），含组件级空态与按币种分列；验证：页面层新增用例通过
- [ ] 5.3 实现布局模型、归一化（丢弃未知类型、缺标识、重复标识、越界尺寸）、碰撞处理与 `AppSettings` 持久化，等于默认布局时不保留多余数据，损坏布局回退默认；验证：规则层与页面层新增用例通过
- [ ] 5.4 实现布局编辑（新增、删除、复制、移动、高度档位、参数配置、未保存改动离开确认），编辑状态不提供账户写入口；验证：页面层新增用例通过
- [ ] 5.5 实现组件下钻（分类排行与交易日历到流水列表、净值走势到统计视图）；验证：页面层新增用例通过
- [ ] 5.6 增加「概览与统计同口径」与「概览只读」用例；验证：新增用例通过
- [ ] 5.7 在 `docs/frontend-spec.md` 与 `docs/where-my-money-interaction-design.md` 记录概览组件区版面、编辑与持久化；验证：文档与页面行为一致

## 6. 集成校验

- [ ] 6.1 运行 `timeout 30s flutter analyze`，确认无新增问题
- [ ] 6.2 按最小范围逐文件运行统计、资产走势、概览、迁移与流水筛选相关测试，确认全部通过
- [ ] 6.3 复核三条口径对齐断言：统计与流水列表（同期间 + 同过滤器）、分布事实与流量事实合计、余额重放与账户余额
- [ ] 6.4 运行 `timeout 30s openspec validate complete-statistics-module --strict --no-interactive` 并通过

## Workflow follow-up

- 变更完成并通过评审后归档：`openspec archive complete-statistics-module`。
- 归档后确认 `openspec/specs/statistics/spec.md`、`openspec/specs/asset-trends/spec.md`、`openspec/specs/overview-dashboard/spec.md` 内容完整，且 `ledger-transactions` 与 `ui-layout` 的修改已并入主规格。
