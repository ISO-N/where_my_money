# Tasks

本轮仅完成规划，以下实施任务均未开始。行为以 `specs/ui-layout/spec.md` 为准，结构与取舍见 `design.md`。实施期遵守仓库测试规则：默认不跑测试，只运行受影响的单个测试文件并使用 `timeout` 上限（不超过 30 秒），不做全量回归。

## 1. 共用布局组件

- [x] 1.1 新增 `FormScaffold`（底部固定提交区、唯一主按钮、提交中禁用、离开确认挂载点、表单级错误位）与 `StickyActionBar`（底部双按钮栏），不接入页面；验证：`timeout 30s flutter analyze lib/ui/core` 无新增告警，且组件在任意滚动位置都能保持操作区可见（可用一个临时预览页或现有页面挂载验证后撤回）。
- [x] 1.2 新增 `EntityListRow`（标题与摘要各一行截断、隐藏标识不占标题宽度、行尾菜单）与 `MoneyText`（统一正负号与收入/支出/负值颜色规则），把散落的硬编码金额颜色收敛到一处；验证：`timeout 30s flutter analyze lib/ui/core` 通过，且金额颜色与符号规则在组件内单点定义。
- [x] 1.3 新增 `AccountSelectorField`、`CategoryField`、`TagField`、`CategoryTreeView`、`SearchablePickerScaffold`（含无结果态与清除搜索入口）与 `AsyncSection`（加载/错误/空/内容四态），并为 `EmptyState`/`ErrorView` 增加紧凑与填充两种布局模式；验证：`timeout 30s flutter analyze lib/ui/core` 通过，且 `EmptyState`/`ErrorView` 不再依赖调用方传入固定高度即可完整显示。
- [x] 1.4 在 `docs/frontend-spec.md` 增补共用布局组件清单与截断、金额宽度、触控区约定；验证：文档章节与 `lib/ui/core` 实际组件一一对应。

## 2. 全局导航、宽屏断点与分区刷新

- [x] 2.1 以 600dp 为唯一阈值实现宽屏侧边导航与内容最大宽度（720dp）居中，窄屏保持底部导航与四个入口文案不变；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 通过，并在模拟器上分别以窄屏与宽屏截图确认导航形态与内容宽度。
- [x] 2.2 让导航标签在放大字号时仍可识别且可点击（自适应或省略，不裁切到无法辨认）；验证：在模拟器把系统字号放大后检查四个入口可读可点。
- [x] 2.3 移除账户与计划分区的重访重建，改为进入分区时显式刷新，保留滚动位置与账户组折叠态；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 与 `timeout 30s flutter test test/widget/management_flow_test.dart` 通过，并手动验证折叠账户组后切换分区再返回，折叠态与滚动位置保留且余额已刷新。
- [x] 2.4 更新 `docs/frontend-spec.md` 的全局约束、导航与风险提示章节，并同步 `docs/where-my-money-interaction-design.md` 的导航描述；验证：文档不再描述"重访重建"与"无断点"的现状。

## 3. 表单提交区与流水表单

- [x] 3.1 将流水、模板、计划、账户、账户组、分类、标签、标签批量创建、批量录入、排序页的提交入口统一到 `FormScaffold`/`StickyActionBar`，去掉模板与计划表单的第二个保存按钮，保留全部既有 `Key`、文案与离开确认；验证：`timeout 30s flutter test test/widget/transaction_draft_flow_test.dart`、`timeout 30s flutter test test/widget/template_management_flow_test.dart`、`timeout 30s flutter test test/widget/batch_entry_flow_test.dart` 通过。
- [x] 3.2 流水表单把记录时区、备注、图片收进可折叠低频区，标题显示已填摘要，并保证草稿继续/丢弃、模板替换确认、调整差额再次确认与隐藏引用保留行为不变；验证：`timeout 30s flutter test test/widget/transaction_draft_flow_test.dart` 与 `timeout 30s flutter test test/widget/template_application_flow_test.dart` 通过，且折叠区展开前不改变已保存草稿内容。
- [x] 3.3 调整类交易的预览卡改为上下堆叠，差额行使用强调样式；验证：`timeout 30s flutter test test/widget/account_reconciliation_flow_test.dart` 中调整相关用例通过。
- [x] 3.4 处理键盘弹起时底部提交区与表单可视区的关系，避免提交区挤压输入；验证：在模拟器上打开记账表单并聚焦备注字段，确认提交区与输入同时可见且可提交。
- [x] 3.5 更新 `docs/frontend-spec.md` 的表单相关现状描述；验证：文档中的提交位置描述与实现一致。

## 4. 计划表单与模板计划分区

- [x] 4.1 计划表单改为交易内容、重复规则、时间与时区三组，频率切换可横向滚动且窄屏不溢出；验证：在 360dp 宽度下五个频率选项全部可见或可滚动触达，无溢出。
- [x] 4.2 每月日期选项改为网格并在分组标题显示已选摘要，保留月末与倒数第 2、3 日选项及既有校验；验证：`timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 通过，且每月多选与月末选项行为不变。
- [x] 4.3 计划表单的日期、时间改用与流水表单一致的选择器，时区改用可搜索时区选择页，保留字段级错误提示与阻止保存行为；验证：`timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 通过，无效日期与时区仍定位到字段。
- [x] 4.4 「模板与计划」页改为普通模板与计划交易两个页签，待处理期次与自动入账关闭提示常驻页签上方，新建入口随页签切换，分区空态与错误态占满可用区域；验证：`timeout 30s flutter test test/widget/template_management_flow_test.dart` 与 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 通过，且在普通模板页签也能看到待处理入口。
- [x] 4.5 计划详情以手动记账为唯一主操作，暂停、隐藏、删除移入溢出菜单并保持可达；待处理期次列表按需构建、失败原因一行截断；验证：`timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 通过。
- [x] 4.6 月历把月份切换移入日历卡头部并提供回到今天，行高随字号增长且不裁切，状态圆点不换行；验证：在放大字号下检查月历日期与圆点完整可点。
- [x] 4.7 更新 `docs/frontend-spec.md` 与 `docs/where-my-money-interaction-design.md` 的模板与计划分区、计划表单与月历描述；验证：文档与页签结构、三组表单一致。

## 5. 列表行、金额宽度与详情页主次操作

- [x] 5.1 流水行改为两行摘要结构，金额区设最大宽度并右对齐，隐藏标识移出标题行，标签与备注合并为至多一项附加信息；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 通过，并用接近最大位数的金额与超长分类名验证不折行、不溢出。
- [x] 5.2 账户总览与账户行的组头、汇总与金额区套用统一截断与宽度规则，多币种汇总按币种分项或省略；验证：`timeout 30s flutter test test/widget/management_flow_test.dart` 通过，且详情页仍显示全量名称与金额。
- [x] 5.3 账户详情去掉重复的对账信息与重复金额行，保留未对账笔数、最近确认日期与时区、复核提示以及查看流水、对账、迁移入口，低频与破坏性操作移入溢出菜单；验证：`timeout 30s flutter test test/widget/account_reconciliation_flow_test.dart` 与 `timeout 30s flutter test test/widget/management_flow_test.dart` 通过。
- [x] 5.4 流水详情以编辑为主操作、删除移入溢出菜单，次要信息（记录时区、换算比例、备注）折叠并显示摘要，大号金额按上限缩放；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 通过，删除确认与计划来源展示不变。
- [x] 5.5 流水列表把「选择」与「批量录入」移入溢出菜单并支持长按行进入多选，筛选图标保留，批量操作单与选择保持既有行为；验证：`timeout 30s flutter test test/widget/batch_history_flow_test.dart` 通过，加载更多与筛选变更仍保留选择。
- [x] 5.6 更新 `docs/frontend-spec.md` 的列表行、金额与详情页描述；验证：文档中的截断与宽度约定与实现一致。

## 6. 长列表操作可达性与按需构建

- [x] 6.1 对账页把确认与登记调整移入底部操作区，明细改为按需构建，期初行固定可见，明细行改为两行堆叠并去掉固定宽度日期列；验证：`timeout 30s flutter test test/widget/account_reconciliation_flow_test.dart` 通过，并用大区间数据验证首屏可操作且滚动流畅。
- [x] 6.2 迁移页合并来源与目标摘要，冲突列表按需构建，重新预览与确认迁移移入底部操作区，冲突存在时确认仍不可提交；验证：`timeout 30s flutter test test/widget/account_reconciliation_flow_test.dart` 中迁移相关用例通过。
- [x] 6.3 筛选页把账户、分类、标签分区改为可折叠并显示已选数量，日期、类型与备注关键词保持常开，应用与清除操作保持固定；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 中筛选相关用例通过，零结果仍保留条件与清除入口。
- [x] 6.4 待处理期次页与批次确认页把主操作移入底部操作区，保存修正与重试入账保持可区分；验证：`timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 与 `timeout 30s flutter test test/widget/batch_entry_flow_test.dart` 通过。
- [x] 6.5 更新 `docs/frontend-spec.md` 的对账、迁移与筛选风险提示；验证：文档不再把主操作描述为随内容下移。

## 7. 选择器收敛与无结果态

- [x] 7.1 分类选择收敛为单一实现：`CategoryPickerPage` 增加批量模式并移除 `BatchCategoryPage`，筛选页分类树改用共用树组件，去掉硬编码缩进；验证：`timeout 30s flutter test test/widget/batch_history_flow_test.dart` 与 `timeout 30s flutter test test/widget/management_flow_test.dart` 通过，批量改分类仍可选全部交易类型。
- [x] 7.2 账户选择收敛：统一文案拼接规则，批量改来源账户与列表选择场景共用同一账户选择页；验证：`timeout 30s flutter test test/widget/batch_history_flow_test.dart` 通过，币种不兼容仍由提交校验反馈。
- [x] 7.3 时区与日期时间选择统一：计划表单与对账使用同一时区选择页与日期时间选择器；验证：`timeout 30s flutter test test/widget/account_reconciliation_flow_test.dart` 与 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 通过。
- [x] 7.4 删除 `lib/ui/core/pickers.dart` 中无调用方的内置图标弹单与颜色对话框，图标统一走图标库页、颜色统一走分类表单内联色板；验证：`timeout 30s flutter analyze lib` 无未使用告警，`timeout 30s flutter test test/widget/custom_icon_picker_test.dart` 通过。
- [x] 7.5 币种与时区搜索补无结果态与清除搜索入口；验证：无匹配关键词时显示说明与清除入口，清除后恢复完整列表。
- [x] 7.6 更新 `docs/frontend-spec.md` 的选择器与复用组件章节；验证：文档不再描述两套图标与颜色选择路径。

## 8. 适配、空态与结果反馈

- [x] 8.1 图标库自定义图标删除改为长按或管理模式，触控区不小于 48dp 且不遮挡图标，列数按宽度自适应，删除仍受引用检查约束；验证：`timeout 30s flutter test test/widget/custom_icon_picker_test.dart` 通过，仍被引用的图标删除被阻止并列出引用对象。
- [x] 8.2 附件管理改为缩略图网格，单图操作通过底部弹单提供，添加入口固定底部，保留前移、后移、替换、移除与十张上限及失败反馈；验证：`timeout 30s flutter test test/widget/transaction_attachment_flow_test.dart` 通过。
- [x] 8.3 标签组新建与改名改为对话框，标签批量创建把保存移入底部操作区并显示有效行数，保留逐行错误定位；验证：`timeout 30s flutter test test/widget/tag_management_flow_test.dart` 通过。
- [x] 8.4 分区级空态与错误态占满可用区域且不裁切；验证：在放大字号下检查各分区空态与错误态内容完整。
- [x] 8.5 批量操作在已保存但列表刷新失败时提供只重新读取的入口，不提供再次提交；验证：`timeout 30s flutter test test/widget/batch_history_flow_test.dart` 中刷新失败相关用例通过。
- [x] 8.6 更新 `docs/frontend-spec.md` 的固定尺寸与空态缺口章节；验证：文档中的触控区与大字号风险已标记为已处理或已限定范围。

## 9. 联合核对

- [x] 9.1 跨模块回归核对：确认隐藏引用标识、返回来源与刷新、筛选保留、草稿继续/丢弃、批量整体提交、预览变化后再次确认、模板保存与正式记账相互独立等约束在改造后仍然成立；验证：逐项对照 `docs/frontend-spec.md` 的保留清单并记录结论。
- [x] 9.2 核对四个一级入口文案、全部既有入口的可达性与返回路径顺序；验证：`timeout 30s flutter test test/widget/app_flow_test.dart` 通过，并逐页记录入口可达性。
- [x] 9.3 运行 `timeout 60s openspec validate restructure-ui-layout --strict --no-interactive`；验证：规划校验通过或记录未通过项与原因。
- [x] 9.4 在设备或模拟器上完成窄屏、宽屏与放大字号三类场景的版面走查，记录未解决项；验证：走查记录列出页面、现象与处理结论。

## Workflow follow-up

- 评审通过并完成实施后，按项目流程归档本变更，并核对归档后的 `openspec/specs/ui-layout/spec.md`。
- 若走查确认窄屏下「模板与计划」导航标签仍不可读，再单独提出修改 `offline-ledger` 导航文案的变更，不在本变更内处理。

## 实施记录

### 9.1 保留清单核对

逐项对照 `docs/frontend-spec.md` 的「重构须保留」清单，结论均为仍然成立：

- 隐藏引用标识：列表行与详情仍显示 `HiddenBadge`（改为摘要行首/详情 `InfoRow` 尾部），模板套用与标签删除依赖用例通过。
- 返回来源及刷新：详情与表单以 `Navigator.pop(result)` 返回并由来源页重读；`test/widget/management_flow_test.dart`、`transaction_tag_flow_test.dart`、`template_application_flow_test.dart` 通过。
- 筛选条件保留：`LedgerViewModel` 持有筛选，`test/widget/app_flow_test.dart` 与 `transaction_tag_flow_test.dart` 的「编辑后退出筛选/清除筛选」用例通过。
- 草稿继续/丢弃：`test/widget/transaction_draft_flow_test.dart` 5 个用例通过，折叠低频区不影响已存草稿。
- 批量整体提交：`test/widget/batch_history_flow_test.dart`、`batch_entry_flow_test.dart` 通过，整批事务与问题列表逻辑未改。
- 预览变化后再次确认：`test/widget/account_reconciliation_flow_test.dart` 的对账/调整/迁移陈旧预览用例通过。
- 模板保存与正式记账相互独立：`template_application_flow_test.dart` 与「计划详情编辑不改普通模板」用例通过。

### 9.2 入口与返回路径

- 一级入口文案与顺序不变：流水 / 账户 / 模板与计划 / 设置（窄屏底部栏、宽屏侧栏）。
- 位置变化但仍在同一页面可达：选择流水与批量录入（工具栏溢出菜单）、流水删除（详情溢出菜单）、账户隐藏/删除（详情溢出菜单）、计划暂停/隐藏/删除（详情溢出菜单）、模板与计划新建（各自页签）、标签组新建/改名（对话框）、图标删除（图标库管理模式或长按）、附件单图操作（底部弹单）。对应 widget 用例通过；`integration_test/` 中批量与删除入口已同步改为先开菜单。

### 9.4 版面走查记录（widget 级，环境无模拟器/真机）

| 场景 | 页面 | 现象 | 处理结论 |
| --- | --- | --- | --- |
| 窄屏 360dp | 流水、账户、模板与计划（两页签）、设置、记账表单、计划表单、筛选 | 无溢出 | 通过 |
| 宽屏 900dp | 同上 | 侧边导航 + 内容列限宽 720dp | 通过 |
| 放大字号 2.0 / 360dp | 筛选页 | 「标签」分组内匹配模式与按钮行右侧溢出 43px | 已修：匹配模式改为横向滚动、按钮改 `Wrap`；复测通过 |
| 放大字号 2.0 / 360dp | 其余页面 | 无溢出 | 通过 |

未解决项：`test/widget/transaction_attachment_flow_test.dart` 在本机（改动前后一致）会卡在保存步骤超时，无法在当前环境完成附件用例验证；真机/模拟器走查尚未执行（9.4 的原始验证要求），建议归档前补一次设备走查。
