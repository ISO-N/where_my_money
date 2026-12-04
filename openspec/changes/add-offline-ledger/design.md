# 离线账本与单笔记账设计

## Context

当前 `lib/main.dart`、`MainActivity` 和 Widget 测试来自 Flutter 示例。Android 构建沿用 Flutter 的最低 API 配置。本变更新增第一版账本和应用入口，按项目技术架构、数据库设计和交互设计落实提案。 [提案](proposal.md) · [技术架构](../../../docs/where-my-money-technical-architecture.md) · [数据库设计](../../../docs/where-my-money-database-design.md) · [交互设计](../../../docs/where-my-money-interaction-design.md)

## Goals / Non-Goals

- 应用入口统一创建数据库、写入队列、Repository、交易用例及页面工厂。Flutter 页面负责渲染和导航，ViewModel 管理交互状态，Dart 领域代码定义金额、时间、账户变动及校验规则。
- 账本首版以可保存并查询第一笔流水为交付边界。模板与计划页先展示空态。后续变更通过逐版迁移加入各自的表和外键，并沿用同一笔流水的标识、写入队列和提交后刷新机制。

## Decisions

### Android 私有数据库与版本化 schema

Kotlin 平台通道提供 `getNoBackupFilesDir()` 和当前系统 IANA 时区。数据库及 WAL、SHM 文件位于该私有存储根目录。依技术架构使用 Drift 2.x、随包构建的 `sqlite3` 3.x 与 `NativeDatabase.createInBackground`，并由应用装配管理同一个数据库执行 isolate。开库设置并检查外键、WAL、`synchronous=FULL` 和有限忙等待。

版本 1 建立 `currencies`、`account_types`、`account_groups`、`accounts`、`categories`、`transactions` 和 `app_settings`，初始化币种、九类账户和信用卡欠款展示设置。分类预设从资源按需导入，分类的规范化名称用 `unorm_dart` 生成并由两种层级的部分唯一索引保证。外键保护流水两侧和分类父子关系，金额及交易类型对应的空值组合由 `CHECK` 约束。流水等实体采用已提交标识不复用的自增主键。账户组、账户和分类先存稳定的内置图标键。未来字段和关系表进入各自变更的顺序迁移。

### Drift 逐版迁移

数据库服务在 `data/` 内通过 Drift 的 `MigrationStrategy` 管理建库和升级。Drift 读取存量数据库的版本，并与代码中声明的 `schemaVersion` 比较。应用入口负责打开数据库，界面经由数据层取得就绪、可重试失败或需要升级应用的结果。

在 `build.yaml` 登记账本数据库，使用 `dart run drift_dev make-migrations` 生成并提交版本 1 的 schema 快照。后续结构变更提高 `schemaVersion` 并重新运行该命令，提交新快照、生成的迁移助手及测试。业务实现只填写相邻版本的迁移操作，例如添加字段及回填旧数据。由生成的 `migrationSteps` 按顺序将任一受支持旧版本迁移到目标版本。 [Drift 迁移流程](https://drift.simonbinder.eu/migrations/) · [逐版迁移](https://drift.simonbinder.eu/migrations/step_by_step/)

- **首次建库**。在 `onCreate` 的一个事务内创建表、写入初始资源并检查引用，使用当前 `schemaVersion` 同事务更新 SQLite 的 `user_version`。这样即使进程在建库提交后、Drift 完成开库前终止，重启时也能正确识别已建好的账本。
- **打开旧账本**。在 `onUpgrade` 内通过一个外层事务运行 `Migrator.runMigrationSteps`，在提交前执行 `foreign_key_check` 并在发现错误时抛出异常。Drift 对 SQLite 写入的各步版本随同事务一起提交或回滚。若某次迁移需要暂时关闭外键，相关 PRAGMA 在事务外切换，正常开库前恢复并校验外键启用状态。
- **遇到更高版本**。在 `onUpgrade` 进入迁移操作前识别该情况，返回可映射到「请升级应用」的错误。打开失败时关闭失败连接，重试时重新打开原文件。 [Drift 迁移 API](https://drift.simonbinder.eu/migrations/api/) · [迁移测试](https://drift.simonbinder.eu/migrations/tests/)

### 提交与余额

不同交易类型共用一条交易记录，转账的源端和目标端字段在同一行。Repository 在共享写入队列内发起事务，读取原记录和账户、分类当前状态，校验币种、父级隐藏状态与引用，再提交。编辑时区分原引用的保留和新引用的选择。删除账户、账户组或分类同样在事务内检查依赖，外键作最终保护。

普通金额以字符串精确转为币种最小单位，符合落库范围后才转为 Dart `int`。余额、额度和历史调整计算用 `BigInt`。余额读取在同一数据库快照内按账户收集源端和目标端的有符号变动，再按组及币种聚合，避免 SQLite 整数求和溢出。应用随包提供币种代码、小数位、显示名称和符号，验证覆盖 0、2、3 位小数。

开户非零初始余额在账户写事务内生成起始调整。普通调整预览和提交用同一种 `(occurred_at_ms, id)` 排序。新调整排在同一时刻已有记录之后，已存在的调整按自身 ID 比较，并排除其原记录。应用提交时在同一事务中重算待保存差额，差额与预览不同时返回新预览。编辑其他字段时沿用已保存差额，主动修改目标时进入预览重算流程。写入失败返回可定位的字段或原因。ViewModel 在处理中的同次写入上锁，收到提交结果后才返回来源页面。进程中断后先重新读取已提交账本，由用户核实原操作结果。

### 记录时区、查询和页面状态

使用随包 IANA 数据解析选择的当地日期时间，持久化 UTC 毫秒、记录时区、偏移和本地日期。默认值在打开新增表单时取设备时间与时区。历史详情使用记录的时区信息。流水分页按 `(occurred_at_ms DESC, id DESC)` 的游标推进，日期筛选查询 `local_date`。查询展开账户组和一级分类，转账命中多个账户条件时只返回一条。备注用绑定参数执行字面子串匹配。为时间分页、本地日期、流水两侧、分类、层级排序和外键子键建立适用索引。

沿用 `material_ui` 和 `Navigator`，四个一级入口持有各自页面状态。流水、账户、分类管理分别在 `ui/<feature>/` 实现。ViewModel 以 `ChangeNotifier` 发布不可变状态，由 `ListenableBuilder` 渲染。表单、详情、筛选确认和选择器使用路由及返回值。只有确认应用才提交筛选，提交账本变动后按当前筛选刷新第一页和受影响余额。离开仍有输入的表单前确认，失败时保持页面和输入。

## Risks / Trade-offs

| 风险 | 处理 |
| --- | --- |
| Android 原生 SQLite 打包和时区接口依赖目标系统 | 在首个实现任务验证 Android 构建和 API 24 启动，同时验证私有存储路径及实际读取的设备时区。 |
| 多笔合法流水相加超过 SQLite 整数范围 | 读取受索引支持的账户变动，在 Dart 使用 `BigInt` 汇总。用大额交易测试余额、分组汇总和调整预览。 |
| 提交失败或来源列表继续使用旧分页游标 | 保留表单输入，提交成功后重启对应查询。用真实 SQLite 文件验证回滚、关闭后重开和稳定续页。 |
| 同时修改账户状态或补录旧流水使调整预览过时 | 将引用校验和差额重算放在写事务内。差额变化时返回新预览供再次确认。 |

## Migration Plan

1. 首次安装创建版本 1、初始化账本资源，然后进入流水页。首版的版本化交付物是 schema 快照。
2. 首次发布 schema 升级时，用 Drift 生成的测试还原已发布的旧结构，补充带真实币种、流水、引用和设置的测试数据。每次升级同时验证跨版本最终结构和迁移前后的数据语义。 [Drift 迁移测试](https://drift.simonbinder.eu/migrations/tests/)
