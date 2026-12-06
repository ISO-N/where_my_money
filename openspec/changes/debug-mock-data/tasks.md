# Tasks

## 1. 生成规则（纯 Dart）

- [ ] 1.1 新增 `lib/domain/models/mock_data_config.dart`：6 项候选账户清单（类型、币种、信用卡额度与账单日）、时间范围枚举（近 30 天 / 近 90 天 / 近 1 年 / 自定义）、四类流水权重、笔数上下限。验证：`timeout 30s flutter analyze` 无新增问题。
- [ ] 1.2 新增 `lib/domain/services/mock_data_rules.dart`：未勾选类型的权重按比例并回已勾选类型、金额按币种精度与 `kMaxMinorAmount` 取值、发生时刻在区间内按日撒点、CNY 与 USD 的近似换算。验证：新增 `test/domain/mock_data_rules_test.dart`，覆盖权重归一后总数守恒、金额落在币种精度与上限内、时间落在区间内、跨币种两侧量级合理；`timeout 30s flutter test test/domain/mock_data_rules_test.dart` 通过。
- [ ] 1.3 配置校验：笔数 1–2000、自定义起始日不得晚于结束日、至少勾选一个账户与一种流水类型；违规时给出可直接展示的中文字段错误。验证：同文件补校验用例并通过。

## 2. 账户与分类准备

- [ ] 2.1 编排用例读账本并按（类型, 币种, 未隐藏）复用第一个匹配账户，缺失才调用 `createAccount` 新建（名称 `模拟-<组合名>`）。验证：新增 `test/data/mock_data_prepare_test.dart`，断言已有可见账户被复用且账户计数不变、缺失组合被新建且类型币种正确；`timeout 30s flutter test test/data/mock_data_prepare_test.dart` 通过。
- [ ] 2.2 「模拟账户组」开关：仅把本次新建的账户放入该组，复用账户的 `groupId` 保持不变；重复执行不产生第二个同名组。验证：同上文件补用例。
- [ ] 2.3 分类准备：仅当该流水类型下 `selectableCategories` 为空时调用 `importPresets`，否则只读取不复用写入。验证：同上文件断言空字典时分类数增加、已有字典时分类的名称层级顺序与隐藏状态前后一致。

## 3. 待提交项与整批提交

- [ ] 3.1 把规则产物适配成 `BatchPendingItem`：`itemKey` 用 `mock-<序号>`、`joinSequence` 单调递增、金额与目标余额文本按币种精度格式化、两侧币种精度快照取自币种表。验证：新增 `test/domain/mock_data_batch_items_test.dart`，断言每项字段齐全自洽（转账双方不同账户、余额调整不带分类、收支带可用分类）；`timeout 30s flutter test test/domain/mock_data_batch_items_test.dart` 通过。
- [ ] 3.2 编排提交：走 `store.batch.commitInsert`；返回 `needsConfirmation` 且无 issues 时，带 `BatchInsertConfirmation.of(preview)` 自动再提交一次。验证：新增 `test/data/mock_data_generate_test.dart`，断言含余额调整的配置最终提交成功且调整与其余流水同时存在。
- [ ] 3.3 失败整批回滚：构造一批含不合规项（引用已隐藏分类）的请求，断言流水计数、账户余额与对账复核标记均未变化。验证：同上文件补用例并通过。

## 4. 设置入口与页面

- [ ] 4.1 `SettingsPage` 增加 `bool? debugTools`（取值 `debugTools ?? kDebugMode`）与「模拟数据」入口（稳定 Key `settingsMockData`），落在「系统与更新」卡尾部。验证：新增 `test/widget/settings_mock_data_entry_test.dart`，断言 `debugTools: true` 时入口存在且可进入、`debugTools: false` 时入口不存在而其余入口不变；`timeout 30s flutter test test/widget/settings_mock_data_entry_test.dart` 通过。
- [ ] 4.2 新增 `lib/ui/features/settings/views/debug_mock_data_page.dart` 与对应 `view_models/` 状态类：`FormScaffold` 四组参数各一个 `FormSection`，底部唯一「生成」按钮，`submitting` 期间禁止提交与离开。验证：新增 `test/widget/debug_mock_data_page_test.dart`，断言默认值、笔数越界与日期倒置阻止生成。
- [ ] 4.3 转账置灰：勾选结果可用账户少于两个时转账选项不可选并说明原因。验证：同文件用例断言置灰态文案与恢复可选的时机。
- [ ] 4.4 生成后续：成功提示本次笔数、参数保留可再次生成；切到流水分区后列表包含新数据。验证：同文件用例，基于 `openTestLedger()` 断言生成前后流水条数差与提示文案。
- [ ] 4.5 文档：`docs/frontend-spec.md` 的设置页清单补该入口，`docs/where-my-money-interaction-design.md` 补页面路径。验证：两份文档内可检索到入口与页面路径。

## 5. 集成校验

- [ ] 5.1 用单个用例实测 2000 笔生成耗时；若明显超过约 2 秒，把上限降到 1000 并同步修改规格与常量。验证：`timeout 30s flutter test test/data/mock_data_generate_test.dart --plain-name "<性能用例名>"` 记录耗时。
- [ ] 5.2 `timeout 30s flutter analyze` 通过。
- [ ] 5.3 `timeout 30s openspec validate debug-mock-data --strict --no-interactive` 通过。
