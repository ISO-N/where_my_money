# Proposal

## Why

仓库目前没有任何自动化：改动是否通过静态检查、数据库测试是否仍然成立，全靠手工挑单条命令跑；安装包靠本地 `flutter build apk`，而 release 至今仍用 debug keystore 签名（`android/app/build.gradle.kts` 的 `buildTypes.release`）。这带来三个后果：主干的每次合并没有"这批改动至少能过静态检查与无设备测试"的证据；手工构建容易漏 ABI、漏版本号，或发出与已安装包签名不一致的包；依赖稳定发布物的下游工作（例如应用内更新）没有可靠来源。把主干验证与标签发布自动化，是后续发布相关能力的前提。

## What Changes

- 新增 `.github/workflows/ci.yml`：`master` 推送和手动触发时，在 ubuntu + JDK 21 + Flutter 3.50.1 上执行 `flutter analyze` 与 `flutter test`。`flutter test` 只覆盖 `test/`，天然不含需要设备或模拟器的 `integration_test/`；Linux 上补装系统 `libsqlite3` 供 Drift 测试使用。
- 新增 `.github/workflows/release.yml`：推送 `vX.Y.Z` 标签时构建 `--release --split-per-abi`（只出 `armeabi-v7a` 与 `arm64-v8a`），用专用 release keystore 签名，产出 `where-my-money-<version>-<abi>.apk` 与 `SHA256SUMS.txt`，并创建对应 GitHub Release。
- 发布前置校验：标签必须位于 `master` 上；标签必须匹配 `vX.Y.Z`；版本必须大于当前最新 release；版本号由标签决定——`--build-name` 为标签去掉 `v`，`--build-number` 为 `major*10000+minor*100+patch`。
- `android/app/build.gradle.kts` 改为按 `android/key.properties` 读取签名配置，文件缺失时回退现有的 debug 签名，保证本地不配置也能构建；CI 把缺失密钥视为失败，禁止静默发出 debug 签名的发布包。
- 新增 `android/key.properties.example` 作为本地配置模板；密钥由维护者生成并离线备份，CI 通过仓库 secrets 注入。
- **明确不做**：iOS／桌面／Web 构建；Google Play 上架；flavor；代码混淆与符号表上传；`dart format` 门禁（仓库当前 129 个文件不符合 Dart 3.14 formatter，全仓重排属于独立事项）；自动递增版本号（版本只由标签决定）；应用内更新页面（另立变更）。

## Capabilities

### New Capabilities

- `release-pipeline`: 主干推送的自动验证与标签发布的产物契约——触发条件、必须通过的检查、按 ABI 分割的安装包命名、签名稳定性与版本单调性。

### Modified Capabilities

无。本次不改变任何应用运行时行为，只改变代码如何被验证、制品如何被产出。

## Impact

- **构建配置**：`android/app/build.gradle.kts`（签名读取改为可选 `key.properties`）；新增 `android/key.properties.example`。`.gitignore` 无需改动，`android/.gitignore` 已忽略 `key.properties`、`*.jks`、`*.keystore`。
- **CI**：新增两个 workflow；依赖公开仓库 `ISO-N/where_my_money` 与四个 secrets（`KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`）。
- **版本**：`pubspec.yaml` 的 `version:` 保持为本地开发使用；发布版本由标签通过 `--build-name`／`--build-number` 覆盖，不与 pubspec 联动。
- **文档**：README 增加「构建与发布」一节，写明标签流程、密钥保管与失败原因；AGENTS 的命令表补一条发布说明。
- **测试**：不新增 Dart 测试，验证以 workflow 运行结果与 release 资产清单为准。仓库没有 remote，首次推送 `master` 与首个标签需要维护者自己完成。
- **风险**：release keystore 丢失会让已安装用户永久无法覆盖升级，没有任何补救手段，必须离线备份密钥文件与口令。
