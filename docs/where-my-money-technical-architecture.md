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
| 业务 | 使用纯 Dart 表达金额、账户变动、交易日期及计划规则。普通查询和单对象维护由 ViewModel 调用 Repository。批量记账、迁移流水、确认对账及补记计划由专门用例编排，复用同一套交易校验。 |
| 数据 | Repository 将 Drift 行、文件和平台返回值转换为领域对象，统一处理事务和读写错误。DAO、SQLite 连接和文件路径保留在数据层。列表订阅本地查询，提交后刷新受影响的流水和账户余额。 |

依赖按 `app/` 装配、`ui/<feature>/` 页面和 ViewModel、`domain/` 领域类型与用例、`data/` Repository 实现和存储服务组织。用例依赖领域侧的数据接口，数据层实现这些接口并提供共享事务，多个 Repository 参与的业务操作在同一个数据库事务内执行。 [Flutter 应用架构指南](https://docs.flutter.dev/app-architecture/guide)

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

用户提交后，ViewModel 锁定本次操作并保留可编辑输入。业务入口把界面输入转换为领域值，数据层串行执行写入。在事务内读取最新账户、分类、标签和原流水并完成校验，再同时提交流水、关联、计划期次或对账复核标记。定时记账与手工记账共享同一交易写入逻辑。统一错误类型承载失败条目、引用或原因，界面据此定位表单错误或提示重试。

SQLite 使用 WAL、`synchronous=FULL`、外键和有限忙等待。首期使用单个数据库执行 isolate 和一个写入队列。按数据库设计为流水使用稳定的游标分页，按资金账户查询转账两侧并以流水 ID 去重。余额由流水变动汇总计算，界面只在读取到已提交的结果后更新。账户余额与对账读取使用同一快照，金额聚合保持整数精度。 [数据库设计 §2 与 §6](where-my-money-database-design.md#2-账户流水与对账) · [Native Drift](https://drift.simonbinder.eu/platforms/vm)

字段校验拆成无副作用的 `TransactionFieldRules`，由 `TransactionRules` 适配单笔、批量与调整入口，`TemplateRules` 复用同一套账户、分类、金额与转账规则。两个入口只在两条职责上不同：`TransactionRules` 从已保存的 `TransactionRecord` 得到“按角色保留的旧引用”，模板从该模板自身的来源账户、目标账户、分类与 `template_tags` 得到同一结构。保留只对同一角色生效，父账户组或父分类隐藏仍计入有效可用性，新流水永远不享有历史豁免。标签最终集合的可用性校验同样抽成不绑定关联表的辅助逻辑，流水关联与模板关联各自传入自己的已保存集合。

保存模板与保存流水是两条独立的写入路径。模板维护只写模板字段和最终标签集合，不调用流水写入的账户修订与对账复核逻辑，不改余额、流水笔数或对账状态；模板也不保存发生时间、附件、余额调整目标和周期规则，模板表单不占用交易草稿槽。切换交易类型时清除不适用的目标侧字段并重新要求同类型分类，标签与备注保留。套用模板是只读准备：`TemplateApplicationSeed` 复制字段、各侧币种审阅值和全部标签，不保存模板外键，发生时间取套用时的设备当前值。用户在普通新建流水表单中确认保存后，仍走单笔事务，在写事务内按最新账户、分类与标签重新校验并比较币种审阅值，失败整笔回滚并保留可编辑输入。预填只把副本放进表单；恢复草稿只解码快照，不重新套用模板也不改写发生时间。提交入口用同一个 `TransactionSaveResult` 锁定一次进行中的写入，成功后在同一事务清理新建草稿，失败不产生流水、余额或复核变化，也不显示成功。

模板 Repository 的每次新建、编辑、删除、排序和隐藏各占一次写队列与一条写事务：事务内先重读模板、被引用行及 `template_tags`，再写字段并替换最终标签集合，任一步失败整体回滚。列表和详情在同一读取快照内装配模板与账户、分类、标签的当前名称、归属和隐藏状态，因此不会读到新字段与旧关联的组合。错误保持结构化：目标不存在返回未找到而不转成新建，引用不可用或币种审阅过期返回定位到字段的校验错误，表单保留原文；成功反馈只在事务提交后发出，提交已成功而刷新失败时提示已保存并只重试读取，重启不自动重放结果未知的新建。

### 3.2 计划交易

启动时打开并迁移数据库，再启动补记。回到前台时重新读取系统时间，扫描到期项，并根据下次到期时间重新布置单次计时器。手工修改计划或全局开关后也刷新计时器。前台计时器定期校正系统时间，触发时重新核对期次是否已到期。扫描请求合并执行，进程重新启动时按数据库中的游标续跑。

周期计算组件同时服务月历与扫描。它显式处理月末、闰日及夏令时，允许测试注入时钟。每次扫描把期次和游标一起提交，入账时把交易和期次状态一起提交。处理一笔失败后，其他有效期次继续执行。期次唯一键和已入账状态共同防止重复入账，删除自动生成的流水后仍能查到该期次的处理记录。 [数据库设计 §4](where-my-money-database-design.md#4-周期计划与到期期次)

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

## 4. 实现顺序与验证

| 顺序 | 可交付内容 | 技术验证 |
| --- | --- | --- |
| 1. 本地存储与记账 | 数据库初始化、账户、分类、四类流水、余额与流水列表 | Dart 单元测试覆盖金额精度，SQLite 测试覆盖跨币种两侧、迁移验证与事务回滚。 |
| 2. 查询与整理 | 标签、组合筛选、批量处理、账户迁移、对账 | 以临时 SQLite 文件验证组合筛选、稳定分页、历史引用检查及对账复核。 |
| 3. 附件、草稿与计划 | Android 文件和相册入口、重启恢复、普通模板、周期计划 | 测试月末、闰年、时区和补记去重。在 Android 上覆盖文件替换失败、进程中断和数据库升级。 |

验证命令遵循仓库超时约定。可用 `timeout 120s flutter analyze` 和 `timeout 120s flutter test` 做本地检查。Android 用户流程由 Flutter SDK 的 `integration_test` 覆盖，用模拟器或真机验证平台文件和进程生命周期。场景以现有 PRD 的 Android 验收为准。 [Flutter 集成测试](https://docs.flutter.dev/testing/integration-tests)
