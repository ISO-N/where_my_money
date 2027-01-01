<div align="center">
  <img src="assets/branding/app_icon.png" alt="Where My Money 应用图标" width="112" />

  # Where My Money

  **离线优先的中文多账本记账应用**

  [![Flutter CI](https://github.com/ISO-N/where_my_money/actions/workflows/ci.yml/badge.svg)](https://github.com/ISO-N/where_my_money/actions/workflows/ci.yml)
  ![Flutter](https://img.shields.io/badge/Flutter-3.50.4-02569B?logo=flutter&logoColor=white&style=flat-square)
  ![Dart](https://img.shields.io/badge/Dart-3.14.4-0175C2?logo=dart&logoColor=white&style=flat-square)
  ![Platform](https://img.shields.io/badge/Platform-Android%20first-3DDC84?logo=android&logoColor=white&style=flat-square)

  [功能特性](#功能特性) · [快速开始](#快速开始) · [测试](#测试) · [架构与数据](#架构与数据) · [构建与发布](#构建与发布) · [文档](#文档)
</div>

Where My Money 是一款使用 Flutter 构建的个人记账应用，以 Android 为首发平台。它把共享账户、多账本、商品明细、优惠分摊、收入扣项、汇率、资产估值和统计放进同一套本地数据模型中，打开即可记账，断网也能查看、修改和统计。

> [!NOTE]
> 数据默认保存在设备本地的 SQLite 数据库和附件目录中。联网只用于刷新公开汇率或查询历史报价，不上传账户、交易或金额信息。

## 功能特性

- **共享账户与多账本**：按银行、支付平台等分组管理资产和负债账户，每个账户可独立设置币种、类型、图标和期初余额；同一笔交易可拆分归属日常生活、旅行、工作等多个账本。
- **账本管理**：从「更多」或「切换账本」进入。可新建、改名、上下移动、设置默认付款账户、隐藏与恢复账本。历史交易仍可按账本名称搜索并计入汇总，删除前会核对关联记录和本机草稿。
- **账户管理**：编辑账户名称、分组、图标和颜色，调整顺序、停用与恢复；独立设置是否参与资产汇总，停用仍默认计入净资产。删除前检查历史交易、估值、默认账户、模板及周期事项引用。
- **完整小票与优惠分摊**：记录商品名称、数量、单价、分类和归属账本；输入实付金额后按原价比例分摊优惠，支持指定单项优惠、排除商品和最小货币单位余数分配。
- **按商品退款**：从原小票选择商品，记录部分或分次退货数量及实际退款，支持仅退差价。原付款与优惠保留，退款到账后冲减对应账本和分类的支出，并可查看、编辑或删除关联退款。
- **收入与多账户收付**：工资等收入支持多个加项与扣项，并可在净收入、毛收入口径间切换；支持多账户共同付款、跨币种转账及账户原币流水对账。
- **交易模板**：把常用账户、分类、备注、待填金额或待填明细保存为模板，在任意账本复用或另存；支持拖动或上下调整顺序、隐藏、恢复与删除，已隐藏模板不进入新单或周期规则的复制选项。
- **再记一笔**：打开支出、收入或转账详情，点「再记一笔」复用整单明细、优惠和收付拆分。默认使用当前时间，可切回原时间，核对后保存为新交易。
- **记账草稿**：从明细页的草稿提示或「更多 → 记账草稿」继续录入。可保留多份草稿，包括未完成的算式、商品、拆分收付和图片。默认自动保存，可改为退出时询问或关闭。草稿和草稿图片仅保存在本机，保存交易后才计入账目。
- **分类管理**：管理两级分类的名称、上级、图标、颜色、顺序、隐藏状态与账本显示范围；分类调整后，历史交易、退款、模板及分类统计统一跟随。
- **离线搜索**：从明细页跨月查账，组合关键词、日期、账本、账户、分类、类型、币种和金额范围；分别显示优惠分摊后的匹配明细金额与整单金额。
- **周期交易**：为房租、会员订阅和工资等逐条设置自动入账或到期确认，支持日、周、月和年周期；打开应用或回到前台时离线补齐，支持跳过、失败重试与重复入账保护。
- **汇率与本位币**：支持金额换算、搜索币种、切换换算基准和复制结果；提供 Frankfurter、20 个央行来源与离线自定义汇率，支持自动更新和缓存设置。每笔外币交易保留汇率快照，缺汇率时仍可保存原币记录。详见[汇率业务语义](docs/exchange-rates.md)。
- **资产估值**：为投资和固定资产账户记录历史估值，查看当前推算价值、累计净投入和累计增减值，并纳入资产趋势。
- **内置统计**：按分类、账户、币种、账本和时段分析收支，支持环形图、条形图、趋势图和资产趋势；图表与排行可下钻到相关交易。
- **移动端体验**：简体中文界面，适配窄屏、横屏、大字号和软键盘；提供跟随系统的浅色 / 深色主题，遵循系统“移除动画”设置，并保留焦点与滚动位置。顶栏只保留当前页常用动作，模板、分类、汇率、备份等低频工具收进有分组和说明的「更多」页；快捷记账的金额、数字键盘和保存固定在首屏。
- **软件更新**：从「设置 → 软件更新」手动检查 GitHub 正式版，Android 正式版支持系统后台下载、安装包校验和系统安装器升级；离线保留上次检查信息。详见[软件更新](docs/app-updates.md)。
- **备份与恢复**：导出包含账目、退款、分类目录、模板、周期规则和处理状态、设置及照片的完整备份，可选密码保护；支持完整替换、同一份个人数据的合并恢复、自动本机副本与恢复前副本。
- **离线预设**：内置账户类型、两级分类、图标、颜色和币种，分类语义与预设数据参考 ezBookkeeping。

## 快速开始

### 环境要求

- Flutter `3.50.4` stable（Dart `3.14.4`）
- JDK 21 和 Android SDK（构建与运行 Android 应用）
- 可选：macOS + Xcode（iOS/macOS）、Linux 或 Windows 桌面工具链

项目当前以 Android 为发布目标；其他平台保留 Flutter 工程脚手架，尚未作为正式发布平台验证。Web 不在产品范围内。

### 运行应用

```sh
git clone https://github.com/ISO-N/where_my_money.git
cd where_my_money
flutter pub get --enforce-lockfile
flutter run
```

`flutter run` 启动调试版 **WMM Debug**（包名 `wmm.kariscode.top.debug`）。调试版与正式版使用不同包名，可同时安装并各自保存账本与附件。

调试版可在「更多 → 调试 → 模拟数据 → 生成」补齐最近 6 个月的示例交易，便于验证收支、优惠分摊、多账户付款、估值、汇率和统计。示例数据只存在于调试构建。

## 测试

静态检查与本地测试：

```sh
flutter analyze --no-pub
flutter test --no-pub
```

运行单个测试文件或按名称筛选：

```sh
flutter test --no-pub test/receipt_test.dart
flutter test --no-pub test/widget_test.dart --plain-name "failed account creation"
```

- `test/` 覆盖领域计算、SQLite 迁移与事务、仓库持久化、ViewModel、组件交互、键盘焦点、减少动画、主题对比、系统深色、更多页导航和快捷记账可达性。
- 更新桥的 Kotlin 回归可用 `./android/gradlew -p android :app:testDebugUnitTest` 运行，需要 Android SDK。
- `integration_test/` 在真实 Android 设备上运行端到端账务流程。构建独立测试包并执行：

```sh
flutter build apk --debug --target-platform android-arm64 --target=integration_test/app_test.dart
flutter drive -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
```

将 `DEVICE_ID` 替换为 `flutter devices` 显示的设备标识。集成测试使用临时数据库与模拟汇率服务，不会写入正式账本；构建时加 `--dart-define=WMM_LIVE_RATES=true` 可另行记录真实来源连接结果，见[汇率真机验收](docs/exchange-rate-device-acceptance.md)。

一次运行账务、备份恢复和软件更新的离线回归时，将构建和驱动命令里的测试目标都换成 `integration_test/architecture_regression_test.dart`。

退款流程的真机验收与复现方法见[商品退款真机验收](docs/refund-device-acceptance.md)。驱动会将退款截图保存到 `build/integration_screenshots/`。测试目标会占用通用的 `app-debug.apk` 路径，结束后运行 `flutter build apk --debug --no-pub` 可恢复普通 WMM Debug 安装包。

账户资料编辑、停用与独立资产汇总、排序和删除保护的真机结果见[账户管理验收](docs/account-management-device-acceptance.md)，专项入口为 `integration_test/account_management_test.dart`。

账本改名、排序、默认付款、隐藏后查账与草稿保护的真机结果见[账本管理验收](docs/book-management-device-acceptance.md)，专项入口为 `integration_test/book_management_test.dart`。

记账草稿和「再记一笔」共用 `integration_test/transaction_draft_test.dart`。重启恢复、版本冲突、整单复用和金额核对见[记账草稿验收](docs/transaction-draft-device-acceptance.md)与[再记一笔验收](docs/duplicate-entry-device-acceptance.md)。

## 架构与数据

应用启动时打开本地 SQLite 数据库，将同一个 `MoneyRepository` 注入各页面。所有写入先经过领域校验，再在单个事务中提交并回读为不可变 `Journal` 快照，ViewModel 通过 `ChangeNotifier` 监听快照变化。

- `lib/domain/`：账户、交易、小票、分类、搜索、模板、周期规则、估值、汇率和统计的模型与纯业务规则。
- `lib/data/local/`：SQLite schema、迁移、事务写入、读取映射和附件目录管理。
- `lib/data/repositories/`：统一读写入口、写入串行化与快照发布。
- `lib/data/services/`：汇率服务和相机/相册封装。
- `lib/ui/core/`：主题、通用组件、选择器、动画和小票视图。
- `lib/ui/features/`：首页、记账、账户、分类、搜索、周期交易、汇率和统计页面及 ViewModel。

核心数据约束：

- 金额始终使用币种最小单位的整数保存和计算，避免浮点误差；商品数量与汇率使用精确十进制表示。
- 交易时间同时保存 UTC 时刻和原始时区偏移，日期分组与历史汇率按交易当地日期计算。
- 交易、账户流水、明细、汇率快照和附件记录在同一事务中提交，失败时整笔回滚。
- 历史交易保留保存时的汇率，联网刷新只影响后续交易和当前资产估值。
- 附件复制到应用管理的数据库同级 `.photos` 目录，数据库仅保存相对文件名。

更完整的模型与同步设计见 [架构文档](docs/architecture.md)，金额与验收口径见 [领域规则](docs/domain-rules.md)。

## 构建与发布

### 本地构建

```sh
flutter build apk --debug
flutter build apk --release --split-per-abi
```

发布产物位于 `build/app/outputs/flutter-apk/`：

- `app-armeabi-v7a-release.apk`
- `app-arm64-v8a-release.apk`
- `app-x86_64-release.apk`

> [!IMPORTANT]
> release 构建使用独立签名密钥，缺少签名配置时会明确失败。首次构建前请按 [Android release 签名配置](docs/android-release-signing.md) 生成并备份密钥，再复制 `android/key.properties.example` 为 `android/key.properties` 填写配置。不要提交 keystore 或密码。

### GitHub Actions

工作流位于 [`.github/workflows/ci.yml`](.github/workflows/ci.yml)，固定使用 Flutter `3.50.4` 和 Temurin Java 21：

- 推送到 `master` 时，按 `pubspec.lock` 安装依赖并运行 `test/` 下的全部单元测试和组件测试。
- 推送 tag 时重新测试该提交；仅当 tag 指向 `master` 历史中的提交、完整匹配 `v主版本.次版本.修订号+构建号` 且测试通过时，才构建并校验 split APK，再运行更新桥的 Kotlin 回归。全部资源上传后公开对应 GitHub Release。
- 发布使用工作流内置的 `GITHUB_TOKEN`，无需个人访问令牌；重跑工作流会覆盖已有 Release 的同名 APK 附件。
- 自动发布需要四个仓库级 Secrets，以及用于独立校验证书的仓库变量 `ANDROID_RELEASE_CERT_SHA256`，详见 [Android release 签名配置](docs/android-release-signing.md)。

发布步骤：

1. 更新 `pubspec.yaml` 中的版本号和构建号，并将提交合入 `master`。
2. 在目标提交上创建并推送 tag：

```sh
git switch master
git pull --ff-only origin master
git tag -a v1.0.0+1 -m "Release v1.0.0+1"
git push origin v1.0.0+1
```

CI 的测试阶段执行 `test/` 下的本地测试和更新契约检查，发布阶段另行执行更新桥的 Kotlin 回归；`integration_test/` 需要设备的流程需在本地真机完成。

## 路线图

以下功能已在产品需求中规划，尚未在当前版本实现：

- 日常账单导入、匹配与查重
- 自托管 Go 同步服务及多设备冲突处理

## 文档

| 文档 | 内容 |
| --- | --- |
| [产品需求](docs/product-requirements.md) | 产品方向、功能范围、交互提案与交付顺序 |
| [领域规则](docs/domain-rules.md) | 账户、账本、优惠、收入、估值、汇率和共享账户验收算例 |
| [与 ezBookkeeping 的业务语义对照](docs/business-semantics-comparison.md) | 两侧源码的完整业务目录、重合关系、实现差异、来源与迁移边界 |
| [架构设计](docs/architecture.md) | 客户端分层、本地模型、离线预设与同步设计 |
| [UI / UX / Motion](docs/ui-ux-motion.md) | 视觉语言、页面状态、动效、无障碍与适配规范 |
| [Android 发布签名](docs/android-release-signing.md) | 密钥生成、本地签名、GitHub Secrets 与 APK 校验 |
| [软件更新](docs/app-updates.md) | 设置入口、版本检查、后台下载、系统安装与发布约定 |
| [AGENTS.md](AGENTS.md) | 面向编码代理的仓库约定、常用命令和排查指南 |

界面字体使用 Instrument Sans 和 Line Awesome，第三方许可文本位于 [`assets/licenses/`](assets/licenses/)；应用图标源与生成说明位于 [`assets/branding/`](assets/branding/)。
