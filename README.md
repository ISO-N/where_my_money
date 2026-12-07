# Where My Money

离线优先的 Android 个人记账应用。单设备、单用户、单本地账本，安装即用，不需要注册或服务端；账本数据不联网，网络仅用于检查与下载更新。

用 Flutter 和 Drift（SQLite）实现：账户与多币种流水、两级分类与标签、票据图片、批量处理、账户对账与流水迁移、交易模板与周期计划，以及从应用内检查、下载并安装新版本的更新页面。账本、图片和图标全部存放在应用私有目录且不会上传；网络只用于获取发布信息与下载安装包。

## 功能

主导航分四个分区：**流水**、**账户**、**模板与计划**、**设置**（分类与标签管理在设置内进入）。窄屏用底部导航栏，宽屏（≥ 600dp）切换为侧边导航并把内容限宽居中。

### 流水

- 四类流水：收入、支出、转账（同币种或跨币种双侧金额）、余额调整（保存为独立的固定差额流水）。
- 单笔可带账户、同类型分类、金额、发生时间、备注、最多 10 个标签和最多 10 张票据图片。
- 保存发生时刻和当时的时区；设备切换时区后，历史流水的日期与筛选结果保持不变。
- 列表按发生时间倒序并以 ID 稳定排序；按日期范围、类型、账户、分类、标签（包含全部／任一／均不包含）和备注组合筛选。
- 批量录入：逐笔加入待提交列表，最后一次提交；列表多选后可批量改分类、改来源账户、增删标签或删除，整批校验失败时定位到具体流水并保留原数据。
- 本地草稿：新建、编辑、批量三个槽位，可自动保存并在下次进入时继续或丢弃。

### 账户

- 两级账户：一级账户组按币种汇总余额，二级资金账户用于记账与对账；支持现金、活期、信用卡、虚拟账户、债务、应收款、投资、储蓄账户和存单九种类型。
- 每个资金账户独立币种；非零初始余额自动生成起始调整流水；已有流水后锁定币种。
- 信用卡可设额度与账单日，列表可切换欠款或可用额度展示。
- 对账：按选定日期区间和对账时区查看期初、逐笔、期末余额及未对账笔数；确认后再修改该区间流水会保留复核标记。
- 流水迁移：把来源账户的全部流水迁入同币种的目标账户，出现同账户转账冲突时列出并整次回滚。
- 图标：内置图标库，也可从本机导入 PNG 或自包含 SVG，与分类共用同一图标库。

### 分类与标签

- 收入、支出、转账各自维护两级分类，二级分类继承父类型；内置预设可一键添加，重复项跳过且保留已有图标、颜色和排序。
- 分类支持排序、隐藏与恢复，删除前检查子分类及流水、模板引用。
- 标签组与标签名在账本内唯一（去空白 + NFC 归一后精确判重，保留大小写），支持换组、组内排序、隐藏恢复和按行批量创建。
- 一笔流水最多 10 个不同标签；隐藏项仍可在历史流水与筛选中使用。

### 模板与计划

- 普通模板保存收入、支出或转账的账户、分类、金额、标签和备注；打开模板只预填表单，保存流水后才改变余额。
- 周期计划支持每日、每周、每月（1–28 日／倒数第 2、3 日／月末）、每年和每 N 天，并保存计划时区、开始日、可选结束日和入账时间。
- 月历按计划时区展示期次及状态（未到期、已入账、待处理、已跳过）。
- 自动补记在冷启动、回到前台和前台到期时触发，按原定发生时间补齐；同一计划的同一名义日期最多入账一次，删除已生成流水也不会重记。
- 可暂停单个计划，或在设置中关闭全局自动入账。

### 设置

分类管理、标签管理、信用卡展示方式、草稿自动保存开关、计划自动入账开关、版本与更新（检查最新正式发布、按架构下载安装包并交给系统安装器）、本地账本说明与账本数据版本。

## 技术栈

| 用途 | 选型 |
| --- | --- |
| 界面 | Flutter 3.50.1 · Dart 3.14 · `material_ui`（Material 3） · `Navigator` |
| 状态管理 | 页面级 `ChangeNotifier` + `ListenableBuilder`，构造函数注入 |
| 数据库 | Drift 2.35 · `sqlite3` 3.9（`NativeDatabase.createInBackground`，WAL、`synchronous=FULL`、外键、5s busy timeout） |
| 金额与文本 | 最小单位 `int`、余额 `BigInt`、`unorm_dart`（NFC 判重） |
| 时间与调度 | `timezone`（内置 IANA 数据）、`AppLifecycleListener`、单次 `Timer` |
| 媒体 | `image_picker`、`file_picker`、`flutter_svg`、`dart:io`、Kotlin `MethodChannel` |
| 代码生成与测试 | `build_runner`、`drift_dev`、`flutter_lints`、`integration_test` |

界面代码统一 `import 'package:material_ui/material_ui.dart';`，不直接引用 `package:flutter/material.dart`；仓库没有引入 provider / riverpod / bloc / go_router，分层与注入方式沿用现状。

## 架构

```mermaid
flowchart LR
    View["页面 · ui/features"] --> VM["ViewModel · ChangeNotifier"]
    VM --> UC["用例 · domain/use_cases"]
    VM --> Iface["数据接口 · domain/repositories"]
    UC --> Iface
    Iface -. 实现 .-> Repo["Drift Repository · data/repositories"]
    Repo --> DB[("SQLite · Drift")]
    Repo --> Files["应用私有文件"]
    Lifecycle["启动 · 前台 · 到期计时器"] --> UC
```

| 层 | 职责 |
| --- | --- |
| `app/` | 应用装配：`LedgerStore` 作为组合根创建数据库、Repository 和用例；`LedgerBootstrap` 处理开库失败与重试；`LedgerShell` 承载主导航。 |
| `ui/` | 页面与页面级 ViewModel，只持有不可变界面状态；依赖通过构造函数注入，页面销毁时取消订阅。 |
| `domain/` | 纯 Dart 领域层：金额、时区、余额与校验规则、Repository 接口，以及批量、迁移、对账、补记等跨对象用例。 |
| `data/` | Drift 表与实现：事务、行映射、写入队列、文件发布与清理、平台通道适配。 |

跨对象业务（批量写入、账户迁移、确认对账、计划补记）由用例在**一个** SQLite 事务内编排，不在事务里调用会再次排队的公开写入接口。

## 目录结构

```text
lib/
├── app/                  装配、启动引导、主导航外壳、LedgerStore
├── domain/
│   ├── models/           账户、流水、分类、标签、模板、计划等不可变对象
│   ├── money/            最小单位金额与币种精度
│   ├── time/             交易时刻与计划名义日期的解析
│   ├── services/         余额、调整、模板、标签、周期日期等纯函数规则
│   ├── repositories/     数据接口
│   └── use_cases/        批量、迁移、对账、补记
├── data/
│   ├── database/         Drift 表、开库器、写入队列、迁移入口
│   ├── repositories/     Drift 实现与行映射
│   ├── media/            文件发布、租约与垃圾清理
│   ├── platform/         Android 通道与选择器适配
│   └── resources/        内置币种与分类预设（生成文件）
└── ui/
    ├── core/             主题、布局、通用组件、图标
    └── features/         流水、账户、分类、标签、模板与计划、设置
test/                     领域、数据、Drift 迁移与组件测试
integration_test/         端到端流程与中断恢复验收
test_driver/              flutter drive 驱动
tool/                     资源生成脚本与真机中断验收脚本
drift_schemas/            Drift 版本化 schema 快照（v1–v6）
docs/                     产品、交互、架构、数据库、边界与布局文档
openspec/                 能力规格与变更提案
```

## 关键设计

- **金额**：按币种小数位把输入转成最小单位整数，聚合余额用 `BigInt`；单个落库金额绝对值上限 `kMaxMinorAmount`（`999999999999999`）。不做在线换汇，跨币种转账两侧分别按各自币种保存。
- **时间**：流水保存发生时刻与时区；计划保存计划时区。`ScheduledDateCalculator` 只枚举名义日期，`LedgerTimeService` 再把名义日期解析成实际 UTC 时刻，两处同样服务于月历和补记，因此 23／25 小时的夏令时日子、闰日和短月都不会走样。
- **写入**：单数据库 isolate + 一个写入队列串行化写操作，事务内重新读取最新引用再校验，失败整体回滚并保留可编辑输入。
- **离线与隐私**：`android:allowBackup="false"`，账本、媒体副本、草稿与图标只留在应用私有目录，不上传到任何服务；应用声明 `INTERNET` 与 `REQUEST_INSTALL_PACKAGES`，但网络只用于检查最新正式发布与下载其安装包，账本读写、对账、计划补记等既有能力完全不依赖网络；内置分类、币种与图标随应用打包。
- **媒体**：先把文件完整复制、校验并同步到新路径，再提交数据库引用；替换成功前旧图仍可读；清理时同时考虑流水、草稿、图标和进行中的编辑会话。
- **数据库升级**：`onUpgrade` 在同一事务内执行逐版迁移并运行 `PRAGMA foreign_key_check`，任一步失败整体回滚，界面显示原因并提供重试。

## 环境要求

- Flutter 3.50.1（Dart 3.14.0），JDK 17+，Android SDK（minSdk 24，`ANDROID_HOME` 已指向 SDK）。
- 在 Linux 上运行数据库测试还需要系统 `libsqlite3`。
- 用 `flutter doctor` 确认 Android 工具链可用。
- 仅在重新生成内置资源时需要 Python 3。

## 快速开始

```bash
flutter pub get
flutter run            # 连接设备或启动模拟器后运行
```

Drift 生成的 `*.g.dart` / `*.steps.dart` 已随仓库提交，只有修改 `lib/data/database/tables.dart` 或数据库定义后才需要重新生成：

```bash
dart run build_runner build --delete-conflicting-outputs
```

> [!NOTE]
> `reference/` 是本地参考源码目录，不纳入版本控制，仅用于对照行为和生成内置资源。

## 数据库与迁移

- 表定义集中在 `lib/data/database/tables.dart`，共 21 张表；当前 `schemaVersion` 为 6。
- `build.yaml` 在 `drift_dev` 中登记 `app_database`、`schema_dir` 和 `test_dir`。
- 修改结构后提高版本号并重新生成迁移：

  ```bash
  dart run drift_dev make-migrations
  ```

  提交新的 `drift_schemas/app_database/` 快照、`app_database.steps.dart` 和相邻版本的迁移测试。生成文件（`*.g.dart`、`*.steps.dart`、快照与 `test/drift/**/generated/`）全部入库，不要手改。
- 迁移测试位于 `test/drift/app_database/`，使用 `test/support/` 中的历史账本数据夹具验证结构与数据。

## 测试与验收

```bash
timeout 30s flutter analyze
timeout 30s flutter test test/domain/money_test.dart          # 单个文件
timeout 30s flutter test test/data/transaction_repository_test.dart --plain-name "用例名"
timeout 30s flutter test integration_test/ledger_flow_test.dart -d <device-id>
```

- `test/domain/` 纯规则与金额；`test/data/` Repository 与控制器；`test/drift/` 迁移；`test/widget/` 页面流程。
- 集成测试需要设备或模拟器；`test/support/test_ledger.dart` 的 `openTestLedger()` 提供内存账本与固定时钟，只供 `test/widget/` 与 `test/data/` 使用。
- 真机中断验收脚本会在写事务中间 `am force-stop` 后重开账本，检查只存在完整的前后状态且不重放：

  ```bash
  bash tool/scheduled_interruption_acceptance.sh <device-id> [--with-reboot]
  bash tool/template_interruption_acceptance.sh <device-id> [--with-reboot]
  ```

  脚本用 `flutter drive` 覆盖安装（不卸载）以保留被强杀进程写下的账本；证据（日志与 `report.md`）写入 `build/*_acceptance/`。

> [!WARNING]
> 仓库约定（见仓库根的 `AGENTS.md`）：默认不跑测试；需要时只运行受影响的最小范围，命令一律加 `timeout`，单次不超过 30 秒，禁止执行无过滤的全量测试。超时（退出码 124）即停止并报告卡住的位置，不要放大超时重跑。

## 构建与发布

### 版本只由标签决定

推送 `v<主>.<次>.<修订>` 标签触发发布，标签之外没有第二个版本来源：

- 版本名是标签去掉 `v`：`v1.2.3` → `1.2.3`。
- 版本号由版本名推导：`主*10000 + 次*100 + 修订`，`v1.2.3` → `10203`；按 ABI 分割构建时 Flutter 再给每个 ABI 加固定偏移（`armeabi-v7a` +1000、`arm64-v8a` +2000）。
- `pubspec.yaml` 的 `version:` 只服务本地开发（`flutter run` 显示的版本与本地构建的版本号），不参与发布；发布流程用 `--build-name` / `--build-number` 覆盖它。

发布前有三道守卫，任一不满足都在开始构建前失败：标签必须是 `v<主>.<次>.<修订>`；标签所指提交必须在 `master` 历史上；版本必须高于当前最新的 release。

### 发布的产物

一次成功发布恰好包含三个资产：

- `where-my-money-<版本>-armeabi-v7a.apk`
- `where-my-money-<版本>-arm64-v8a.apk`
- `SHA256SUMS.txt`（在下载目录里 `sha256sum -c SHA256SUMS.txt` 校验）

不产出 `x86_64`（只对模拟器有意义）。所有发布包都用同一把 release 密钥签名，因此能覆盖安装同应用标识的既有版本，并保留原应用私有目录里的账本。

### 本地配置 release 签名

仓库里没有密钥文件，干净克隆可以直接构建，只是 release 包由调试密钥签名，不能分发：

```bash
cp android/key.properties.example android/key.properties
# 按文件内注释填入 storeFile / storePassword / keyAlias / keyPassword
flutter build apk --release
```

`android/key.properties` 已被 git 忽略；`android/app/build.gradle.kts` 在它存在时构造 release 签名配置，不存在时回退到调试密钥。

> [!CAUTION]
> 发布密钥只生成一次，必须离线备份 `.jks` 与全部口令。密钥丢失后已安装用户再也无法覆盖升级——Android 拒绝签名不一致的安装包，没有任何技术补救手段。

CI 从仓库 secrets 注入同一把密钥（`KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`）；任一为空时发布在构建前失败，不会发出调试签名的包。

### 自动化

| workflow | 触发 | 做什么 |
| --- | --- | --- |
| `.github/workflows/ci.yml` | 推送 `master`、手动触发 | JDK 21 + Flutter 3.50.1 + 系统 `libsqlite3-dev`，依次执行 `flutter pub get`、`flutter analyze`、`flutter test` |
| `.github/workflows/release.yml` | 推送 `v*` 标签 | 三道守卫 → 写入 `key.properties` → 按 ABI 构建并签名 → 重命名产物、生成 `SHA256SUMS.txt` → 创建 GitHub Release |

`flutter test` 不带路径参数时只收集 `test/`，所以 `integration_test/` 不参与 CI：那些流程仍然需要真机或模拟器，只在本地或验收时运行。CI 跑全量 `test/` 与上文"默认不跑全量测试"的约定不冲突，那条约定约束的是开发机上的手工命令。

## 内置资源生成

`lib/data/resources/currencies.dart` 与 `category_presets.dart` 由脚本从本地参考项目生成，不要手改：

```bash
python3 tool/generate_bundled_resources.py
```

## 文档

| 文档 | 内容 |
| --- | --- |
| [产品需求](docs/where-my-money-prd.md) | 首期模块、需求编号、验收场景与非目标 |
| [交互设计](docs/where-my-money-interaction-design.md) | 页面结构、返回路径、表单校验与失败反馈 |
| [技术架构](docs/where-my-money-technical-architecture.md) | 分层、选型、写入／计划／媒体流程与迁移方式 |
| [数据库设计](docs/where-my-money-database-design.md) | 表结构、约束、事务边界、索引与升级要求 |
| [边界规则](docs/where-my-money-bookkeeping-edge-cases.md) | 金额精度、时区、补记去重等边界场景（E 编号） |
| [前端布局规格](docs/frontend-spec.md) | 页面与组件清单、断点、文案与交互现状 |
| [可点击原型](docs/where-my-money-wireframes.html) | HTML 线框，含五条评审路径 |
| [文档索引](docs/README.md) | 以上文档的入口汇总 |

## 规格与变更流程

项目采用 OpenSpec 的 spec-driven 流程：行为先写进能力规格，再按变更提案实现，最后归档。

- `openspec/specs/` 保存 15 项已同步能力：`offline-ledger`、`account-management`、`ledger-transactions`、`transaction-categories`、`transaction-tags`、`batch-transactions`、`account-reconciliation`、`account-transaction-migration`、`transaction-attachments`、`transaction-drafts`、`custom-icons`、`transaction-templates`、`scheduled-transactions`、`ui-layout`、`release-pipeline`。
- `openspec/changes/` 存放进行中的提案（`proposal.md`、`design.md`、`specs/`、`tasks.md`），`openspec/changes/archive/` 保存已交付的变更记录。
- 常用命令：

  ```bash
  openspec list --json
  timeout 30s openspec validate <change-name> --strict --no-interactive
  ```

## 范围

首期只覆盖 Android：单设备、单用户、单本地账本。已交付的能力对应上文功能清单；仓库保留了 iOS、桌面与 Web 的平台目录，但未在本期验收。

明确不在首期范围：设备定位与地图、在线汇率、账单导入导出、备份恢复与云同步、用户认证、AI 功能。统计属于首期范围：账户页顶部提供只读概览组件区，并提供按期间、过滤器与维度的统计与资产走势视图。
