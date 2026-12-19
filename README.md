<div align="center">

# Where My Money

**离线优先、以 SQLite 为唯一事实源的个人记账应用**

[![CI](https://github.com/ISO-N/where_my_money/actions/workflows/ci.yml/badge.svg?branch=master&style=flat-square)](https://github.com/ISO-N/where_my_money/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.50.1-02569B?logo=flutter&logoColor=white&style=flat-square)
![Dart](https://img.shields.io/badge/Dart-3.14.0-0175C2?logo=dart&logoColor=white&style=flat-square)
![Android](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white&style=flat-square)

[功能](#功能) · [快速开始](#快速开始) · [数据安全](#数据安全) · [技术架构](#技术架构) · [本地开发](#本地开发)

</div>

`where_my_money` 是一款面向 Android 的个人财务应用。账户、交易、分类、标签、模板、计划、汇率和设置全部保存在本地 SQLite；应用不依赖服务端、云数据库或在线账号，运行时无需网络即可完成记账、统计、备份和恢复。

> [!IMPORTANT]
> Android 是当前发布与回归验证目标，最低支持 Android 7.0（API 24）。仓库保留了 Flutter 生成的其他平台壳，但 CSV、完整备份和恢复使用的文件通道由 Android SAF / MethodChannel 实现，其他平台不应视为已交付。

## 功能

- **账户与期初余额**：维护资产/负债账户和原币币种，设置期初余额、图标、颜色、顺序、隐藏状态及是否参与统计。
- **收入、支出与转账**：记录、修改和删除收入、支出及同币种/跨币种转账；一笔转账只保存为一条逻辑交易，账户两侧流水由账本事实派生。
- **分类、标签与效率工具**：支持两级收入/支出分类、扁平标签、普通模板，以及按日、周、月、年或每 N 个当地日运行的周期计划。
- **对账与账本校验**：按日期范围生成账户对账单、推进对账进度，并从交易事实独立重算余额以检查投影一致性。
- **多币种估值**：使用本地手工报价进行固定时点折算；缺失报价时明确区分“已折算部分”并单列未折算原币，不把部分结果宣称为总额。
- **统计与趋势**：提供分类/账户占比、收支趋势和资产趋势，支持日期、账户、分类及标签范围、周期明细和账单下钻。
- **CSV 与完整备份**：CSV 可导出全部存活交易或当前筛选范围；`.wmmbackup` 保存完整逻辑快照、关系、校验信息和墓碑，可用于空库恢复。
- **本地偏好**：配置默认显示币种、账本 IANA 时区、主题、日期与数字格式、每周起始日、金额遮罩和默认统计范围。

> [!NOTE]
> 当前尚未包含云同步/登录、自动汇率、账单文件导入、附件、日历/图库、组合账户、应用锁或 AI 功能。架构文档中的后续扩展设计不代表已经实现。

## 快速开始

需要以下环境：

| 依赖 | 要求 |
| --- | --- |
| Flutter | `3.50.1` stable，内置 Dart `3.14.0` |
| Android 工具链 | JDK 17；最低 API 24 |
| SQLite | 数据层测试要求 SQLite `3.37.0` 或更高版本 |

安装锁定依赖并运行到 Android 设备：

```bash
flutter pub get --enforce-lockfile
flutter devices
flutter run -d DEVICE_ID
```

将 `DEVICE_ID` 替换为 `flutter devices` 输出的目标设备标识。构建 APK：

```bash
flutter build apk --debug
flutter build apk --release --split-per-abi
```

Debug APK 生成在 `build/app/outputs/flutter-apk/app-debug.apk`。正式发布使用按 ABI 拆分的 release APK，需要本地的 `android/key.properties` 或 CI Secrets 提供签名配置；签名文件与密码不会提交到仓库。

## 数据安全

> [!WARNING]
> `.wmmbackup`、CSV 和临时数据库都包含明文财务数据。界面中的金额遮罩只影响显示，不会匿名化导出文件；备份中的 SHA-256 用于完整性校验，不是数字签名或加密。

- 完整备份包含所有业务表及软删除墓碑。恢复前会校验版本、文件数量与大小、路径、SHA-256、字段范围、UUID、引用、余额和统计指纹。
- 恢复只允许写入空库；已有任何业务行或墓碑的账本都不会被覆盖、合并或重置。导入和投影重建在同一目标事务中完成，失败时保持原库不变。
- CSV 是查看和交换格式，不是完整备份，也不能重新导入恢复账本。用户文本会防止表格公式注入，程序格式化的金额列保留精确值。
- 文件生成在应用私有临时目录中，通过 Android 系统文件选择器保存或分享；取消、失败和异常路径都会清理临时资源。

## 技术架构

应用基于 Flutter、Riverpod、GoRouter、Drift/SQLite、`timezone` 与 `archive`/`crypto` 构建。依赖方向与写链路保持单向边界：

```text
Presentation -> Domain <- Data
Widget/Controller -> Domain Service -> LedgerUnitOfWork(Data) -> Drift/SQLite
```

核心约束：

- SQLite 是账本事实源；Riverpod 只管理查询、输入和提交状态，账户余额投影是可重建缓存。
- 一次业务命令对应一个本地写事务；事务内重新读取并校验 revision，使用 CAS 更新，失败时整笔回滚。
- 金额固定以 `×100` 的整数存储，解析、折算、汇总和边界检查使用 `BigInt`，不使用 `double`。
- 时间以 UTC 毫秒保存，业务日期按账本 IANA 时区解释；删除采用保留修订号和墓碑的软删除。

主要目录：

| 路径 | 职责 |
| --- | --- |
| `lib/app/` | 启动、Provider 装配、路由和应用生命周期 |
| `lib/core/` | 金额解析、时钟、UUIDv7、日历、通用 `Result` 与错误模型 |
| `lib/domain/` | 纯 Dart 实体、值对象、服务与领域端口 |
| `lib/data/` | Drift Schema、DAO、事务、查询、备份恢复与 CSV 导出 |
| `lib/presentation/` | 各业务模块页面、Controller 和共享组件 |
| `test/` | 领域、真实 SQLite 数据层及 Widget/Controller 测试 |

进一步阅读：

- [离线优先架构与数据库 Schema 设计](docs/Flutter%20离线优先技术架构与本地数据库%20Schema%20设计文档.md)
- [ezBookkeeping 参考功能矩阵](docs/开源参考项目功能矩阵-ezBookkeeping.md)

`reference/ezbookkeeping` 是固定提交的语义参考子模块，不是本应用的依赖或构建目标。

## 本地开发

提交前至少运行以下检查：

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
git diff --check
timeout 2180s flutter test
```

当前测试套件记录为 **436 项**，因此全量超时上限为 `436 × 5 = 2180` 秒。测试数量变化后必须重新计算。只运行子集时，使用：

```bash
timeout <N>s flutter test <测试路径或文件>
```

其中 `N = 本次执行的测试条数 × 5`。若退出码为 `124`，应停止并定位阻塞位置，不要增大超时后重跑。数据层测试使用真实 SQLite，不通过 mock DAO 替代数据库约束和事务验证。

Schema、迁移快照和 Unicode 表由工具生成，不能手工修改。变更 Drift Schema 时，需要提升版本、保留历史快照、实现显式迁移，并补充旧库升级、外键、约束和投影重建测试。

CI 仅在推送到 `master` 和推送 tag 时触发，不对普通 pull request 自动运行；tag 构建会先运行测试，再构建并发布三个 ABI 的 release APK。
