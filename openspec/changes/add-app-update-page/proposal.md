# Proposal

## Why

应用装到手机上之后没有任何升级通道：用户想知道有没有新版本、想升级，只能自己找到发布页、确认架构、下载 APK 再手动安装。另一个变更会把"按 ABI 分割、签名稳定的发布物"做出来，但应用这一侧既不检查新版本，也不会把安装包交给系统安装器——缺了这一环，发布物仍然只能靠人肉分发。本变更补上应用内的这一端。

## What Changes

- 设置页新增「版本与更新」入口，入口副标题显示当前版本；进入后是一个独立页面。
- 页面打开时自动检查一次最新正式发布（拉取失败可重试，也可手动重查），展示当前版本、最新版本、发布时间与发布说明；已是最新时明确说明。
- 有新版本且本机没有同版本安装包时提供下载按钮：按设备首选 ABI 选择对应资产，显示下载进度，可取消；完成后校验字节数，并以版本与 ABI 命名落盘。
- 下载完成后显示安装按钮，通过系统安装器完成安装；未获得「安装未知应用」授权时引导用户去授权，安装被拒绝时说明原因。
- 下载结果跨进程保留：退出应用或重启进程后再次进入页面，若该安装包仍对应最新正式发布，直接显示安装按钮；只有本机安装包版本低于最新发布时才需要重新下载。
- 应用首次获得网络访问能力，但网络只用于获取发布信息与下载资产，账本、设置、草稿与媒体不参与任何上传；同步改写 `offline-ledger` 的隐私边界与仓库文档里"发布构建未申请网络权限"的表述。
- 复用现有的 Kotlin 方法通道扩展目录、ABI、版本与安装能力；除 `http` 外不新增插件。
- **明确不做**：自动/静默安装、增量更新、应用内跳转发布页或浏览器、预发布与内测通道、多镜像源、后台下载与断点续传、iOS 与桌面实现、更新提示角标或启动时检查。

## Capabilities

### New Capabilities

- `app-updates`: 从设置页进入的更新页面，覆盖检查最新正式发布、按 ABI 下载安装包、跨进程保留下载结果、调用系统安装器，以及失败反馈。

### Modified Capabilities

- `offline-ledger`: 新增网络访问边界——账本相关的读写与既有离线能力不变，网络仅用于更新检查与下载，且账本数据不外传。

## Impact

- **代码**：`pubspec.yaml` 增加 `http`；`AndroidManifest.xml` 增加 `INTERNET`、`REQUEST_INSTALL_PACKAGES`、`FileProvider` 与 APK 的 `<queries>`；新增 `res/xml/file_paths.xml`；`MainActivity.kt` 增加目录、ABI、版本信息与安装方法；`lib/data/platform/ledger_platform.dart` 同步扩展；新增 `domain/services/app_version.dart`、`domain/models/app_update.dart`、`domain/repositories/app_update_repository.dart` 与 `data/updates/github_app_update_repository.dart`；`lib/app/ledger_store.dart` 注入更新仓库；设置页加入口，新增更新页与状态机；测试补 `test/domain`、`test/data`、`test/widget` 各一个文件。
- **权限与隐私**：发布构建首次申请 `INTERNET` 与 `REQUEST_INSTALL_PACKAGES`。README 的「离线与隐私」段与 AGENTS 的概览必须改写为"账本数据不联网，网络仅用于更新"。
- **存储**：安装包落在应用私有 `filesDir/updates/`，不放 `no_backup`（`FileProvider` 没有对应路径标签），不写数据库，因此不触发 schema 升级与迁移。
- **外部依赖**：公开仓库 `ISO-N/where_my_money` 的 GitHub Releases；未鉴权的发布查询有时间限流。
- **风险**：GitHub 在部分网络下不可达或不稳定；调试构建与发布构建是不同应用标识，在调试包里点安装会装出第二个应用；个别厂商会拦截私有目录的安装包。
