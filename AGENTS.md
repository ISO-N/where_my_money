# AGENTS.md

## 项目概览

Where My Money 是一款中文、离线优先的跨平台记账应用，以 Android 为首发平台，同时保留 Flutter 的 iOS、macOS、Linux、Windows 和 Web 工程。每台设备保存完整个人数据；后续可由自托管 Go 服务同步同一用户的多个设备。

技术栈：

- Flutter 3.50.4 / Dart 3.14.4
- `sqflite` 本地 SQLite，`sqflite_common_ffi` 用于桌面与测试
- `ChangeNotifier` ViewModel 加 `MoneyRepository` 统一数据入口
- `flutter_lints` 静态检查，`flutter_test` 单元与组件测试，`integration_test` 真机流程测试
- Android 发布包使用独立 release 签名，GitHub Actions 构建并发布 split APK

## 目录与架构

- `lib/domain/`：账户、账本、交易、小票、估值、汇率、统计模型与纯业务规则。
- `lib/data/local/`：SQLite schema/迁移、事务写入、读取映射、模板存储和附件目录管理。
- `lib/data/services/`：联网汇率和相册/相机封装。
- `lib/data/repositories/`：`MoneyRepository` 校验输入、串行化写入并发布不可变 `Journal` 快照。
- `lib/ui/core/`：主题、通用组件、选择器、动画、小票视图和生成后的图标映射。
- `lib/ui/features/`：按 home、entries、accounts、categories、statistics、rates 组织的页面与 ViewModel。
- `lib/data/debug/`：仅调试构建可用的示例账本生成逻辑。
- `test/`：领域、存储、ViewModel、组件和回归测试；共享夹具在 `test/fixtures/`。
- `integration_test/`：在真实设备上运行的端到端账务流程；驱动入口为 `test_driver/integration_test.dart`。
- `tool/`：应用图标生成和预设导入脚本。
- `docs/`：产品需求、领域规则、架构、UI/UX 动效及 Android 发布签名文档。
- `reference/`：刷新离线预设时才需要的参考仓库内容，不要当作应用运行时代码。

业务规则、金额口径和验收算例以 `docs/domain-rules.md`、`docs/architecture.md` 和 `docs/ui-ux-motion.md` 为准。README 提供产品特性、运行、测试、架构与发布概览，技术细节优先查上述文档和源码。

## 环境与初始化

- 使用 Flutter `3.50.4` stable；CI 固定该版本，并在 Android release 构建中使用 Temurin Java 21。
- 安装依赖并严格遵循锁文件：

```sh
flutter pub get --enforce-lockfile
```

- 需要改动依赖时运行 `flutter pub get` 并提交更新后的 `pubspec.lock`，不要手工编辑锁文件。
- iOS/macOS 构建需要 macOS 与 Xcode；Linux、Windows 桌面构建需各自平台工具链。日常静态检查和测试不依赖这些平台工具链。

## 开发与运行

- 启动 Android 调试版（包名 `wmm.kariscode.top.debug`，应用名 `WMM Debug`）：

```sh
flutter run
```

- 启动 Android release 版（包名 `wmm.kariscode.top`，应用名 `Where My Money`）：

```sh
flutter run --release
```

release 构建必须先按 `docs/android-release-signing.md` 配置签名；缺少签名参数或密钥文件时构建会主动失败。调试版与正式版使用不同包名，可同时安装，各自拥有独立本地账本和附件。

调试版「更多 → 调试」提供「模拟数据 → 生成」，会补齐最近 6 个月的示例交易，并保留手动录入、编辑和删除的结果。`integration_test` 的示例数据测试也依赖此调试入口。

## 测试与检查

- 运行全部本地测试（领域、存储、ViewModel、组件）：

```sh
flutter test --no-pub --concurrency=2
```

- 只运行一个测试文件或一组测试：

```sh
flutter test --no-pub test/receipt_test.dart
flutter test --no-pub test/widget_test.dart --plain-name "failed account creation"
```

- 运行静态检查：

```sh
flutter analyze --no-pub
```

- 提交前至少保证 `flutter analyze --no-pub` 和 `flutter test --no-pub --concurrency=2` 通过。CI 实际执行 `flutter test --no-pub --reporter expanded`；`--concurrency=2` 用于本机更稳定地复现测试。
- 修改金额、分摊、余额、统计、迁移或持久化逻辑时，在 `test/` 增加或更新回归测试。数据库测试使用 `sqfliteFfiInit()`、`databaseFactoryFfi` 和临时目录；组件中的异步数据库操作参考现有 `tester.runAsync(...)` 和等待 `MoneyRepository` 通知的写法。
- 当前测试夹具覆盖：金额精度与分摊、多账户收付、收入与优惠口径、模板、SQLite v1–v4 → v5 迁移、事务回读校验与回滚、重启持久化、估值、汇率快照、备份恢复、软件更新、统计下钻、键盘与焦点、减少动画。
- 真机集成测试需要 ARM64 Android 设备。先构建独立测试包（包名后缀 `.integration`），再用驱动运行：

```sh
flutter build apk --debug --target-platform android-arm64 --target=integration_test/app_test.dart
flutter drive -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
```

把 `DEVICE_ID` 替换为 `flutter devices` 显示的设备标识。集成测试使用临时数据库和故意失败的汇率服务，不会写入正式账本。

完整的离线回归入口为 `integration_test/architecture_regression_test.dart`，同时运行账务、备份恢复和软件更新；使用时同步替换上面构建和驱动命令中的 `--target`。

## 代码风格与约定

- 沿用 `analysis_options.yaml` 中的 `package:flutter_lints/flutter.yaml`，通过 `flutter analyze` 验证。现有代码未统一为全局 formatter-clean，不要执行全仓库批量格式化；只格式化本次改动的 Dart 文件，例如：

```sh
dart format path/to/changed_file.dart
```

- 使用 Dart 3 语言特性，保持现有简洁写法（模式匹配、记录、集合 `if/for`、扩展表达式）。不要添加未使用的抽象层或额外状态管理库。
- 导入顺序沿用 Dart 约定：`dart:*`、空行、第三方包、空行、项目内相对导入。源码主要使用相对导入；测试按现有文件风格使用 `package:where_my_money/...`。
- 业务金额一律以币种最小单位的整数保存和计算（如分）；不要把金额存成 `double`。商品数量和十进制汇率保留精确十进制字符串或整数比例，使用 `BigInt`/`amount_calculation.dart` 的规则处理中间值，最终舍入只发生在规定的边界。
- 交易时间同时保存 UTC 时刻与原始时区偏移；按“交易当地日期”分组和查询历史汇率，不要用设备当前时区替代保存的偏移。
- `Entry.validate`、`ReceiptTotals`、`Report`、`AccountSummary` 等领域规则是账务一致性的源头。修改 UI 时不要在页面复制一套金额或分摊算法；应补充领域测试。
- 所有跨表写入必须经 `MoneyRepository`/`MoneyDatabase` 在单个 SQLite 事务内提交，并在事务中回读验证；失败时整笔回滚，附件文件也要清理或延迟删除。读取结果以不可变 `Journal` 快照发布，ViewModels 监听仓库变更。
- 修改 schema 时递增 `MoneyDatabase` 版本并同步更新 `upgradeSchema`，保留旧版本升级路径和迁移测试。不要只修改 `createSchema` 而遗漏升级分支。
- 金额展示使用 `formatAmount`/`displayMoney` 等现有工具，并按币种精度处理；零、缺失汇率、负值和未填值遵循 `docs/ui-ux-motion.md` 的表意规则。
- UI 文案以简体中文为主。新增页面和组件沿用现有主题色、Instrument Sans + Line Awesome、圆角、间距和 48dp 最小触控目标，不要硬编码新的视觉体系。
- 所有自定义动画必须读取 `MediaQuery.disableAnimationsOf(context)`（或 `MoneyMotion.of(context)`），在系统启用“移除动画”时直接到终态。保持列表、键盘、焦点和滚动位置恢复行为，参考现有组件测试。
- 新增用户可见状态时覆盖加载、空、失败、重试、禁用和重复提交保护。错误文案使用面向用户的中文，对校验失败不得静默吞掉或只打印日志。
- `lib/domain/presets.g.dart` 和 `lib/ui/core/preset_icons.g.dart` 是生成文件，不要手工编辑；修改预设来源后运行 `tool/import_presets.mjs` 并连同字体和许可文件一起检查。生成脚本需要 `reference/ezbookkeeping`、Node（支持直接读取 TypeScript/JSON）、`npm`、`tar` 和 `dart`。
- 更新发布兼容性的唯一来源是 `tool/update_contract.json`；修改后运行 `dart run tool/generate_update_contract.dart`，提交生成的 Dart/Kotlin 文件，并用 `dart run tool/generate_update_contract.dart --check` 验证。不要分别手改两端的版本、ABI 或安装包命名规则。
- 平台目录（`android/`、`ios/`、`macos/`、`linux/`、`windows/`、`web/`）多为 Flutter 模板生成内容，除非任务明确涉及平台能力，否则不要顺手改动。
- 品牌图标源在 `assets/branding/`，重新生成全部平台图标使用：

```sh
uv run --python 3.12 tool/generate_app_icons.py
```

## 构建与发布

- 构建 Android 调试 APK：

```sh
flutter build apk --debug
```

- 构建 Android release split APK（需要签名配置）：

```sh
flutter build apk --release --split-per-abi
```

产物位于 `build/app/outputs/flutter-apk/`，包括 `app-armeabi-v7a-release.apk`、`app-arm64-v8a-release.apk` 和 `app-x86_64-release.apk`。

发布流程：

1. 按 `docs/android-release-signing.md` 配置本地或 GitHub Secrets 中的 release 签名信息。
2. 更新 `pubspec.yaml` 的版本号和构建号，将改动合入 `master`。
3. 在目标提交上创建并推送与版本和构建号完整匹配的 tag，例如 `v1.0.0+1`。
4. `.github/workflows/ci.yml` 会先执行全部本地测试；只有 tag 指向 `master` 历史中的提交且测试通过时，才构建 split APK 并上传到对应 GitHub Release。发布依赖 Java 21、四个仓库级 Secrets 和独立的 `ANDROID_RELEASE_CERT_SHA256` 仓库变量；构建后校验包信息、签名和固定证书。不要提交 keystore、`android/key.properties` 或密码。

当前 CI 的测试阶段执行 `test/` 下的本地测试和更新契约检查，发布阶段另行执行更新桥的 Kotlin 回归；不执行 `integration_test/`，真机流程需按上面的命令在本地设备完成。

## 安全与数据约束

- 默认离线优先：首屏和保存不能等待网络汇率刷新。联网请求只发送币对和日期，不发送金额、账户或交易内容。
- 附件先由 `image_picker` 选择/拍摄，再由仓库复制到应用管理的数据库同级 `.photos` 目录；数据库只保存相对文件名。不要直接在数据库中保存外部绝对路径。
- 正式数据与调试数据分属不同 Android applicationId，不可让调试工具绕过 `kDebugMode` 写入 release 账本。
- 银行/支付类敏感信息不要写入日志、测试断言输出或提交到仓库。测试使用的账户名、金额和汇率仅为本地夹具。
- GitHub Release 签名密钥只通过 Secrets 注入；任务结束必须删除临时 keystore。

## 常见问题与排查

- `flutter pub get` 改动锁文件：确认是否使用了不同 Flutter/Dart 版本；CI 固定 Flutter 3.50.4，提交前恢复 `pubspec.lock` 并尽量使用 `--enforce-lockfile`。
- release 构建报签名缺失：检查 `android/key.properties` 或四个 `ANDROID_KEYSTORE_*` 环境变量及真实 `.jks` 路径；不要用 debug 签名绕过 release 校验。
- 测试中数据库操作卡住或竞态：优先复用现有 `sqflite_common_ffi`、临时目录和 `await tester.runAsync(...)` 模式，避免在 `pumpAndSettle` 外直接等待未完成的异步数据库任务。
- 测试因动画或文案超时：检查是否读取了减少动画设置、是否等待 `MoneyRepository` 通知后再断言，以及目标文本是否受到小屏幕/字体缩放影响。
- 模拟数据或预设图标缺失：确认使用的是 debug 构建，并重新运行对应生成脚本；不要手改 `.g.dart` 文件。
- 重构后发现历史交易分组或汇率日期错误：核对交易保存的 `offset`、`localTime` 和汇率快照，而不是只看设备当前时区。

## 子代理调度规则

1. **同步阻塞**：派发当前批次后必须**停止后续输出并保持等待**，严禁在结果返回前触发新调用。
2. **按批推进**：仅在当前批次所有子代理全部返回结果后，才允许调度下一批次，循环直至任务完成。
3. **禁止调用**：凡是属于常规逻辑推理、信息整合、文本润色、格式排版、以及主代理单次回复即可解决的任务，**一律由主代理自行完成，严禁调用子代理**。
4. **异常恢复**：若某个子代理意外停止或中断，**必须优先让同一个子代理继续执行/恢复续跑**，严禁直接新开一个子代理替代；仅在该子代理确认无法恢复时，才可说明原因并按异常流程处理。
