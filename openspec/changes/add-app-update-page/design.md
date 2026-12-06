# Design

## Context

动机见 `proposal.md` 的 Why；行为契约见 `specs/app-updates/spec.md` 与 `specs/offline-ledger/spec.md` 新增的「网络访问边界」。与本实现相关的现状：

- 设置页是两张卡片加若干开关的简单列表（`lib/ui/features/settings/views/settings_page.dart`），子页面一律 `Navigator.push(MaterialPageRoute)` 压栈；状态用页面级 `ChangeNotifier` + `ListenableBuilder`，依赖通过构造函数注入，依赖图挂在 `LedgerStore`。
- 应用目前没有任何网络依赖，也没有 HTTP 客户端；发布构建的清单里没有 `INTERNET` 权限。
- 已有一条 Kotlin 方法通道 `where_my_money/platform`（`MainActivity.kt` 与 `lib/data/platform/ledger_platform.dart`），只暴露 `getNoBackupFilesDir` 与 `getSystemTimeZone`；测试侧由 `TempLedgerPlatform`（`test/support/media_fixtures.dart`）实现同一接口。
- 安装包目录受 `FileProvider` 约束：解包本地 `androidx.core:core:1.19.0` 的 `FileProvider.class` 确认，它只解析 `root-path`、`files-path`、`cache-path`、`external-path`、`external-files-path`、`external-cache-path`、`external-media-path`，**没有 `no-backup-files`**。账本用的 `no_backup` 目录无法直接共享给安装器。`allowBackup="false"` 已写入清单，因此 `filesDir` 不会被备份。
- `androidx.core` 随 Flutter 引擎进入 classpath，使用 `FileProvider` 不需要新增 Gradle 依赖。
- `minSdk 24`：`PackageManager.canRequestPackageInstalls()` 需要 API 26，`getPackageInfo` 的分标志变体需要 API 33，Kotlin 侧必须分支。
- 发布契约由 `add-android-ci-and-release` 提供：标签 `vX.Y.Z`，资产名为 `where-my-money-<版本>-<ABI>.apk`，覆盖 `armeabi-v7a` 与 `arm64-v8a`，并附 `SHA256SUMS.txt`。
- 当前 `schemaVersion = 6`；按仓库规则，数据库结构变更需要重新生成快照、写迁移并补相邻版本测试。

## Goals / Non-Goals

**Goals:**

- 用户在一个页面里完成"知道有没有新版 → 下载 → 安装"，且下载结果在进程重启后仍然可用。
- 网络能力只出现在更新页面，账本路径完全不受影响。
- 除 `http` 外不新增任何插件；平台能力沿用现有方法通道。
- 更新逻辑可测试：版本比较是纯函数，下载与安装通过接口注入，组件测试不需要网络和设备。
- 不触碰数据库结构。

**Non-Goals:**

- 不做自动更新、静默安装、增量更新、后台下载或断点续传。
- 不做预发布/内测通道、多镜像源、更新角标、启动时检查。
- 不引入 `package_info_plus`、`device_info_plus`、`path_provider`、`open_filex` 等插件。
- 不改账本存储位置、不加数据库列、不写迁移。
- 不实现 iOS 或桌面。

## Decisions

**D1 最新版本来自 GitHub Releases 的最新正式发布。**
未鉴权请求 `GET https://api.github.com/repos/ISO-N/where_my_money/releases/latest`，该端点本身排除草稿与预发布，正好满足"只比较正式发布"。资产对象给出名称、大小与下载地址，资产名承载 ABI。备选是 CI 额外产出一个 `latest.json` 静态清单（多一次托管，但可加校验和与镜像），以及 Gitee Releases（与已定的 CI 平台不一致）。仓库标识写成 data 层常量并在构造函数可覆盖，测试不触网。

**D2 下载状态完全由磁盘推导，不写数据库。**
安装包保存在 `<filesDir>/updates/wmm-<版本>-<abi>.apk`，文件名本身编码版本与 ABI。页面打开时列出该目录、取与设备 ABI 匹配的文件并解析版本；"已下载且不低于最新"就显示安装。备选是在 `appSettings` 加列，代价是 `schemaVersion` 7、重新生成快照、写迁移与相邻版本测试——为一个可重建的缓存付这个代价不值得。

**D3 安装包目录用 `filesDir`，不用账本的 `no_backup`。**
直接原因是 `FileProvider` 没有 `no-backup-files` 路径标签（已在 Context 中验证）。`allowBackup="false"` 保证 `filesDir` 不会被系统备份，因此隐私上没有额外暴露；账本、媒体与草稿继续留在 `no_backup`。备选是给 `no_backup` 自定义 `ContentProvider`，或把文件先复制到 `cacheDir` 再共享，两者都更复杂。

**D4 用 `ACTION_VIEW` + `FileProvider` 内容 URI 调起系统安装器。**
这是最常见的做法：`Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive").addFlags(FLAG_GRANT_READ_URI_PERMISSION)`。备选是 `PackageInstaller.Session` 流式写入，它能直接用私有文件且能拿到安装结果广播，但需要自己处理会话与 `PendingIntent`，代码量翻倍，而本需求并不需要安装结果回调。

**D5 复用现有方法通道，新增五个方法。**
`getAppFilesDir`（`filesDir` 绝对路径）、`getSupportedAbis`（`Build.SUPPORTED_ABIS`）、`getPackageInfo`（包名、版本名、版本号，API 33 用 `PackageInfoFlags.of(0)`）、`installApk`（返回 `started` / `needsPermission` / `failed:<原因>`），另加 `openInstallPermissionSettings`（`ACTION_MANAGE_UNKNOWN_APP_SOURCES` + 包名 URI）。`installApk` 内部先用 `canRequestPackageInstalls()`（API 26+）判断授权，避免 Dart 侧再发一次往返。所有新增方法在非 Android 环境返回 `MissingPluginException` 时由 Dart 侧降级为"当前环境不支持更新"，与现有 `MethodChannelLedgerPlatform` 的处理方式一致。

**D6 只加 `http` 一个依赖，用流式响应写盘。**
查询用 `client.get` 加 15 秒超时；下载用 `client.send(Request)` 拿 `StreamedResponse`，按块写入 `.part` 文件并回报进度（总长取自 `Content-Length`，缺失时回退到发布资产的 `size`）。完成后比对字节数与资产大小，再 `rename` 成正式文件名。测试用 `package:http/testing.dart` 的 `MockClient`，不引入额外测试依赖。备选是 `dio`（自带进度回调），但为一个下载引入整套客户端不划算。

**D7 版本比较只看版本名，不看版本号。**
`--split-per-abi` 会给版本号加上 ABI 偏移（arm32 +1000、arm64 +2000），跨 ABI 与跨发布比较时会把语义弄乱；版本名来自标签，是唯一干净的比较依据。`AppVersion` 负责解析 `v` 前缀与 `X.Y.Z`，实现纯比较，越界与非法输入返回"不视为更新"而不是抛异常。

**D8 只在进入页面时检查一次，另给手动重查。**
这与已确认的决定一致：不启动检查、不轮询、不加角标。每次进入页面发一次请求，未鉴权限流（每小时 60 次）对单用户足够；失败后不自动重试，避免在限流情况下越试越糟。

**D9 离开页面即取消下载，不提供后台续传。**
下载的 `StreamSubscription` 与文件句柄由 ViewModel 持有，`dispose` 时取消并删除 `.part` 文件。状态机只在页面存活期间推进；"下载完成后退出"是持久状态（文件在磁盘上），"下载中退出"则回到可重新下载的初始状态。备选是后台 isolate 下载或 WorkManager，都被非目标排除。

**D10 页面状态机是单一枚举，UI 只读它。**
`检查中 / 已是最新 / 有更新 / 下载中(进度) / 已下载 / 安装中 / 失败(可重试, 原因)`。每次状态变化都整体重算并 `notifyListeners`，避免"进度条与按钮同时可见"这类自相矛盾的界面。

**D11 旧安装包的清理时机。**
成功保存新版本文件之后再删除旧文件；进入页面发现"已是最新"时也清理残留安装包。安装本身是否成功无法可靠观测（安装器离开应用后进程可能被替换），因此安装动作后不删除文件，下次进入页面按当前版本重新判定。

**D12 ABI 只认设备首选架构。**
`Build.SUPPORTED_ABIS[0]` 是系统实际使用的 ABI，映射到资产后缀；找不到对应资产时按规格说明"本机架构没有可用安装包"。备选是遍历全部 ABI 依次尝试，会让 64 位设备误装 32 位包。

**D13 测试分三层，都不触网也不碰真机。**
`test/domain` 验证版本解析与比较（含 `v` 前缀、前导零、非法输入）；`test/data` 用 `MockClient` 与 `TempLedgerPlatform` 提供的临时目录验证下载、进度回调、字节数不符时删除、旧版本清理与重启后的状态推导；`test/widget` 用注入的假更新仓库验证四种主要界面状态与按钮 Key，包含"预置一个已下载文件 → 页面直接显示安装"。这些测试都不需要设备，因此主干 CI 会真实执行它们。

## Risks / Trade-offs

- **GitHub 在部分网络不可达** → 更新页只能提示失败，功能降级但账本不受影响。缓解：错误文案区分"无网络"与"服务不可用"；将来若换托管，只有仓库常量与资产命名需要跟着变。
- **未鉴权 API 每小时 60 次/IP** → 共享出口网络下可能提前撞限流。缓解：只在进页面时查一次、失败不自动重试；403 单独提示"稍后再试"。
- **签名不一致导致安装被拒** → 依赖 `add-android-ci-and-release` 的发布密钥稳定；用户若先装了本机 debug 签名的 release 包，会看到系统拒绝。缓解：页面把系统拒绝原因原样翻译，并保留安装包；文档写明"发布包只认发布密钥"。
- **调试构建点安装会装出第二个应用** → 应用标识带 `.debug` 后缀，属于预期。缓解：调试/性能构建在页面上直接说明这一点。
- **个别厂商拦截私有目录安装包** → 表现为安装器打不开或立即失败。缓解：保留已下载文件并提示可在文件管理器中手动安装；不为此引入额外的分享流程。
- **只校验大小，没有哈希** → 下载完整性只能发现截断，发现不了内容被替换。缓解：GitHub 返回资产摘要时一并校验；否则依赖 HTTPS 与发布侧 `SHA256SUMS.txt`，并在设计里明确这是已知取舍而不是疏漏。
- **安装包占空间** → 单个 APK 约二三十 MB，且只保留一个版本。缓解：与最新版本不符的旧文件在成功下载后清理。
- **新增 `INTERNET` 与 `REQUEST_INSTALL_PACKAGES`** → 与现有"发布构建不联网"的文档承诺冲突。缓解：同步改写 README、AGENTS 与规格，把承诺改成"账本数据不联网、网络仅用于更新"。

## Migration Plan

1. 能力随新版本发布上线；旧版本用户第一次需要通过发布页手动安装带更新功能的版本，此后的升级可以走应用内流程。
2. 没有数据迁移：不新增表、不新增列、不提高 `schemaVersion`；已下载的安装包只存在于 `filesDir/updates/`。
3. 回滚方式：移除入口即回到原状态，账本与媒体不受影响；残留的安装包可在"已是最新"状态下清理，也可以随卸载一并消失。

## Open Questions

- 首个正式发布之后是否需要把 `x86_64` 纳入发布产物以便在模拟器里验收更新页：不影响规格（没有匹配资产时已有明确的降级行为），可在发布验收后再决定。
