# Design

## Context

现状（均已核实）：

- 统计仓库只有 `loadSummary(range)` 与 `loadTrend(range)` 两个方法，SQL 形状固定：总览/分类一条三腿 `UNION ALL` 语句，趋势一条按 `local_date` 的原子日聚合语句（`lib/data/repositories/drift_statistics_repository.dart:79,171`）。派生（折叠、补零、占比）在 `StatisticsRules` 纯函数里。
- 口径被规格锁死：按 `local_date` 归属、收支之外不进净额、按币种分列不折算、隐藏项计入、统计只读（`openspec/specs/statistics/spec.md`、`AGENTS.md` §9）。聚合手法统一为 SQL 高低 31 位拆分 + `BigInt` 重组，全仓只有 `account_balance_reader.dart` 与统计仓库两处。
- `TransactionFilter`（账户/账户组/分类/分类根/标签三模式/备注关键字/日期）是现成的维度模型，但 SQL 谓词构造是 `DriftTransactionRepository` 的私有实例方法且硬编码表别名 `t.`，无法套到统计的三条腿上。
- 账户余额没有时间维度：`account_reconciliations` 每账户只有一行覆盖式记录，不存在余额快照序列。资产/负债划分已存在（`AccountType.isLiability`）。
- 索引只有 6 条，没有 `(kind, local_date)`、`currency_code`、`(account, local_date)`；`docs/where-my-money-database-design.md:190` 已核实当前语句命中 `transactions_local_date`，且现有测试用 `EXPLAIN QUERY PLAN` 守住这一点。
- 仓库内没有任何图表组件，趋势柱与占比条为页面内自绘；`pubspec.yaml` 无图表库。
- `LedgerPage` 已接受 `initialFilter`，账户详情、分类管理、标签管理都在用同一范式下钻；`AppSettings` 是单行强类型表，可扩展。
- 参考实现 `reference/ezbookkeeping` 的统计服务端只提供三类原子事实，其余（数据类型、占比、排序、净资产、桶、财年）全部在应用层派生；其资产走势由全量流水重放得出，不读账户余额字段。

## Goals / Non-Goals

**Goals:**

- 把统计读取层改成「可配置粒度的事实读取」，把一切派生（维度、桶、占比、排序、对比、分布指标、净值）留在纯 Dart 规则中，可脱离数据库单测。
- 让统计过滤器与流水列表共用同一套谓词构造与同一套语义，使「同口径」可被机械验证。
- 用流水重放得到资产走势，并证明它与账户余额同口径。
- 图表只负责呈现，数值全部来自规则层；图元点击即下钻。
- 概览组件采用「声明数据需求 → 推导批量读取」的模型，布局可编辑并持久化。
- 一次性完成 `schemaVersion` 6 → 7 的索引与设置扩展，并同步快照、迁移与迁移测试。

**Non-Goals:**

- Insights Explorer 式自定义查询、自定义图表脚本与 AI 生成、导出与分享。
- 按统计时区重切、跨币种折算、统计页内的任何写路径。
- 余额快照表或任何统计预聚合/缓存表。
- 箱线图与蜡烛图渲染（只保留桶内分布统计量）。
- 概览的桌面式多列拖拽栅格（移动端采用单列/两列的简化编辑）。
- 多设备同步、云端设置同步。

## Decisions

### D1 事实层：四类事实 + 纯 Dart 派生

统计仓库改为提供四类事实读取，粒度键固定、派生全部在规则层：

| 事实 | 粒度键 | 用途 |
| --- | --- | --- |
| 流量事实 | `local_date` × 流向 × 币种 × 源账户 × 目标账户 × 根分类 × 分类 | 总览、分类/账户构成、任意分桶趋势、日历、对比 |
| 标签事实 | `local_date` × 流向 × 币种 × 标签（含「无标签」哨兵） | 标签与标签组构成 |
| 金额分布事实 | 逐笔 `(币种, 流向, 金额)` 投影 | 中位数、P90、前五大占比等分布指标 |
| 余额事实 | 账户 × 本地日期 的期初/期末余额（重放） | 资产、负债、净值走势与桶内分布统计量 |

- **为什么不沿用「每视图一条 SQL」**：账户维度、标签维度、任意区间、对比期与派生指标会让语句数量与形状组合爆炸，且每条语句都要重写三腿与过滤器。
- **为什么不照搬 ezBookkeeping 的「全量明细读入内存」**：它靠服务端分页 + 内存累加，代价是十万级明细常驻内存；我们已有精确求和与索引命中的保证，SQL 只需产出最细粒度事实即可。
- 流量事实按日产出，因此任意分桶（日/周/月/季/年/财年）都由规则层折叠，不需要第二类事实。

### D2 过滤器：抽出共享谓词构造器

- 新增一个纯函数构件，输入 `TransactionFilter` 与「腿」标识，输出 SQL 片段与按语句顺序排列的变量；列表与统计共用。
- 三条腿的映射不同：非转账腿与转出腿按 `source_account_id` 与 `currency_code` 匹配账户与币种；转入腿按 `destination_account_id` 与 `destination_currency_code`。
- 账户组与分类根仍先用一条 SQL 展开为 ID 集合；标签三模式沿用 `COUNT(*)` / `EXISTS` / `NOT EXISTS` 写法；备注关键字沿用 `instr`。
- `TransactionFilter` 增加币种维度，使「同口径」在多币种下可表达，也使下钻能预填币种。

### D3 标签维度单独成事实

标签不能进流量事实的粒度（一笔流水最多十个标签，组合会爆炸）。标签事实按「流水 × 标签」展开，另设「无标签」哨兵分组。语义为：同一笔流水命中多个标签时在每个标签下各计一次，因此各行之和可能超过合计，界面需明示。

### D4 分布指标按需读取

中位数、P90、前五大占比需要逐笔金额。分布事实是一条只投影 `(币种, 流向, 金额)` 的读取，仅在用户查看派生指标时发起。规则层在折叠后校验：分布事实的金额之和 SHALL 等于流量事实同口径的合计，偏差即视为实现缺陷。

### D5 资产走势：流水重放，不引入快照

- 一条按 `(occurred_at_ms, id)` 升序的全量读取（可分页或流式消费），Dart 侧用 `BigInt` 累加，产出每账户每日的期初与期末余额。
- 余额变化符号沿用现有 `BalanceRules` / `AccountBalanceReader` 的 delta 语义，余额调整计入所属账户，转账同时影响两侧账户。
- **不新增余额快照表**：那会引入第二条写入路径与第二套资产口径，违反既有约束。
- 与账户余额的一致性用属性测试钉死：重放到当前本地日期的期末余额 SHALL 等于 `AccountBalanceReader.balanceOf`。这样「结构看当前时点、走势看重放」在实现上是两路，在口径上是一套。

### D6 分桶与取值

- 流量类桶内取 `Sum`，余额类桶内取 `Last`；空桶前向填充上一桶的期末余额；区间起点之前已发生的余额作为首桶期初。
- 分桶粒度由区间跨度推导：不超过 62 天按日，不超过 24 个月按月，更长按年；固定期间沿用现有规则。
- 财年按「结束年标号、起始日不允许 2 月 29 日」实现，作为可选维度，不作为默认期间。

### D7 排序

统一三级次序：金额降序 → 已保存显示顺序（`sortOrder`）→ 名称。金额相同时不再依赖 ID 兜底，避免顺序随数据变化抖动。

### D8 图表：引入图表库，数值仍由规则层决定

- 候选 `fl_chart`（饼/环/柱/线/面积/雷达/散点）。落地前先做兼容性 spike：验证 Flutter 3.50.1、`material_ui` 包与 `package:flutter/material.dart` 禁用约定下的可用性，以及图表点击回调与 `LedgerPageRoute` 下钻的衔接。spike 不通过则回退到自绘并只保留条形与占比条。
- 桑基、日历热力与桶内分布统计量用自绘呈现。
- 图表只接收规则层产出的数值结构，不在图表层做任何求和、占比或排序。

### D9 概览：数据需求推导 + 简化布局

- 每个组件声明所需数据种类；应用按当前布局求并集、补齐依赖闭包、把组件参数折叠进读取范围后一次性读取，同一需求只读一次。这套推导是纯函数，直接移植 `reference/ezbookkeeping/src/lib/overview_layout.ts:130-282` 的思路，不移植其 12 列桌面栅格。
- 移动端布局模型为「有序组件列表 + 每项高度档位 + 参数」，编辑操作为新增、删除、复制、上移/下移、切换高度档位与配置参数；归一化（丢弃未知类型、缺标识、重复标识、越界尺寸）与碰撞处理保留其算法思想。
- 布局持久化在 `AppSettings` 扩展列中（JSON 文本 + 版本号），默认值表示「使用默认布局」。

### D10 索引与迁移（schemaVersion 7）

新增索引（仅在 `EXPLAIN QUERY PLAN` 证明必要时保留）：

- `transactions(local_date, kind)`：区间 + 类型的流量事实与趋势读取。
- `transactions(source_account_id, local_date)`、`transactions(destination_account_id, local_date) WHERE destination_account_id IS NOT NULL`：账户过滤与余额重放的账户维度读取。
- `transactions(category_id, local_date)`：分类过滤。

设置扩展：`AppSettings` 增加概览布局、隐藏余额开关与统计视图偏好列。迁移在单个事务内完成，旧行取默认值；同步生成 schema 快照与相邻版本迁移测试。

### D11 下钻：只读导航

统计与概览的下钻统一走 `ledgerPageRoute` + `LedgerPage(initialFilter:)`，预填期间与过滤器；统计视图不新增任何写入口，批量操作仍只在流水模块。

### D12 隐藏余额

全局开关存 `AppSettings`；`MoneyText` 增加掩码模式，笔数、占比与图表形状保持可见。掩码在呈现层完成，不影响任何读取与派生。

### D13 统计页信息架构

顶部为期间与过滤器；下方按分析类型（分类构成 / 收支趋势 / 资产走势）组织，每类分析内选择数据类型、维度、排序与图表类型。窄屏单列、宽屏（`840dp`）双栏。切换选择只重新读取受影响的事实，期间与过滤器保持不变。

### D14 测试策略

- 规则层：期间、归属、维度折叠、分桶、占比、排序、对比、分布指标、净值与桶内统计量，全部纯 Dart 单测。
- 事实层：真实 Drift 库；断言事实粒度、精确求和、三腿映射、查询计划。
- 口径对齐：统计 vs 流水列表（同期间 + 同过滤器）；分布事实之和 vs 流量事实合计；余额重放 vs `AccountBalanceReader`（属性测试）。
- 补齐现有缺口：隐藏项计入、跨时区归属两类用例。
- 页面层：期间与过滤器切换、维度切换、下钻、图表切换数值不变、隐藏余额、概览编辑与持久化。
- 迁移：v6 → v7 相邻版本迁移测试。

### D8 落地备注：图表库 spike 结论（采用 fl_chart）

spike 在 Flutter 3.50.1 + `material_ui` 约定下完成，结论为**采用 `fl_chart` 1.3.2**：

- 依赖解析与 `flutter pub get` 通过，`fl_chart` 只依赖 Flutter SDK 与 `equatable`，没有引入状态管理、路由或国际化库。
- 在只 `import 'package:material_ui/material_ui.dart';` 的文件里可以正常构建 `PieChart` / `LineChart` / `BarChart`，因此不破坏「不直接 import `flutter/material.dart`」的约定。
- `PieTouchData.touchCallback` 能拿到被点中的 `touchedSectionIndex`，`BarTouchData` 的 `spot.touchedBarGroupIndex` 与 `LineTouchData` 的 `lineBarSpots` 同样可定位桶，可直接接 `ledgerPageRoute` 做下钻。
- 两处实测约束已写进实现：饼图与环图必须显式给 `centerSpaceRadius`（默认 `infinity` 会按尺寸自动留洞，触控几何变得不可预测），并且点击点必须落在扇区内且不在扇区边界上（`Path.contains` 对边界返回 false）。

因此图表全部由 `fl_chart` 渲染（饼、环、柱状、折线、面积），「条形」与图例、文字列表由普通组件绘制；桑基、日历热力与桶内分布统计量按原设计自绘。图表只接收规则层产出的数值，点击区域按每点 `48dp` 横向滚动排列，保证不小于 `48dp` 的有效触控区。

## Risks / Trade-offs

- **图表库与 Flutter 3.50.1 / `material_ui` 不兼容** → 先做 spike；不通过则回退自绘，规格不变（规格只约束图表类型与数值一致性，不约束实现）。
- **事实粒度爆炸**（日期 × 流向 × 币种 × 账户 × 分类）→ 标签单独成事实；分布指标按需读取；必要时按所选维度裁剪粒度键。
- **新增索引抬高写入成本** → 只保留经查询计划证明必要的索引；每条索引都要有对应断言。
- **重放与账户余额漂移** → 共用同一 delta 语义来源 + 属性测试；漂移即测试失败。
- **不折算导致净值与派生指标按币种分列** → 这是既有口径的必然结果，界面需明确呈现多条序列而非单一数字。
- **变更体量大** → tasks 按「事实层 → 维度与下钻 → 图表 → 资产走势 → 概览」分层，每层可独立验证与提交。
- **设置列膨胀与布局 JSON 演进** → 布局带版本号并做归一化，未知字段回退默认。

## Migration Plan

1. 修改 `tables.dart`（索引与 `AppSettings` 新列），提高 `AppDatabase.schemaVersion` 至 7。
2. 重新生成 `.g.dart`，运行 `drift_dev make-migrations` 生成快照与步骤。
3. 在 `onUpgrade` 中用 `Migrator.runMigrationSteps` 在单个事务内建索引并为设置行补默认值；提交前执行 `PRAGMA foreign_key_check`，最后写 `PRAGMA user_version`。
4. 增加 v6 → v7 迁移测试，旧数据由 `test/support/v6_fixture.dart` 提供。
5. 结构、快照、生成文件、迁移与测试一起提交。
6. 回滚：不提供降级迁移。旧版本应用打开更高 `user_version` 的账本时按既有 `versionTooNew` 处理，需在发布说明中标注。

## Open Questions

- 图表库最终选型在 spike 之后确定（`fl_chart` 为首选候选）。
- 概览组件的最终集合与默认布局在实现阶段按可用数据事实收敛。
- 统计视图偏好存 `AppSettings` 新列还是独立键值表，取决于偏好项数量，实现阶段确定。
