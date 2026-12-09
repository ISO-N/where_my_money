# Where My Money 技术架构与选型简案

## 1. 首期架构

首期采用 Flutter 构建 Android 应用。SQLite 保存单设备账本，Android 应用私有目录保存附件和自定义图标。交易、账户、分类、标签、模板和周期计划均在应用内执行。沿用现有 Flutter 3.50.1、Dart 3.14.0 和 `material_ui`，当前 Gradle 配置随 Flutter 使用 Android API 24 作为最低版本。 [产品需求文档](where-my-money-prd.md) · [数据库设计](where-my-money-database-design.md) · [依赖配置](../pubspec.yaml) · [Android 构建配置](../android/app/build.gradle.kts)

```mermaid
flowchart LR
    View["Flutter 页面"] --> VM["页面 ViewModel"]
    VM --> Repo["Repository"]
    VM --> UseCase["跨对象业务用例"]
    Lifecycle["启动、回到前台、到期计时器"] --> UseCase
    UseCase --> Repo
    Repo --> Db["Drift · SQLite"]
    Repo --> Media["Android 私有文件"]
```

| 层级 | 职责 |
| --- | --- |
| 界面 | 页面使用 `material_ui`，按流水、账户、分类与标签、模板与计划、设置组织。页面级 ViewModel 使用 `ChangeNotifier` 保存不可变的界面状态，通过 `ListenableBuilder` 更新界面。依赖在应用入口和页面工厂构造，页面销毁时取消订阅。 |
| 业务 | 使用纯 Dart 表达金额、账户变动、交易日期及计划规则。普通查询和单对象维护由 ViewModel 调用 Repository。批量记账、确认对账及补记计划由专门用例编排，复用同一套交易校验；账户迁移只有预览与提交两次仓储调用，不再单独包一层用例。 |
| 数据 | Repository 将 Drift 行、文件和平台返回值转换为领域对象，统一处理事务和读写错误。DAO、SQLite 连接和文件路径保留在数据层。列表订阅本地查询，提交后刷新受影响的流水和账户余额。 |

依赖按 `app/` 装配、`ui/<feature>/` 页面和 ViewModel、`domain/` 领域类型与用例、`data/` Repository 实现和存储服务组织。页面与 ViewModel 不直接依赖 `LedgerStore`：每个功能在自己的 `*_deps.dart` 里声明实际读取的仓储/服务（如 `AccountsDeps`、`LedgerDeps`、`PlansDeps`），跨功能跳转统一走 `ui/core/ledger_navigation.dart` 的窄接口，由 `app` 实现并在装配时注入；`lib/ui` 对 `lib/app` 没有任何 import。页面的加载、失败与保留旧值统一由 `ui/core/async_part.dart` 的 `AsyncPart<T>` 表示，并交给 `AsyncSection` 渲染：页面只提供已加载值、空态和重试回调，不再各自维护 `_loading`/`_error` 组合。用例依赖领域侧的数据接口，数据层实现这些接口并提供共享事务，多个 Repository 参与的业务操作在同一个数据库事务内执行。 [Flutter 应用架构指南](https://docs.flutter.dev/app-architecture/guide)

## 2. 技术选型

| 用途 | 选型 | 用法与依据 |
| --- | --- | --- |
| 界面与导航 | `material_ui`、`Navigator` | 延续仓库现有组件库。列表、详情、编辑、选择器使用 Flutter 路由栈与路由返回值。 [Material UI](https://pub.dev/packages/material_ui) · [Navigator](https://api.flutter.dev/flutter/widgets/Navigator-class.html) |
| 界面状态与依赖注入 | `ChangeNotifier`、`ListenableBuilder`、构造函数注入 | 账户余额与列表由查询订阅刷新，筛选条件、表单和提交状态由对应 ViewModel 持有。共享数据库及 Repository 的生命周期由应用入口管理。 [Flutter 应用架构指南](https://docs.flutter.dev/app-architecture/guide) |
| 数据库 | Drift 2.x、SQLite | `NativeDatabase.createInBackground` 将数据库访问放在独立 isolate。使用随应用构建打包的 `sqlite3` 3.x、类型化查询和结果订阅。开发依赖使用 `drift_dev` 和 `build_runner`，保留版本化 schema 和迁移测试数据。 [Native Drift](https://drift.simonbinder.eu/platforms/vm) · [Drift 迁移](https://drift.simonbinder.eu/migrations) · [sqlite3](https://pub.dev/packages/sqlite3) |
| 金额及名称 | Dart `int`、`BigInt`、`unorm_dart` | 按币种小数位将金额文本直接转为最小单位整数，余额和汇总用 `BigInt`。名称去掉首尾空白后做 NFC 规范化，用于数据库唯一性判断。 [unorm_dart](https://pub.dev/packages/unorm_dart) |
| 时间与调度 | `timezone`、`AppLifecycleListener`、Dart `Timer` | 内置完整 IANA 时区数据。当前时区由 Android 平台接口读取，计划使用保存的时区计算。启动、恢复前台和前台到期计时器使用同一个补记入口。 [timezone](https://pub.dev/packages/timezone) · [应用生命周期](https://api.flutter.dev/flutter/widgets/AppLifecycleListener-class.html) |
| 媒体和私有文件 | `image_picker`、`file_selector`、`flutter_svg`、`dart:io`、Kotlin `MethodChannel` | 相册使用 `image_picker`，本地文件使用 `file_selector`。票据图片以 PNG、JPEG、WebP 为实现基线，自定义图标涵盖 PNG 和内容自包含的 SVG。Kotlin 提供 `getNoBackupFilesDir()`、系统时区与文件目录同步，媒体由本地文件服务统一读写。 [image_picker](https://pub.dev/packages/image_picker) · [file_selector](https://pub.dev/packages/file_selector) · [flutter_svg](https://pub.dev/packages/flutter_svg) · [平台通道](https://docs.flutter.dev/platform-integration/platform-channels) · [Android Auto Backup](https://developer.android.com/identity/data/autobackup) |

在现有 Flutter 3.50.1 的临时副本中已完成依赖解析，Drift 2.35.4 解析到 `sqlite3` 3.9.2。选型在首次实现时通过 Android 构建与设备验证。CI 和本地使用同一 Flutter SDK，跟踪 `pubspec.lock`，生成代码与 schema 快照随涉及的数据库变更提交。

## 3. 关键运行流程

### 3.1 交易写入与读取

用户提交后，ViewModel 锁定本次操作并保留可编辑输入。业务入口把界面输入转换为领域值，数据层串行执行写入。在事务内读取最新账户、分类、标签和原流水并完成校验，再同时提交流水、关联、计划期次或对账复核标记。定时记账与手工记账共享同一交易写入逻辑：单笔、余额调整、开账、批量、计划补记与迁移都由同一个行工厂生成列集合，写入效果读取数据库实际存下的行，而不是 Dart 侧的预测。统一错误类型承载失败条目、引用或原因，界面据此定位表单错误或提示重试。

SQLite 使用 WAL、`synchronous=FULL`、外键和有限忙等待。首期使用单个数据库执行 isolate 和一个写入队列。按数据库设计为流水使用稳定的游标分页，按资金账户查询转账两侧并以流水 ID 去重。余额由流水变动汇总计算，界面只在读取到已提交的结果后更新。账户余额与对账读取使用同一快照，金额聚合保持整数精度。 [数据库设计 §2 与 §6](where-my-money-database-design.md#2-账户流水与对账) · [Native Drift](https://drift.simonbinder.eu/platforms/vm)

字段校验拆成无副作用的 `TransactionFieldRules`：`validateShape` 只看待提交输入（类型、金额、转账形状、调整不选分类），`validate` 再叠加隐藏引用、分类层级与币种复核；`ReferenceRetention.fromRecord` 从已保存的 `TransactionRecord` 得到“按角色保留的旧引用”，模板从该模板自身的来源账户、目标账户、分类与 `template_tags` 得到同一结构。单笔、批量与模板入口共用这一套规则，不再有额外的适配层。保留只对同一角色生效，父账户组或父分类隐藏仍计入有效可用性，新流水永远不享有历史豁免。标签最终集合的可用性校验同样抽成不绑定关联表的辅助逻辑，流水关联与模板关联各自传入自己的已保存集合。

保存模板与保存流水是两条独立的写入路径。模板维护只写模板字段和最终标签集合，不调用流水写入的账户修订与对账复核逻辑，不改余额、流水笔数或对账状态；模板也不保存发生时间、附件、余额调整目标和周期规则，模板表单不占用交易草稿槽。切换交易类型时清除不适用的目标侧字段并重新要求同类型分类，标签与备注保留。套用模板是只读准备：`TemplateApplicationSeed` 复制字段、各侧币种审阅值和全部标签，不保存模板外键，发生时间取套用时的设备当前值。用户在普通新建流水表单中确认保存后，仍走单笔事务，在写事务内按最新账户、分类与标签重新校验并比较币种审阅值，失败整笔回滚并保留可编辑输入。预填只把副本放进表单；恢复草稿只解码快照，不重新套用模板也不改写发生时间。提交入口用同一个 `TransactionSaveResult` 锁定一次进行中的写入，成功后在同一事务清理新建草稿，失败不产生流水、余额或复核变化，也不显示成功。

模板 Repository 的每次新建、编辑、删除、排序和隐藏各占一次写队列与一条写事务：事务内先重读模板、被引用行及 `template_tags`，再写字段并替换最终标签集合，任一步失败整体回滚。列表和详情在同一读取快照内装配模板与账户、分类、标签的当前名称、归属和隐藏状态，因此不会读到新字段与旧关联的组合。错误保持结构化：目标不存在返回未找到而不转成新建，引用不可用或币种审阅过期返回定位到字段的校验错误，表单保留原文；成功反馈只在事务提交后发出，提交已成功而刷新失败时提示已保存并只重试读取，重启不自动重放结果未知的新建。

### 3.2 计划交易

启动时打开并迁移数据库，再启动补记。回到前台时重新读取系统时间，扫描到期项，并根据下次到期时间重新布置单次计时器。手工修改计划或全局开关后也刷新计时器。前台计时器定期校正系统时间，触发时重新核对期次是否已到期。扫描请求合并执行，进程重新启动时按数据库中的游标续跑。

#### 日期口径

计划时间拆成两个不互相依赖的组件，月历和补记都只调用它们：

1. `ScheduledDateCalculator` 是纯函数式的名义日期枚举器，输入规则、开始日、可选结束日以及查询区间，输出升序去重的日历日期。它只做日历运算：每月倒数日期按当月真实天数倒推，2 月 29 日只在闰年出现，多个月规则命中同一天时合并为一期，每 N 天从开始日按自然日计数。月历展示某个月时传入当月首末日，到期扫描传入未扫描区间，两者得到完全相同的结果。
2. `LedgerTimeService.resolveScheduledMoment` 把名义日期与计划的当地入账时间解析为实际 UTC 时刻、实际当地日期与偏移。它使用随应用打包的 IANA 数据，按计划保存的时区解析，与设备当前时区无关。

两者都不按设备时区、也不按固定 24 小时加毫秒推算：夏令时前后一天可能是 23 或 25 小时，短月与闰日的天数各不相同，这两种做法都会偏离用户选择的计划日历。`ScheduledTransactionRules` 负责频率、每 N 天正整数、星期 1–7、月日选项（固定 1–28、月末、倒数第 3/2 日）、年度月日与起止日期范围的校验，`MonthDayOption` 把月末与倒数选项编码为稳定的存储值 29/30/31，避免与合法的固定日混淆。

| 边界 | 处理 | 对应规则 |
| --- | --- | --- |
| 月末、倒数第 2/3 日 | 按当月真实天数倒推：2026-02 月末 28 日、2028-02 为 29 日、4 月 30 日、1 月 31 日；2028-02 固定 28 日与倒数第 2 日命中同一天时只生成一期 | E23 |
| 每年 2 月 29 日 | 只在该年有 2 月 29 日时匹配，其它年份跳过而不是折到 2 月 28 日 | E23 |
| 缺失的墙上时刻（夏季调时） | 取该时刻之后的第一个有效时刻。纽约 2026-03-08 的 02:30 解析为当地 03:00，实为 07:00Z | E24 |
| 重复的墙上时刻（回拨） | 取较早的那一次。纽约 2026-11-01 的 01:30 取 05:30Z（EDT），不是 06:30Z（EST） | E24 |
| 整个当地日期不存在 | 取下一有效日期的首个时刻，并保留原名义日期作为期次身份；两个不同名义日期即使解析到同一时刻仍是独立期次，例如阿皮亚 2011-12-30 | E24 |
| 开始日与结束日 | 都按计划时区含当天；首次启用只排启用时刻及之后的期次；结束日之后打开仍补记有效期内已到期的期次 | E25 |

解析得到的实际时刻、实际当地日期与偏移随期次一起保存，之后时区数据库更新也只影响尚未扫描的未来日期，已保存的期次不会被重算。

#### 触发顺序、游标与计时器边界

1. **启动**：`LedgerStore.open` 先用 `LedgerDatabaseOpener` 打开数据库，迁移在 `onUpgrade` 的同一事务内完成并提交 `user_version`；只有 `LedgerBootstrap` 拿到已打开的 store 后才调用 `ScheduledTransactionScheduler.runOnce()`。迁移未提交时不会读取计划，也不会推进游标。启动扫描失败不阻止进入应用，已经提交的游标保证下次从同一位置续跑。
2. **回到前台**：`LedgerShell` 的 `AppLifecycleListener.onResume` 先刷新设备时区，再请求同一个 `runOnce()`。设备时区变化只影响之后新建的流水与手填默认值，不改写计划保存的时区。
3. **前台到期**：调度器用 `nextDueAtMs` 从规则和计划时区算出最早的下一次到期时刻，只挂一个单次 `Timer`。等待时长取「距到期时刻 + 0.5 秒」与 30 分钟中较小者：前者避免提前触发，后者让设备时钟被调整或断电恢复后能在有限时间内重新核对。计时器只决定「何时再看一次」，每次触发都重新读取系统时刻和账本状态，绝不把计时器计划时间当作入账依据。
4. **合并**：`runOnce` 保存进行中的 Future，启动、恢复前台和计时器同时到达时后到者复用同一个 Future，不会并发推进游标或重复入账。手工新建、编辑、暂停、删除计划或切换全局开关后调用 `refreshTimer()` 重新布置下一次到期，不等待重启。
5. **游标**：`scheduled_plans.next_scan_from_ms` 是下一段尚未扫描区间的闭区间起点。每个批次在自己的事务内写入新期次并把游标推进到批次上界之后的第一毫秒；长离线区间按 31 天分批，进程中断后从最后提交的批次继续。设备时钟回拨到游标之前时保留原游标，既不倒退也不跳过遗漏区间。
6. **后台边界**：首期不安排 Android 闹钟、后台服务或关机唤醒。应用不在前台时不会扫描，重新打开或回到前台后一次性补齐；这一点由测试覆盖，不依赖设备关机期间的后台能力。

每次扫描把期次和游标一起提交，入账时把交易和期次状态一起提交。周期计算组件同时服务月历与扫描，允许测试注入时钟。处理一笔失败后，其他有效期次继续执行。期次唯一键和已入账状态共同防止重复入账，删除自动生成的流水后仍能查到该期次的处理记录。 [数据库设计 §4](where-my-money-database-design.md#4-周期计划与到期期次) [数据库设计 §4](where-my-money-database-design.md#4-周期计划与到期期次) · [边界规则 E23–E25](where-my-money-bookkeeping-edge-cases.md#5-计划交易)

### 3.3 媒体与草稿

打开 Android 选择器前，启用草稿时先补写当前编辑槽位。冷启动时用 `retrieveLostData()` 获取可恢复的相册选择结果，并归入对应槽位（尚无槽位时直接作为表单图片），随后由自动保存写入草稿。文件选择中断或结果无法匹配时可重新选取，已保存的表单可继续编辑。

数据层分成四件互相配合的组件：`MediaFileStore` 负责复制、实际格式校验、`flush`、原子重命名与目录同步，并可按协议步骤注入故障；`MediaLeaseRegistry` 按路径引用计数，保护编辑会话已发布但尚未提交的文件；`MediaCoordinator` 串行化发布与清理，返回的批次在提交或放弃后释放租约；`MediaReferenceStore` 只在调用方事务内登记 `media_files` 行，并按路径幂等登记（草稿先登记、提交再引用的同一文件不会重复插入或触发唯一约束）。清理先删登记行再删文件，可重复执行；仍被流水、草稿、图标或租约引用的文件不参与清理。

`TransactionDraftRepository` 以 `new`、`edit:<transactionId>`、`batch` 三个槽位保存未完成的表单，payload 带独立版本号，图片引用放在 `draft_attachments` 以便按子项恢复。Form 控制器在输入停顿后防抖写入、写成功后才会把快照视为可恢复，并在打开选择器前、提交前各补写一次；提交成功时流水、关联与草稿清理在同一个 SQLite 事务内完成。

从模板入口进入新建流水时，顺序固定为先只读加载可用模板与 `new` 槽、再解决旧草稿三选一、然后才预填或恢复，最后才安排自动保存。自动保存开启时仅预填也会安排首次快照；恢复草稿保留草稿内的币种审阅值，v4 及更早的草稿没有该字段时沿用原有恢复口径。选择「继续旧草稿」只恢复旧字段、原时间与图片，不混入模板；选择「丢弃后套用」在同一队列事务内重读模板、核对用户确认的草稿版本并删除该槽，模板失效、草稿已变化或删除失败都保留旧槽且不预填；取消或关闭对话框等同取消，不删除也不覆盖。协调层用不自行排队的辅助逻辑读写模板和草稿，不在队列内调用会再次排队的公开方法。`CustomIconRepository` 通过同一媒体协议导入 PNG 与内容自包含 SVG，图标登记与文件发布同样先文件后引用，删除前检查账户组、账户与分类的引用。 [image_picker 的 Android 恢复机制](https://pub.dev/packages/image_picker#handling-mainactivity-destruction) · [Android 文件同步接口](https://developer.android.com/reference/android/system/Os#fsync(java.io.FileDescriptor))

### 3.4 数据升级与恢复

数据层的数据库服务通过 Drift 的 `MigrationStrategy` 管理建库和升级。Drift 比对账本版本与应用声明的 `schemaVersion`。首次建库在 `onCreate` 的同一个 SQLite 事务内创建表、初始化数据、检查外键并写入 `PRAGMA user_version`，使重启时能识别已提交的账本。

在 `build.yaml` 登记账本数据库，用 `dart run drift_dev make-migrations` 生成并提交版本 1 的 schema 快照。后续修改数据库结构时提高 `schemaVersion` 并重新运行命令，提交新快照、生成的逐版迁移助手和测试。每一步填写相邻版本之间的结构变更与数据回填，并用旧版账本数据验证迁移后的结构和数据。 [Drift 迁移流程](https://drift.simonbinder.eu/migrations/) · [Drift 迁移测试](https://drift.simonbinder.eu/migrations/tests/)

升级时，`onUpgrade` 在同一个 SQLite 事务内通过 `Migrator.runMigrationSteps` 执行所需步骤，并在提交前运行 `PRAGMA foreign_key_check`。结构变更、数据转换和版本更新一并提交，任一步失败即整体回滚。数据库服务保留原账本及文件，界面显示失败原因并提供重试入口。账本版本高于当前应用支持版本时提示升级应用。草稿和期次快照按各自版本解码。

版本 4 需要重建 `app_settings`、`account_groups`、`accounts` 与 `categories`（新增 `custom_icon_id` 与“恰好一项图标”的表级约束），因此迁移在事务外关闭 `PRAGMA foreign_keys`——SQLite 在事务内会忽略该 pragma——事务内再执行建表、重建与创建索引，并在 `finally` 中恢复外键。图标回填使用 `coalesce(builtin_icon_key, <当前显示的回退键>)`，`make-migrations` 生成的步骤与快照必须与迁移助手一并提交。测试覆盖 v3→v4、v1→v4、各阶段故障注入与回滚后重开。 [数据库设计 §7](where-my-money-database-design.md#7-初始化迁移与实现验证) · [Drift 逐版迁移](https://drift.simonbinder.eu/migrations/step_by_step/)

### 3.5 统计与资产走势的口径

统计读取只产出原子事实，派生全部在纯 Dart 规则里完成，因此同一份事实可以由列表、统计与概览三种视图共用而不产生第二套口径：

- **流量事实**：按 `local_date` × 流向 × 币种 × 账户 × 根分类 × 分类分组，转账拆成转出与转入两条腿。总览、分类构成、账户构成、任意分桶趋势、同比与交易日历都由它折叠。
- **标签事实**：按 `local_date` × 流向 × 币种 × 标签分组，左连接标签表，因此没有标签的流水落进「无标签」而不是消失；占比分母取自流量事实，所以多标签流水不会被重复计入合计。
- **金额分布事实**：逐笔 `(流向, 币种, 本地日期, 金额)` 投影，只在需要中位数、P90 与前五大占比时读取，其合计必须等于流量事实同口径合计，否则该币种不出结果。
- **余额事实**：按 `(local_date, occurred_at_ms, id)` 顺序重放全部已提交流水，Dart 侧用 `BigInt` 逐笔累加，得到每账户每保存日期的余额序列（期初 + 逐笔作用后的余额）。符号沿用 `BalanceRules`，余额调整计入所属账户，转账同时影响两侧。

**结构看当前时点、走势看重放。** 账户当前余额仍由 `AccountBalanceReader` 的 SQL 聚合给出，资产走势由流水重放给出，两者是两条读取路径但只有一套口径：重放到当前日期的期末余额必须等于该账户余额，这条不变量由 `test/data/asset_trends_repository_test.dart` 的期末余额比对守住。资产走势不引入余额快照表，也不复用账户余额字段，因此不存在第二条写入路径。

统计页的视图偏好（期间、过滤器、分析类型、指标、维度、排序、图表类型与对比开关）与隐藏余额开关保存在 `app_settings`；偏好只影响呈现，读取路径不因打开统计页而写入任何账本行。 [数据库设计 §6](where-my-money-database-design.md#6-查询与索引) · [统计规格](../openspec/specs/statistics/spec.md)

### 3.6 构建身份与账本隔离

账本路径由应用标识推导：`LedgerDatabaseOpener` 经方法通道取 Kotlin 的 `getNoBackupFilesDir()`，账本、媒体副本、自定义图标与草稿都落在 `/data/data/<applicationId>/no_backup/`。Dart 侧没有硬编码路径，因此隔离只取决于构建身份，不需要运行时分支。`android/app/build.gradle.kts` 让生产标识固定为 `top.kariscode.wmm`，调试与性能构建追加 `.debug` 后缀：

| 构建类型 | 应用标识 | 应用私有目录 | 启动器标签 |
| --- | --- | --- | --- |
| debug | `top.kariscode.wmm.debug` | `/data/data/top.kariscode.wmm.debug/no_backup/` | WMM Debug |
| profile | `top.kariscode.wmm.debug` | 同上（与调试构建共用测试账本） | WMM Debug |
| release | `top.kariscode.wmm` | `/data/data/top.kariscode.wmm/no_backup/` | Where My Money |

`namespace` 与生产标识一致，`MainActivity` 位于 `android/app/src/main/kotlin/top/kariscode/wmm/`；标签由清单的 `${appName}` 占位符切换，debug 与 profile 覆盖为调试文案。应用标识不同即两个独立安装，互不覆盖：调试构建升级账本结构或写入测试数据都不改变生产账本，生产构建写入也不进入调试账本。`flutter run` 装调试包，`flutter build apk --release` 产出生产包，命令与 IDE 配置都不需要额外参数。 [Android 构建配置](../android/app/build.gradle.kts) · [应用标识](https://developer.android.com/studio/build/application-id.html)

`release` 构建即生产构建，只用于发布与最终验收：`flutter run --release` 会直接写生产账本，需要 release 模式的测试包时应另提变更新增构建类型。当前没有 flavor，也没有按构建模式分支的运行时逻辑。`tool/template_interruption_acceptance.sh`、`tool/scheduled_interruption_acceptance.sh` 的所有设备侧操作都要求可调试包，因此固定使用 `top.kariscode.wmm.debug`。

旧标识 `com.example.where_my_money` 的安装与账本属于另一个应用：新包无法读取其私有目录，设备上卸载旧包时该目录由系统一并清除。这是应用标识变更的预期结果，本次不做账本迁移。

### 3.7 汇率的分层与刷新流程

汇率只有一条写入路径和一套读取口径，并且**不参与任何已保存金额的计算**：

| 层 | 内容 |
| --- | --- |
| 领域模型 | `ExchangeRateEntry` / `ExchangeRatesSnapshot`（每币种的有效汇率与来源）、`ExchangeRateSettings`（数据源、缓存、自动刷新、排序、代理、证书校验）、`ParsedExchangeRates`（一次响应的基准币、更新时间与逐币种汇率）、`RateDecimal`（解析阶段的精确十进制）。基准币、`1e8` 放大因子与可表示范围是常量：`kBaseCurrencyCode = 'CNY'`、`kExchangeRateScale`、`kMinRateScaled` / `kMaxRateScaled`。 |
| 领域规则 | `ExchangeRateRules` 负责有效汇率相除、任意两币种换算（`BigInt` 精确乘除、按目标币种截断）、比例式录入解析、自适应展示（`x : 1` / `1 : x`，至少六字符与四位有效数字）以及折算文本。`ExchangeRateSources` 内置 20 个官方源与纯手工源的定义（固定地址、原生名称、参考链接、源基准币、请求列表与解析函数），解析器是纯函数：输入响应正文，输出该源自身的基准币与汇率，不触网、不触库。 |
| 用例 | `RefreshExchangeRatesUseCase` 编排一次刷新：读取设置、按缓存与节流规则决定是否请求、调用 `ExchangeRateFetcher`、解析并换算为相对 CNY、判断「数据已是最新」、最后写入仓储。`onPageOpen` 是页面入口的唯一触发点，默认不请求。 |
| 数据 | `DriftExchangeRateRepository` 读取「抓取值 + 当前生效覆盖」的合并结果，写入手工覆盖（历史版本软删）与整表抓取值；`HttpExchangeRateFetcher` 是唯一触网实现，用 `package:http` + `IOClient`，支持系统代理、直连与显式代理 URL、十秒超时与证书校验开关。 |
| 界面 | 账户页的汇率入口与净资产折算入口；汇率页（展示基准与金额、搜索、排序、手工覆盖、刷新与清除）；折算视图；转账表单的实收金额建议与金额旁的基准币折算参考。 |

**写入与读取的关系**：网络请求在写队列与数据库事务之外完成，拿到结果并解析成功后才经 `LedgerWriteQueue.run` 在**一个事务**内整体替换抓取值；手工覆盖的每次修改同样是一个事务，「标记旧版本停止时刻 + 插入新版本」。因此刷新失败、限流或断开网络都不会留下半张表，账本的打开、写入与既有离线能力不受影响。手工覆盖优先于抓取值，删除覆盖即回落到抓取值；两者都没有时该币种为未设，绝不按 1 参与换算或合计。

**基准币与精度**：汇率表恒表示「1 CNY 等于该币种多少单位」，CNY 行由数据库约束固定为 `1e8` 且不允许写入覆盖表。任意币种对由两行相除得出，不存反向汇率，也不存币种对。落值前把数据源自身基准币换算为 CNY（`rate_src[X] ÷ rate_src[CNY]`）；数据源未公布 CNY 时本次刷新整体失败并保留原有汇率，不做跨币种桥接。金额换算全部使用 `BigInt`，按目标币种小数位**截断**，不使用 `double`。

**时间与格式**：每个数据源按官方发布格式推导更新时间，并在其发布时区里定点（例如 ECB 的 16:00 柏林、捷克 14:30 布拉格、匈牙利 11:00 布达佩斯）。应用改用完整的 IANA 数据集（`timezone/data/latest_all.dart`），因为精简集不包含 `Europe/Copenhagen`、`Europe/Oslo`、`Asia/Kuala_Lumpur` 等发布时区；这同时让设备时区解析覆盖全部地区。

**与参考项目的差异**：基准币由用户自选改为固定 CNY；自动刷新默认关闭且只在打开汇率页时请求一次；抓取结果预置 158 行而不是懒创建；汇率运算改为 `1e8` 定点整数而不是 `float64`；拒绝小于 `1e-8` 的汇率并保持未设；不指定马来西亚源的 TLS cipher suite，改为依赖平台默认握手并在失败时明确报错。

## 4. 实现顺序与验证

| 顺序 | 可交付内容 | 技术验证 |
| --- | --- | --- |
| 1. 本地存储与记账 | 数据库初始化、账户、分类、四类流水、余额与流水列表 | Dart 单元测试覆盖金额精度，SQLite 测试覆盖跨币种两侧、迁移验证与事务回滚。 |
| 2. 查询与整理 | 标签、组合筛选、批量处理、账户迁移、对账 | 以临时 SQLite 文件验证组合筛选、稳定分页、历史引用检查及对账复核。 |
| 3. 附件、草稿与计划 | Android 文件和相册入口、重启恢复、普通模板、周期计划 | 测试月末、闰年、时区和补记去重。在 Android 上覆盖文件替换失败、进程中断和数据库升级。 |

验证命令遵循仓库超时约定。可用 `timeout 120s flutter analyze` 和 `timeout 120s flutter test` 做本地检查。Android 用户流程由 Flutter SDK 的 `integration_test` 覆盖，用模拟器或真机验证平台文件和进程生命周期。场景以现有 PRD 的 Android 验收为准。 [Flutter 集成测试](https://docs.flutter.dev/testing/integration-tests)
