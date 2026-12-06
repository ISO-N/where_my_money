# Tasks

本轮仅完成规划，以下实施任务均未开始。普通交易模板的基础能力已由第 6 项实现并归档；本变更负责计划专属模板关系、依赖接入、手动套用入口及周期计划本身。接口和提交边界见 `design.md`，行为以五份增量规格为准。实施期新增或运行的测试命令遵守 `timeout` 上限及仓库测试规则。

## 1. v6 数据结构与原子迁移

- [x] 1.1 扩展 Drift 数据模型，加入计划、频率规则值和到期期次结构，在设置中持久化默认开启的全局自动入账开关，并为流水加入可空唯一的期次关联；验证主键、唯一键、金额外键和状态约束可由 schema 表达，且普通模板字段仍由现有表和标签关系复用。
- [x] 1.2 从实际 v5 生成 v6 schema 快照、生成代码和相邻迁移步骤；在同一升级事务内创建结构并更新版本，旧流水来源为空，旧模板不转换成计划。使用 `timeout 30s flutter test test/drift/app_database/migration_test.dart` 验证 v5→v6 及 v1→v6 保留旧数据、默认设置和外键完整性。
- [x] 1.3 为计划结构、设置、流水来源及引用检查各迁移阶段加入故障注入；使用 `timeout 30s flutter test test/drift/app_database/migration_test.dart` 验证失败时结构、数据和 `user_version` 回滚且原账本可重开。
- [x] 1.4 更新数据库设计 §2、§3、§4、§5、§6、§7 的计划表、索引、关系、状态、迁移版本和恢复语义；对照 v6 schema 与迁移步骤核实文档没有把计划描述成已部署结构。

## 2. 周期规则与时区计算

- [x] 2.1 建立计划频率、规则值、名义日期和已解析期次的纯领域模型及输入校验；使用 `timeout 30s flutter test test/domain/scheduled_transaction_rules_test.dart` 验证规则必填、每 N 天正整数、日期范围、星期和月日选项校验。
- [x] 2.2 实现统一的计划日期枚举器供日历与扫描调用；使用 `timeout 30s flutter test test/domain/scheduled_occurrence_calculator_test.dart` 验证每日、每周、月固定日、月末、倒数第 2/3 日、规则同日合并、每 N 天、闰年 2 月 29 日及开始/结束日包含边界。
- [x] 2.3 扩展计划时区墙上时刻解析，复用打包 IANA 数据并输出名义日、实际 UTC 时刻、实际本地日期及偏移；使用 `timeout 30s flutter test test/domain/scheduled_occurrence_calculator_test.dart` 验证 DST 缺失时刻顺延、重复时刻取较早时刻、整日跳过后顺延且不同名义日仍可区分。
- [x] 2.4 补充计划时间计算的技术架构说明，逐项对照 E23–E25 和计算器场景确认月历与补记使用同一日期口径，且不按设备时区或固定 24 小时推算。

## 3. 计划专属模板及依赖保护

- [x] 3.1 在模板数据契约中区分普通模板与计划拥有的模板，扩展计划创建、编辑、隐藏、恢复及删除的仓储操作；单次写队列事务复用既有交易字段、币种审阅和标签校验，验证模板字段或标签失败时计划和原模板整体不变。
- [x] 3.2 将计划模板来源/目标账户、分类及标签纳入依赖查询、币种锁定与删除事务复查，包括隐藏、暂停及已结束计划；增加专门数据测试并用 `timeout 30s flutter test test/data/scheduled_template_dependencies_test.dart` 验证仅计划模板引用也阻止删除或币种变更，历史期次快照单独存在时不锁定已解除引用的对象。
- [x] 3.3 建立计划表单和详情的计划专属模板维护入口，保持普通模板列表、排序和删除只作用于普通模板；使用 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 验证同名模板身份隔离、计划模板引用展示及管理返回路径。
- [x] 3.4 扩展依赖导航，从账户、账户组、分类和标签依赖入口定位计划并返回原位置刷新；使用 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 验证取消不解除依赖、提交后依赖重新读取。

## 4. 期次生成与可恢复扫描

- [x] 4.1 实现计划扫描仓储和用例：首次启用游标从启用时刻开始，按计划时区、有效日期及统一规则生成已到期快照；将新期次和游标放入同一个写事务。使用 `timeout 30s flutter test test/data/scheduled_occurrence_scan_test.dart` 验证首次启用、跨结束日补齐、名义日唯一键、暂停或全局关闭期间跳过及失败回滚。
- [x] 4.2 实现长离线区间的有界分批扫描和单调游标恢复；使用 `timeout 30s flutter test test/data/scheduled_occurrence_scan_test.dart` 验证批次边界无遗漏或重叠，时钟回拨不倒退游标，重复扫描不产生重复期次。
- [x] 4.3 将账本打开完成、应用回到前台和前台到期计时器连接至同一合并扫描入口；计时器触发时重新读取系统时刻，计划切换时刷新下一到期计时器。使用 `timeout 30s flutter test test/data/scheduled_scheduler_test.dart` 验证重复触发合并、恢复前台后补扫及不依赖关机期间后台唤醒。
- [x] 4.4 更新技术架构 §3.2，记录启动顺序、生命周期触发、游标及计时器边界；对照扫描实现和测试核实数据库迁移完成前不启动调度。

## 5. 单期期次入账与失败恢复

- [x] 5.1 实现待处理期次入账前的事务内复查，使用其快照并重新校验账户可用性、对应侧币种、分类、标签数量及计划/全局开关；使用 `timeout 30s flutter test test/data/scheduled_occurrence_posting_test.dart` 验证不可用引用保留期次并定位失败字段，期次修正不改原模板或其他期次。
- [x] 5.2 通过现有交易写入存储在一个事务内提交流水、标签、期次来源、账户修订、逐账户对账复核和 `posted` 状态；使用 `timeout 30s flutter test test/data/scheduled_occurrence_posting_test.dart` 验证收入、支出、同币种及跨币种转账完整提交，任一步失败时相关状态一并回滚。
- [x] 5.3 实现按 `(scheduled_at_ms, occurrence id)` 的补记次序、单期防重、独立错误记录及重试反馈；使用 `timeout 30s flutter test test/data/scheduled_occurrence_posting_test.dart` 验证一次失败不阻止其他有效期次，无法记录错误时原 pending 期次仍可恢复重试，已入账期次不因重复触发或流水删除而再次入账。
- [x] 5.4 扩展流水模型和详情展示自动来源及原定名义期次；编辑、批量修改、删除和账户迁移保留或呈现原关联。使用 `timeout 30s flutter test test/data/scheduled_transaction_source_test.dart` 验证来源展示、删除流水后期次状态仍在、迁移后仍可从已入账期次打开流水。

## 6. 计划生命周期与开关

- [x] 6.1 实现单计划暂停/恢复和全局自动入账开关；变更前按旧状态扫描到不含切换时刻的边界，再原子保存新状态。使用 `timeout 30s flutter test test/data/scheduled_plan_lifecycle_test.dart` 验证恰好在切换时刻到期的期次适用新状态、关闭期间期次跳过、恢复后 pending 与后续有效期次按规格处理。
- [x] 6.2 实现规则及交易字段编辑，仅影响切换时刻后的未来日期；已持久化 pending 期次保留原快照和原定时刻。使用 `timeout 30s flutter test test/data/scheduled_plan_lifecycle_test.dart` 验证编辑竞态、旧快照恢复和设备时间回拨时不重写已处理期次。
- [x] 6.3 实现计划删除确认和软删除：停止未来推算、将 pending 期次转为 cancelled、保留 posted/skipped 历史身份并清理计划专属模板及标签关联。使用 `timeout 30s flutter test test/data/scheduled_plan_lifecycle_test.dart` 验证取消删除及任一写入失败均保留完整原状态。
- [x] 6.4 将暂停提示、隐藏计划模板仍继续自动入账的说明、删除影响范围及全局开关接入设置和计划界面；使用 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 验证 UI 状态与仓储状态一致。

## 7. 月历、期次处理界面和模板套用

- [x] 7.1 实现月历查询，将规则推算的未来期次与已持久化期次按计划和名义日期合并，已持久化快照优先；使用 `timeout 30s flutter test test/data/scheduled_calendar_test.dart` 验证多时区归日、跨月查看、状态显示、内容快照不随模板变化及已删除流水仍显示已入账。
- [x] 7.2 实现计划列表、详情、创建/编辑、月历选日明细及 pending 期次错误定位/修正/重试页面；使用 `timeout 30s flutter test test/widget/scheduled_plan_management_flow_test.dart` 验证计划与期次操作返回来源页面且取消不写入。
- [x] 7.3 将可见计划模板加入现有新建流水选择器，并提供计划详情中的直接手动套用；复用当前时间预填、共享新建草稿三态、图片保留、无模板绑定普通流水提交。使用 `timeout 30s flutter test test/data/scheduled_template_application_test.dart` 验证隐藏计划仍可从详情手动预填、暂停或全局关闭不阻断手动套用、手工保存不消耗期次且同日自动入账独立执行。
- [x] 7.4 更新交互设计 §4 和 §1 的计划入口、月历、失败期次、依赖和返回路径；按产品需求 TP-02 至 TP-06 逐项核对可见字段和取消行为。

## 8. 联合验收

- [x] 8.1 新增 `integration_test/scheduled_transaction_flow_test.dart`，在断网 Android 上验收计划创建、频率及月历、暂停恢复、普通模板隔离、手动套用草稿、自动补记、失败期次修正、来源查看及历史复核；运行 `timeout 30s flutter test integration_test/scheduled_transaction_flow_test.dart -d <device-id>` 并记录设备和结果。
- [x] 8.2 新增 `integration_test/scheduled_interruption_acceptance_test.dart` 和设备协调脚本 `tool/scheduled_interruption_acceptance.sh`，以宿主真实终止 Android 应用，覆盖扫描提交、单期期次事务中途及提交后反馈前再重开；使用 `timeout 30s bash tool/scheduled_interruption_acceptance.sh <device-id>` 验证只恢复完整提交前或提交后状态且不重放，并记录设备重启验收是否执行。
- [x] 8.3 完成 v1–v6 迁移、计划和模板依赖、E23–E29、对账复核及第 1–6 项既有能力的范围核对；运行 `timeout 60s openspec validate add-scheduled-transactions --strict --no-interactive`，并记录尚未执行的设备重启或物理强杀验收，不将规划校验写成实现验收通过。

### 实施验收记录

- 已完成并通过的自动化检查（逐文件 `timeout 30s` 限时运行）：
  - `test/drift/app_database/migration_test.dart`（v1→v6、v5→v6、五类迁移故障注入与回滚重开）。
  - `test/domain/scheduled_transaction_rules_test.dart`、`test/domain/scheduled_occurrence_calculator_test.dart`（E23–E25）。
  - `test/data/scheduled_occurrence_scan_test.dart`（首次启用边界、跨结束日补齐、暂停与全局关闭跳过、批次边界、时钟回拨、故障回滚）。
  - `test/data/scheduled_occurrence_posting_test.dart`（四类入账、事务回滚、失败定位、修正重试、重复触发与删除流水、历史转账双侧复核）。
  - `test/data/scheduled_plan_lifecycle_test.dart`、`test/data/scheduled_template_dependencies_test.dart`、`test/data/scheduled_calendar_test.dart`。
  - `test/data/scheduled_transaction_source_test.dart`、`test/data/scheduled_scheduler_test.dart`、`test/data/scheduled_template_application_test.dart`。
  - `test/widget/scheduled_plan_management_flow_test.dart`、`test/widget/template_management_flow_test.dart`、`test/widget/app_flow_test.dart`。
  - `openspec validate add-scheduled-transactions --strict --no-interactive`：通过（仅规划校验）。
- 设备验收（`LYA AL10 / Android 10 API 29 / 192.168.71.64:5555`，经授权不受 30 秒时限约束）：
  - `integration_test/scheduled_transaction_flow_test.dart`：**通过**（计划创建、频率与月历、暂停恢复、普通模板隔离、手动套用、自动补记、来源查看、失败期次修正、历史复核）。
  - `integration_test/scheduled_interruption_acceptance_test.dart` + `tool/scheduled_interruption_acceptance.sh`：**扫描提交、单期入账事务中途、提交后反馈前三阶段均通过**。每个阶段由宿主在 SQLite 屏障就绪后执行 `am force-stop`（PID 由非空变为空，属真实进程终止），重开账本仅见完整提交前或提交后状态且无自动重放；正常关闭重开核对通过。报告见 `build/scheduled_acceptance/report.md`（未通过项 0）。
  - 验收脚本改用 `flutter drive --keep-app-running`：`flutter test` 每次运行前会卸载应用并清空账本，无法完成“强杀后重开核对”；`flutter drive` 覆盖安装并保留应用数据，这是设备阶段可验证的前提。
  - **未执行**：整机重启验收（未传入 `--with-reboot`），需在设备可重启的窗口人工补测；本次记录不将其视为通过。
