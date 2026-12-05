# Tasks

本轮仅产出规划，以下实施任务均未开始。行为以七份增量规格为准，接口和事务边界见 `design.md`；拟新增的测试文件随对应任务一起落地。所有测试必须使用 `timeout <N>s <测试命令>`，`<device-id>` 在实施时替换为实际 Android 设备标识。

## 1. 模板领域与共享校验

- [x] 1.1 增加普通模板、可编辑输入、预填副本及 Repository 领域契约，明确仅收入/支出/转账、金额各侧币种审阅值及最终标签集合。新增 `test/domain/template_rules_test.dart`，运行 `timeout 300s flutter test test/domain/template_rules_test.dart` 验证空白名称拒绝、同名独立身份、0/2/3 位币种、正金额及上限、同币种等额和跨币种双金额规则。
- [x] 1.2 从 `TransactionRules` 和标签校验中提取无副作用的共享字段与“按角色保留引用”规则，保留原流水/调整适配接口；模板编辑仅保留当前已保存引用，新流水始终无历史豁免。运行 `timeout 300s flutter test test/domain/template_rules_test.dart test/domain/rules_test.dart test/data/transaction_tag_links_test.dart test/data/batch_insert_test.dart` 验证父级隐藏、新引用失效、原隐藏项保留、十标签去重上限及原单笔/批量行为。
- [x] 1.3 在技术架构的交易校验部分记录模板维护与流水提交的职责、只读预填及类型切换清理规则；对照领域契约与 `transaction-templates` 各字段场景核对，确认文档不把模板保存描述为流水提交或增加调整模板。

## 2. v5 结构与原子迁移

- [x] 2.1 增加 `transaction_templates`、`template_tags` 的 Drift 表、FK、交易类型/金额/目标侧约束及排序和反向依赖索引，使用 `timeout 300s dart run drift_dev make-migrations` 生成并提交 v5 schema、`.g.dart`、相邻版本迁移助手及测试 schema，并填写 v4→v5 结构升级步骤。运行 `timeout 300s flutter test test/drift/app_database/migration_test.dart` 验证新建库结构、模板端级联、被引用端限制删除及结构与快照一致。
- [x] 2.2 扩展既有版本升级兼容性验证，增加含附件、草稿、自定义图标和对账数据的 v4 fixture。运行 `timeout 300s flutter test test/drift/app_database/migration_test.dart` 验证 v4→v5、v1/v2/v3→v5 保留旧身份、币种/金额/时区、媒体可读性、草稿原文和批次键、设置、账户修订及复核，新模板集合为空。
- [x] 2.3 在模板表创建、关联/索引创建和最终引用检查阶段增加迁移故障注入；运行 `timeout 300s flutter test test/drift/app_database/migration_test.dart` 验证结构、数据及 `user_version` 整体回滚，外键恢复启用，原文件可重开并重试，更高版本仍不被写入。
- [x] 2.4 同步数据库设计 §3/§6/§7 的实际模板约束、索引、v5 增量和回滚边界；按已生成 schema 与迁移步骤逐项核对，不新增计划表、不改写旧媒体及草稿，也不把当前规划写成已部署版本。

## 3. 模板持久化与套用准备

- [x] 3.1 实现模板 Repository 的列表/详情快照装配、新建及编辑，在一次共享队列事务内重读引用、保存字段并替换最终标签。新增 `test/data/transaction_template_repository_test.dart`，运行 `timeout 300s flutter test test/data/transaction_template_repository_test.dart` 验证三类模板往返、类型切换、动态引用名、原隐藏引用保留、新引用失效拒绝、币种审阅变化拒绝，断言流水/余额/账户修订/对账状态完全不变。
- [x] 3.2 实现模板排序、隐藏恢复及确认后的删除，排序校验包含隐藏项的完整 ID 集合，删除仅级联自身标签关联。运行 `timeout 300s flutter test test/data/transaction_template_repository_test.dart` 验证新增追加、稳定顺序、隐藏子集、恢复原身份、同名项独立、标签替换/删除/重排中途故障整体回滚及文件账本关闭重开。
- [x] 3.3 实现只读 seed 准备及明确丢弃旧新建草稿后的套用协调；事务内复查模板可选状态和用户确认的草稿版本，使用无排队辅助层清理该槽，不嵌套公开 Repository 排队。新增 `test/data/template_application_test.dart`，运行 `timeout 300s flutter test test/data/template_application_test.dart` 验证只读准备零账面影响、隐藏引用保留为待修正项、模板失效或草稿变更/删除失败保留旧槽及图片，不丢弃其他草稿或共享文件。
- [x] 3.4 更新技术架构中模板读写、一次入队、预填副本和草稿选择顺序的说明；对照 Repository 与协调接口核对错误返回及成功反馈时机，确认准备模板不会调用流水修订或对账写入。

## 4. 模板引用锁定与删除依赖

- [x] 4.1 增加可导航的结构化模板依赖（ID、名称、角色、总数及完整列表入口），为账户双侧和账户组全部子账户接入依赖查询及币种锁定，在更新/删除事务内复查。新增 `test/data/template_dependencies_test.dart`，运行 `timeout 300s flutter test test/data/template_dependencies_test.dart test/data/account_repository_test.dart` 验证纯模板引用、仅转账目标引用、隐藏模板、同名模板、超过样例数、币种变更交错及组删除零部分成功。
- [x] 4.2 为分类删除和标签依赖接入模板引用，保留子分类和标签组原规则，统一检查全部流水及模板，不从显示字符串解析导航目标。运行 `timeout 300s flutter test test/data/template_dependencies_test.dart test/data/category_repository_test.dart test/data/tag_management_test.dart` 验证纯模板/混合引用、父分类子项限制、十标签关联解除及预览后新引用；用执行计划核对模板反向索引可用于依赖查询。
- [x] 4.3 扩展账户迁移回归，确认迁移不修改任何模板字段或 `template_tags`，迁空来源的模板依赖和币种锁定仍保留。运行 `timeout 300s flutter test test/data/account_migration_test.dart test/data/template_dependencies_test.dart` 验证模板源/目标侧均不迁移，解除全部引用后才可另行删账户或解锁币种，组删除失败保留全部对账状态。
- [x] 4.4 同步数据库设计和交互设计中的模板依赖、币种锁定、迁移后单独处理流程；逐项对照账户、分类、标签和迁移四份增量规格，确认删除预览与事务内复查都有实现入口，纯对账记录仍不单独阻止删除。

## 5. 普通模板页面与依赖导航

- [x] 5.1 在 `LedgerStore` 和 `LedgerShell` 注入模板能力，替换 `PlansPage` 普通模板占位，增加列表、详情和空态；计划分区保持未交付提示。新增 `test/widget/template_management_flow_test.dart`，运行 `timeout 300s flutter test test/widget/template_management_flow_test.dart test/widget/app_flow_test.dart` 验证四入口、详情字段、空态及计划不可创建，返回不丢其他一级页状态。
- [x] 5.2 实现独立模板表单及控制器，复用账户/同类型分类/标签选择器和金额组件，支持隐藏原引用展示、类型切换及未保存退出确认；不使用交易草稿槽或附件字段。新增 `test/data/template_form_controller_test.dart`，运行 `timeout 300s flutter test test/data/template_form_controller_test.dart test/widget/template_management_flow_test.dart` 验证表单校验、保存失败保留原文、选择器取消、只改名称保留隐藏项及新建/编辑不入账。
- [x] 5.3 接入管理排序、隐藏恢复、删除确认及失败反馈，扩展共享依赖弹窗/列表到准确模板详情；返回原账户、组、分类或标签组后重新查询依赖。运行 `timeout 300s flutter test test/widget/template_management_flow_test.dart test/widget/management_flow_test.dart test/widget/tag_management_flow_test.dart` 验证仅模板依赖有可用处理入口、同名模板可区分、隐藏模板可管理、取消与新依赖保留来源对象及位置。
- [x] 5.4 同步交互设计 §1/§4 的普通模板列表、管理、表单及依赖返回路径；对照 Widget 路由与按钮文本核对“保存模板”“用此模板记账”“保存流水”各自结果和失败停留位置。

## 6. 单笔预填、草稿选择与最终入账

- [x] 6.1 为模板详情和新建单笔表单接入同一种预填入口，在套用时从时钟服务读取当前发生时间/时区，精确填入各侧金额及全部交易字段，副本不依赖原模板存续。新增 `test/data/template_application_controller_test.dart` 与 `test/widget/template_application_flow_test.dart`，运行 `timeout 300s flutter test test/data/template_application_controller_test.dart test/widget/template_application_flow_test.dart` 验证当前时间、跨币种预填、模板后续修改/删除互不影响、已有输入替换确认及图片保留，取消选择不改任何字段。
- [x] 6.2 在预填/自动保存/相册恢复之前解决共享新建槽的三态选择，继续旧草稿不混入模板，关闭对话框视为取消；开启时仅预填即安排快照，关闭时退出仅预填表单也需确认。运行 `timeout 300s flutter test test/data/template_application_controller_test.dart test/widget/template_application_flow_test.dart test/widget/transaction_draft_flow_test.dart` 验证自动保存开关两种路径、已有草稿图片保留、丢弃失败、取消、进程恢复及不按模板创建新槽。
- [x] 6.3 将 seed 各侧币种及精度审阅值带入预填单笔输入及草稿，最终写事务比较最新账户；复用已有可选快照字段并兼容没有字段的 v4 草稿。运行 `timeout 300s flutter test test/data/template_application_test.dart test/data/template_application_controller_test.dart test/data/transaction_draft_recovery_test.dart` 验证模板删除后账户改币种、恢复草稿后币种变化均需重核，不静默重解释金额，旧草稿及批量恢复无回归。
- [x] 6.4 正式保存沿用单笔事务与媒体准备，将流水、最终标签/附件、账户修订、复核和新建草稿清理一次提交；加入同次提交锁与成功后只重试读取。运行 `timeout 300s flutter test test/data/template_application_test.dart test/data/template_application_controller_test.dart test/data/transaction_draft_commit_test.dart test/data/reconciliation_write_effects_test.dart test/widget/template_application_flow_test.dart` 验证不可用引用必须修正、取消无流水、独立相同提交允许、标签/图片/复核中途失败整笔回滚，以及模板补录历史触发复核而预填不触发。
- [x] 6.5 同步交互设计及技术架构的草稿三态、预填 dirty 状态、当前时间、币种审阅及最终提交协议；按新增场景核对模板套用不存图片、不占计划期次、恢复草稿不重新套模板或更新时间。

## 7. Android 联合验收

- [x] 7.1 新增 `integration_test/transaction_template_flow_test.dart`，运行 `timeout 900s flutter test integration_test/transaction_template_flow_test.dart -d <device-id>`，在断网 Android 上走通三类模板管理、隐藏恢复排序、跨币种预填及确认入账、纯模板账户/分类/标签删除阻止与导航、共享新建草稿三选一、附件和对账复核联动；记录实际设备、系统版本、命令及结果。
- [x] 7.2 新增模板中断恢复验收入口和外部设备协调脚本 `tool/template_interruption_acceptance.sh`，以可观测屏障定位模板/关联/排序事务中途、流水提交中途及提交后反馈前，再从宿主真实终止应用并重开。运行 `timeout 1200s bash tool/template_interruption_acceptance.sh <device-id>`，对比实际文件账本确认仅完整前/后状态、无自动重放或草稿重复入账；另实测设备重启后模板顺序/隐藏/引用/草稿及已提交流水仍在，分别记录故障注入、关闭重开、物理强杀和整机重启证据，未执行项明确保留未通过状态。
- [x] 7.3 完成联合回归与七份规格逐项核对，运行 `timeout 120s flutter analyze`、`timeout 300s flutter test`、`timeout 60s openspec validate add-transaction-templates --strict --no-interactive`，并运行 `timeout 1800s flutter test integration_test/ledger_flow_test.dart integration_test/tag_flow_test.dart integration_test/batch_transaction_flow_test.dart integration_test/account_reconciliation_migration_flow_test.dart integration_test/attachment_draft_icon_flow_test.dart -d <device-id>`。确认全部已交付能力及 v1–v4 升级无回归，不把本轮规划校验或旧变更验收记录当作实施通过。
