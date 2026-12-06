# Tasks

行为以 `specs/app-updates/spec.md` 与 `specs/offline-ledger/spec.md` 的「网络访问边界」为准，取舍与代码形态见 `design.md`。实施期遵守仓库规则：默认不跑测试；需要时只跑受影响的单个文件并加 `timeout`；构建用 `timeout 600s` 包裹。

## 1. 依赖、清单与平台通道

- [x] 1.1 在 `pubspec.yaml` 增加 `http`；在 `android/app/src/main/AndroidManifest.xml` 增加 `INTERNET` 与 `REQUEST_INSTALL_PACKAGES`、`FileProvider`（authority `${applicationId}.updates`，引用 `@xml/file_paths`）以及 `application/vnd.android.package-archive` 的 `<queries>`；新增 `android/app/src/main/res/xml/file_paths.xml`，只用 `files-path` 指向 `updates/`；验证：`timeout 600s flutter build apk --debug` 成功，`$ANDROID_HOME/build-tools/*/aapt dump permissions build/app/outputs/flutter-apk/app-debug.apk` 同时列出两个权限，且 `file_paths.xml` 中不出现 `no-backup-files`。
- [x] 1.2 在 `MainActivity.kt` 增加 `getAppFilesDir`、`getSupportedAbis`、`getPackageInfo`（API 33 用 `PackageInfoFlags.of(0)` 分支）、`installApk`（先判 `canRequestPackageInstalls()`，返回 `started` / `needsPermission` / `failed:<原因>`，用 `FileProvider.getUriForFile` 构造 `ACTION_VIEW` 意图）、`openInstallPermissionSettings`；验证：`timeout 30s flutter analyze` 无问题，`timeout 600s flutter build apk --debug` 成功，Kotlin 侧对 API 26 与 API 33 的分支都有显式版本判断。
- [x] 1.3 在 `lib/data/platform/ledger_platform.dart` 为 `LedgerPlatform` 增加上述方法对应的 Dart 签名，在 `test/support/media_fixtures.dart` 的 `TempLedgerPlatform` 补齐实现；验证：`timeout 30s flutter analyze` 无问题，`timeout 30s flutter test test/data/media_file_store_test.dart` 通过。（实现落在同一文件的 `AppUpdatePlatform` 接口上，`MethodChannelLedgerPlatform` 同时实现 `LedgerPlatform` 与 `AppUpdatePlatform`：账本平台接缝不掺入更新通道，`integration_test/` 里 10 个 `LedgerPlatform` 假实现无需跟着改。）

## 2. 版本比较与更新仓库

- [x] 2.1 新增 `lib/domain/services/app_version.dart`（解析 `v` 前缀与 `X.Y.Z`、实现纯比较、非法输入不视为更新）与 `test/domain/app_version_test.dart`；验证：`timeout 30s flutter test test/domain/app_version_test.dart` 通过，用例覆盖前缀、前导零、长度不同与非法字符串。
- [x] 2.2 新增 `lib/domain/models/app_update.dart`（发布信息：版本、发布时间、说明、各 ABI 的名称/大小/下载地址）与 `lib/domain/repositories/app_update_repository.dart`（检查、已下载状态、下载并回报进度、安装）；验证：`timeout 30s flutter analyze` 无问题，接口不暴露 HTTP 或文件系统类型。
- [x] 2.3 新增 `lib/data/updates/github_app_update_repository.dart`：未鉴权请求 `releases/latest`（带 `User-Agent` 与 `Accept` 头、15 秒超时）、按设备首选 ABI 选资产、流式下载到 `<filesDir>/updates/*.part` 并回报进度、比对字节数后 `rename` 为 `wmm-<版本>-<abi>.apk`、列出已下载版本、清理旧文件、调用平台通道安装；新增 `test/data/app_update_repository_test.dart`，用 `MockClient` 与 `TempLedgerPlatform` 的临时目录覆盖正常下载、进度回调、字节数不符时删除、旧版本清理、重启后状态推导与 403 分类；验证：`timeout 30s flutter test test/data/app_update_repository_test.dart` 通过。
- [x] 2.4 在 `lib/app/ledger_store.dart` 注入更新仓库，在 `test/support/test_ledger.dart` 提供默认的假实现以便组件测试替换；验证：`timeout 30s flutter analyze` 无问题，且 `timeout 30s flutter test test/widget/app_flow_test.dart` 仍通过（该用例会构建 `LedgerStore` 并进入设置分区）。

## 3. 页面与状态机

- [x] 3.1 在设置页新增「版本与更新」入口（稳定 Key `settingsAppUpdate`，副标题显示当前版本），新增 `lib/ui/features/settings/views/app_update_page.dart` 与 `view_models/app_update_view_model.dart`：进入页面检查一次、手动重查、展示当前/最新版本与发布说明、下载进度、取消、安装与未知来源授权引导、调试构建说明；验证：`timeout 30s flutter analyze` 无问题，页面所有写操作在检查中与下载中均按状态禁用。
- [x] 3.2 新增 `test/widget/app_update_page_test.dart`：用注入的假更新仓库覆盖"有更新可下载""下载中显示进度""已是最新""失败可重试"与"预置已下载文件时直接显示安装"五种界面，按钮用稳定 Key 定位；验证：`timeout 30s flutter test test/widget/app_update_page_test.dart` 通过。

## 4. 文档与承诺

- [x] 4.1 改写 `README.md` 的「离线与隐私」与功能概览、以及 `AGENTS.md` 的项目概览：把"发布构建未申请网络权限"改为"账本数据不联网，网络仅用于检查与下载更新"；验证：`grep -rn "未申请网络权限" README.md AGENTS.md` 无结果，新表述与 `specs/offline-ledger/spec.md` 一致。
- [x] 4.2 在 `docs/frontend-spec.md` 增加更新页的页面条目（路由、区域优先级、交互与边界），在 `docs/where-my-money-interaction-design.md` 补检查/下载/安装的失败反馈；验证：文中页面路径与 Key 和 3.1 的实现一致，且不描述已排除的自动更新或后台下载。

## 5. 真机验收

- [ ] 5.1 在真机安装释放前一个版本，进入更新页检查到新版本、下载、点安装并完成覆盖安装；验证：`adb shell dumpsys package top.kariscode.wmm | grep versionName` 显示新版本，账本内容不变。
- [ ] 5.2 下载完成后强杀进程再打开应用回到更新页；验证：页面直接显示安装按钮，不重新下载，`adb shell run-as top.kariscode.wmm ls files/updates` 中安装包仍在。
- [ ] 5.3 在撤销「安装未知应用」授权后点击安装；验证：页面提示需要授权并能跳到系统授权页，返回后再次点击可正常发起安装；系统拒绝安装时页面显示原因并保留安装包。

## Workflow follow-up

- 评审通过后按 `openspec-archive-change` 归档，并在归档记录中写明真机验收结果与最终保留的网络访问边界。
- 若后续要加自动更新或静默安装，另提变更；本次不扩展。
