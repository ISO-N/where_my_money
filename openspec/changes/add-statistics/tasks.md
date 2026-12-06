# Tasks

## 1. 领域规则与口径

- [x] 1.1 新增 `lib/domain/models/statistics.dart`：期间枚举（月/年/全部）、指标枚举（收入/支出/流入流出/余额变动）、总览/分类/趋势的结果模型与币种组模型；运行 `timeout 30s flutter analyze` 确认无类型错误
- [x] 1.2 新增 `lib/domain/services/statistics_rules.dart` 的期间解析：月/年解析为起止本地日期闭区间，全部期间无界；月末长度复用领域层已有的 `daysInMonth`，缺公开入口时提到共享位置而不是复制第二份；用 `test/domain/statistics_rules_test.dart` 覆盖闰年二月、30 日月、跨年边界，`timeout 30s flutter test test/domain/statistics_rules_test.dart`
- [x] 1.3 在同一规则文件实现口径归类：`kind` 到指标一对一，净额等于收入减支出且不含转账与余额调整，转账源侧金额归源币种、目标侧金额归目标币种；测试覆盖四类流水混合期间的净额与笔数，`timeout 30s flutter test test/domain/statistics_rules_test.dart`
- [x] 1.4 实现趋势分桶与补零：按月按日、按年按月、全部按年，无流水的桶补零；测试覆盖年视图十二桶含空月、月视图三十一天、跨年序列连续，`timeout 30s flutter test test/domain/statistics_rules_test.dart`
- [x] 1.5 实现币种组排序与占比计算：金额绝对值降序、同额按币种代码升序；占比逐行四舍五入到 0.1% 且不做总和修正；测试断言各行之和可为 100.1% 且原样保留，`timeout 30s flutter test test/domain/statistics_rules_test.dart`
- [x] 1.6 更新 `docs/where-my-money-prd.md`：把报表从「核心功能稳定后再评估」移入首期范围表，补一组 `ST-xx` 需求编号并写明按币种分列不折算、转账与余额调整单列两条口径；对照统计规格逐条核对编号覆盖无遗漏

## 2. 只读聚合仓库

- [x] 2.1 在 `lib/domain/repositories/statistics_repository.dart` 定义只读接口与快照模型：按期间取总览、取分类构成（含根分类与子分类两级）、取按日趋势；接口不含任何写入方法，`timeout 30s flutter analyze` 通过
- [x] 2.2 实现 `lib/data/repositories/drift_statistics_repository.dart` 的总览与分类查询：单条 `GROUP BY` 语句，按指标与币种分组，用 `COALESCE(c.parent_id, c.id)` 归一根分类，一次返回根与子两级；用 `test/data/statistics_repository_test.dart` 覆盖四类流水混合、跨币种转账在两币种各组一次、直接引用父分类与引用子分类归入同一根，`timeout 30s flutter test test/data/statistics_repository_test.dart`
- [x] 2.3 实现趋势查询：`GROUP BY local_date` 的原子日粒度聚合，折叠与补零交给 1.4 的规则层；测试覆盖同一日多笔合并、跨月跨年边界，`timeout 30s flutter test test/data/statistics_repository_test.dart`
- [x] 2.4 精确求和沿用 31 位 hi/lo 半段拆分，重组用 `BigInt`；补一个属性测试对随机生成的流水集合比较仓库聚合结果与 `Money.sumBig` 的逐笔累加结果一致，`timeout 30s flutter test test/data/statistics_repository_test.dart --plain-name "精确求和"`
- [x] 2.5 对总览、分类、趋势三条语句执行 `EXPLAIN QUERY PLAN`，确认区间筛选命中 `transactions_local_date` 且未出现全表扫描；把结论追加到 `docs/where-my-money-database-design.md` §6「查询与索引」；若确有索引缺口，只记录结论并在交付说明中提议单独的迁移变更，不在本次擅自新增索引

## 3. 装配、视图模型与页面

- [x] 3.1 在 `lib/app/ledger_store.dart` 注入统计仓库并暴露给页面；`timeout 30s flutter analyze` 通过且应用可启动进入账户页
- [x] 3.2 新增 `lib/ui/features/statistics/view_models/statistics_view_model.dart`：页面级 `ChangeNotifier`，持有期间与分类构成所选指标，加载中/错误/空态状态，切换期间用自增请求序号丢弃过期结果；单测覆盖快速连续切换后只保留最后一次结果
- [x] 3.3 新增 `lib/ui/features/statistics/views/statistics_page.dart`：总览卡片（收入/支出/净额 + 笔数 + 币种组）、分类构成（根分类列表可展开子分类、占比条）、收支趋势（期间分桶序列）；复用 `MoneyText`、`AsyncSection`、`EmptyState`、`ErrorView` 与 `ContentWidth`，不新造同构组件
- [x] 3.4 在 `lib/ui/features/accounts/views/accounts_page.dart` 顶部加入统计入口，跳转 `Navigator.push(MaterialPageRoute)`；确认一级导航仍是四项且文案顺序不变
- [x] 3.5 写 `test/widget/statistics_page_test.dart` 覆盖：默认本月、切换到按年、切到全部、单币种不显示币种标题、多币种分组成列、当月无流水的零值空态提示、分类根展开后显示子分类；`timeout 30s flutter test test/widget/statistics_page_test.dart`
- [x] 3.6 更新 `docs/frontend-spec.md` 的页面与组件清单，补统计页条目：入口位置、区域与优先级、期间切换与分类展开交互、空态与错误反馈；对照 3.3/3.4 的实际实现核对描述无出入

## 4. 集成验收

- [x] 4.1 端到端核对同口径：构造含收入、支出、转账（含跨币种）与余额调整的账本，逐项比对统计页某月的支出合计与在流水列表按该月筛选的支出之和、转账在两个币种组的金额、余额调整不进入净额；任一不符即为未完成
- [x] 4.2 只读性核对：打开统计并切换全部期间后返回流水列表与账户页，确认流水条数、各账户余额与对账状态均未变化
- [x] 4.3 运行 `timeout 30s openspec validate add-statistics --strict --no-interactive`，确认规格、设计与任务全部通过严格校验

## Workflow follow-up

- 实施完成并通过评审后归档本变更，归档前确认 `docs/where-my-money-prd.md`、`frontend-spec.md`、`where-my-money-database-design.md` 三处文档已与实现一致。
- 若 2.5 记录了索引缺口，归档后单独提一个迁移变更补齐索引，不与本变更合并。
