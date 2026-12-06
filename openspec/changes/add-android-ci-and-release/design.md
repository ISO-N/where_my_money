# Design

## Context

动机见 `proposal.md` 的 Why；行为契约见 `specs/release-pipeline/spec.md`。与实现相关的现状：

- 仓库没有任何 CI 配置，也**没有 git remote**；`master` 停在 `init: 项目初始化`，落后 `dev` 34 个提交。首个远端按已确认的决定使用公开仓库 `ISO-N/where_my_money`。
- 工具链：Flutter 3.50.1 / Dart 3.14.0、AGP 9.3.1、Gradle 9.5.0、Kotlin 2.4.20；本地 JDK 21，`android/gradle.properties` 给 Gradle 配了 `-Xmx8G`。
- `android/app/build.gradle.kts` 的 `buildTypes.release` 目前把 `signingConfig` 指向 `signingConfigs.getByName("debug")`，注释写着待补。`android/.gitignore` 已经忽略 `key.properties`、`**/*.jks`、`**/*.keystore`。
- `android/gradlew`、`gradlew.bat` 与 `gradle-wrapper.jar` **未入库**；`gradle-wrapper.properties` 已入库（Gradle 9.5.0）。Flutter 工具的 `injectGradleWrapperIfNeeded` 会在缺失时从 SDK 缓存补齐，且不覆盖已存在的 properties 文件，因此干净检出可以直接构建。
- `android/local.properties` 未入库，由 Flutter 工具在构建前写入 `flutter.sdk` 与 `sdk.dir`；`android/settings.gradle.kts` 依赖它读取 `flutter.sdk`。
- 测试分布：`test/` 共 70 个文件（45 `data`、11 `domain`、13 `widget`、1 `drift`），`integration_test/` 12 个文件全部需要设备。`flutter test` 不带参数只收集 `test/`，因此集成测试天然不参与。
- 本地实测：`flutter analyze` 无问题（3.7 秒）；`dart format --output=none --set-exit-if-changed lib test tool` 会改动 **129 / 245** 个文件——仓库不是 Dart 3.14 formatter 风格。
- `--split-per-abi` 的版本号规则由 Flutter 的 Gradle 插件实现：`versionCode = ABI 序号 × 1000 + 基础版本号`，其中 armeabi-v7a=1、arm64-v8a=2、x86_64=4；可用 `-P force-version-code-ignoring-abi=true` 关闭该偏移。
- `pubspec.yaml` 的 `version: 1.0.0+1` 目前是本地开发的版本来源，与发布无关。

## Goals / Non-Goals

**Goals:**

- 主干每次合并都有一次可追溯的"静态检查 + 全部无设备测试"结果，失败时不继续后续步骤。
- 推送标签后产出的安装包，能直接覆盖同一应用标识的既有安装，且版本可比较、可复现。
- 本地开发保持零配置：不建 `key.properties` 也能 `flutter build apk`，只是产物不用于分发。
- 发布版本只有一个来源（标签），不依赖手改 `pubspec.yaml`。

**Non-Goals:**

- 不在 CI 中运行任何需要设备或模拟器的测试，也不引入 `flutter drive`。
- 不做 Google Play 上架、iOS/桌面/Web 构建、代码混淆、符号表上传。
- 不加 `dart format` 门禁，也不在全仓重排格式。
- 不做版本号自动递增（不使用提交数、时间戳或 run number 推导版本）。
- 不做发布产物缓存优化到极致；首次构建较慢可接受。

## Decisions

**D1 使用 GitHub Actions 与 GitHub Releases。**
已确认远端为公开仓库 `ISO-N/where_my_money`；提交身份是 GitHub noreply 地址，仓库托管与产物托管放在同一处，更新检查可直接调用免鉴权的 `/releases/latest`。备选是 Gitee Go（国内访问快，但 API、鉴权与 runner 都要另写一套）与自建 Gitea（完全可控，但 runner、存储与静态清单都得自己维护）。代价是 GitHub 在部分网络下访问不稳，这一点记录在风险里。

**D2 拆成 `ci.yml` 与 `release.yml` 两个 workflow。**
两者触发条件不同，权限也不同：发布需要 `contents: write` 才能建 release，而主干验证只需要只读。放进同一个文件时很难只给其中一个 job 最小权限，拆开后权限边界清楚。备选是单文件多 job，被否掉的原因是权限与触发条件都要靠 `if:` 兜，容易写错。

**D3 发布版本由标签覆盖 `pubspec.yaml`，不反向写回仓库。**
`flutter build apk` 的 `--build-name` / `--build-number` 可以覆盖 pubspec 的版本，标签即真相：`v1.2.3` → 版本名 `1.2.3`、版本号 `major*10000+minor*100+patch = 10203`。备选是"先改 pubspec 再打标签"，需要额外一次提交，且改错时 CI 无法自行判断谁对。代价是 `pubspec.yaml` 的版本会长期停在开发者本地使用的值，且本地 `flutter build apk --release` 的版本号与发布包不同；README 会写明这一点。

**D4 保留 ABI 偏移，不启用 `force-version-code-ignoring-abi`。**
同一台设备只会安装同一 ABI 的包，偏移对同一 ABI 是常数，覆盖安装的单调性不受影响；保留默认值可以少一个 Gradle 属性，也少一处与 Flutter 默认行为的分叉。备选是强制忽略 ABI，让三个包共用同一个版本号，只有在需要跨 ABI 比较或上架 Play 时才有价值。

**D5 只产出 `armeabi-v7a` 与 `arm64-v8a`。**
默认的第三个 `x86_64` 包只对模拟器有意义，而 CI 明确不跑设备测试。用 `--target-platform android-arm,android-arm64` 收窄。备选是保留默认三包，代价是每个标签多出一个没人下载的产物。

**D6 签名凭据按"可选文件"读取，但 CI 里缺失即失败。**
`android/app/build.gradle.kts` 在 `android/key.properties` 存在时构造 release `signingConfig`，不存在时保留现有的 debug 签名回退，从而保证仓库克隆后无需配置即可构建。CI 不能依赖这个回退：`release.yml` 在调用构建前显式检查四个 secrets 是否为空，为空直接失败，避免"发出去一个 debug 签名的包"这种静默错误。备选是把签名信息直接写进 Gradle 或环境变量，前者会把口令带进仓库，后者的可读性不如文件。

**D7 发布前的两条守卫用 git 与 GitHub API 实现。**
标签必须在 `master` 历史上：`git merge-base --is-ancestor "$GITHUB_SHA" origin/master`。版本必须递增：读 `/releases/latest` 的 `tag_name` 比较。两条都在构建之前执行，避免白跑一次十几分钟的构建。备选是只靠人工纪律，被否掉。

**D8 用 runner 自带的 `gh` 创建 release，而不是引入第三方 action。**
`ubuntu-latest` 预装 `gh`，`gh release create --generate-notes` 就能按提交历史生成说明，少一个供应链依赖。备选是 `softprops/action-gh-release`，功能更全（如按 glob 上传、覆盖已存在资产），但本项目不需要。

**D9 主干验证用 `subosito/flutter-action` 固定 Flutter 3.50.1，并补装系统 SQLite。**
固定版本避免 runner 上的 stable 升级导致格式或 lint 规则漂移；`test/data` 与 `test/drift` 通过 `package:sqlite3` 加载系统库，Linux 上需要 `libsqlite3-dev`（或至少运行库）。JDK 固定 21 与本地一致（AGP 9.3.1 要求 17 以上）。备选是跟随最新 stable，会引入无人值守的行为变化。

**D10 发布产物统一重命名后再上传。**
`flutter build apk --split-per-abi` 输出 `app-armeabi-v7a-release.apk` / `app-arm64-v8a-release.apk`，不携带版本信息。发布前重命名为 `where-my-money-<版本>-<ABI>.apk` 并生成 `SHA256SUMS.txt`，把"应用如何选到自己的包"变成纯文件名规则，供后续更新能力直接消费。

## Risks / Trade-offs

- **发布签名密钥丢失** → 已安装用户永久无法覆盖升级，且没有任何技术补救。缓解：密钥与口令必须离线备份；README 与 `key.properties.example` 都写明这一点。
- **GitHub 在部分网络不可达** → 主干验证与发布不可用，或后续更新检查超时。缓解：当前只影响发布侧；将来若需要镜像，产物命名与版本规则不变，只换托管地址。
- **`master` 落后 34 个提交** → 首次推送会一次性跑满 70 个测试文件，耗时较长且可能暴露既有问题。缓解：预期第一次运行较慢；若出现既有失败，按失败原因单独修，不在本变更里放宽检查。
- **AGP 9.3.1 / Gradle 9.5.0 在全新 runner 上首次构建** → 需要下载大量依赖，首次可能超过十分钟。缓解：release job 启用 Gradle 缓存；主干验证只跑 Dart 侧，不构建 APK。
- **`pubspec.yaml` 版本与发布版本漂移** → 本地构建显示的版本与线上不一致，可能造成困惑。缓解：README 明确"发布版本只看标签"；若将来需要，可再加一条 pubspec 与标签一致性检查。
- **CI 跑全量 `flutter test` 与 AGENTS 里"禁止无过滤全量测试"的纪律看似冲突** → 纪律约束的是代理在开发机上手工跑命令，防止卡死与噪音；CI 在隔离环境运行并且是发布前置条件，不受该条约束。缓解：在本变更的文档里写明两者边界。
- **`flutter test` 依赖系统 SQLite** → 缺库会表现为大量 `test/data` 失败而不是提示缺依赖。缓解：workflow 里显式安装并在失败日志里保留 apt 步骤输出。

## Migration Plan

1. 维护者在 GitHub 创建公开仓库 `ISO-N/where_my_money`，把本地 `dev` 推上去，再合并到 `master`。
2. 本地生成发布密钥并离线备份，按 `key.properties.example` 配置本地签名，随后把密钥与口令写入仓库 secrets。
3. 首次推送 `master` 观察 CI 结果；确认 70 个无设备测试在 Linux 上全部通过。
4. 打第一个标签（默认 `v1.0.0`），确认 release 资产命名、校验和与签名，并在真机上验证覆盖安装保留账本。
5. 回滚：删除 release 记录并删除标签即可重发；若 workflow 本身有缺陷，用 `git revert` 回退提交，已发布的安装包不受影响（签名凭据不变）。

## Open Questions

- 首个发布标签是否就是 `v1.0.0`：不影响设计与任务拆分，实施到第 4 步时确认即可。
