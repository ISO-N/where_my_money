# 软件更新

首页右上角的「设置 → 软件更新」提供 Android 正式版更新。设置页同时显示当前版本，并提供 GitHub 项目入口。

## 使用行为

- 启动、进入设置和进入更新页均不检查远端版本。只有点击「检查更新」才请求公开仓库 ISO-N/where_my_money 的 GitHub 最新正式 Release；草稿和预发布版本不可用。
- 页面保留最近成功检查时间和 Release 信息。离线、超时或 GitHub 限流时保留缓存并显示错误；缓存不能代表刚刚检查成功。
- 点击下载前显示安装包大小。下载允许 Wi-Fi 和移动网络，不允许漫游；任务由 Android DownloadManager 管理，下载通知仅在任务进行时显示。切换页面或应用不取消任务，重新进入页面会恢复系统中的真实状态。系统不能继续的任务可取消后重新下载。
- 同一时间保留一个下载任务。可以取消下载或删除安装包；安装、校验与创建任务均防止重复提交。
- 下载后校验大小、GitHub 提供的 SHA-256 摘要（存在时）、包名、版本、同一签名和设备架构。校验失败不可安装。安装前再次校验文件。
- 「立即安装」需要系统的安装来源授权。授权后返回本页再次点击安装；系统安装器负责最终确认。取消安装会保留已下载文件，打开安装器不代表升级成功。
- 更新元数据保存在独立的 Android SharedPreferences，APK 位于应用专属 Download/updates 目录。FileProvider 只开放此更新目录，数据库和小票附件不在分享范围内。
- 调试版及集成测试版提供版本查看和 Release 入口，不创建正式版下载或安装任务。其他平台提供版本信息和 Release 入口。

## 版本与发布约定

发布兼容性的唯一来源是 `tool/update_contract.json`，记录正式包名、版本构建号范围、ABI 偏移和资源命名。运行 `dart run tool/generate_update_contract.dart` 同时生成 Dart 与 Kotlin 规则；CI 用 `--check` 拒绝过期的生成文件。客户端与发布工具共同使用这些规则，变更时需同时检查版本、设备选择及安装包验证的回归测试。

pubspec.yaml 使用「主版本.次版本.修订号+构建号」，标签必须完整对应，例如 1.0.1+2 对应 v1.0.1+2。显示版本按三个整数比较；同一显示版本下比较数字构建号。每次发布的构建号必须高于此前全部正式版，即使显示版本已增加也不能重置构建号。

Flutter 3.50.4 split APK 实际 versionCode 为逻辑构建号加 ABI 偏移：armeabi-v7a 加 1000，arm64-v8a 加 2000，x86_64 加 4000。客户端通过构建时注入的元数据读取原始版本和逻辑构建号，安装前验证 APK 的实际 versionCode。不要使用忽略 ABI 偏移的构建参数发布应用内更新包。

资源名固定为 app-armeabi-v7a-release.apk、app-arm64-v8a-release.apk 和 app-x86_64-release.apk。客户端只选择设备首选 ABI 对应的资源，缺少资源时引导查看 Release。

CI 发布前检查标签、版本及递增构建号；构建后通过 Android aapt 检查三个包的包名、versionName、实际 versionCode 和 ABI，并用 apksigner 验证签名及固定证书指纹。预期指纹来自独立仓库变量 `ANDROID_RELEASE_CERT_SHA256`，缺失或不匹配时阻止发布。新 Release 先作为草稿上传所有安装包，再公开并设置为最新正式版。重跑同一标签可更新附件，但已有缓存可能需要重新检查版本后重新下载。

本地可运行：

~~~sh
dart run tool/verify_release.dart v1.0.0+1
flutter test --no-pub test/app_update_test.dart test/app_update_ui_test.dart
./android/gradlew -p android :app:testDebugUnitTest
~~~

最后一条命令需要本机 Android SDK，运行更新桥的 Kotlin 回归，包括任务身份、状态转换、取消和失效回调。

verify_release.dart 还接受 --previous-file（GitHub Release 数组或分页数组）。检查实际安装包时，同时提供 --apk-dir、--aapt、--apksigner 和 --expected-cert-sha256；预期指纹应来自已确认的正式证书。发布步骤继续使用独立 release 签名，详见 [Android 发布签名](android-release-signing.md)。

## 实现与验收

版本规则及不可变 Release/下载模型位于 domain 层；GitHubReleaseService 负责公开 HTTP 请求；AppUpdateRepository 负责缓存、下载任务与状态；设置与更新页面通过 ChangeNotifier 观察状态。Android MethodChannel 桥串行处理下载和包验证，散列计算在后台线程执行。

Android 28 及以上读取 APK 签名时同时请求 GET_SIGNING_CERTIFICATES 和 GET_SIGNATURES，再比较当前签名集合；部分 Android 10 系统只请求前者会返回空的 APK signingInfo，导致同签名更新被误拒绝。

本地回归覆盖版本与构建号、ABI 选择、缓存回显、失败重试、限流、任务恢复、取消、安装授权、调试渠道和页面适配。真机验收使用独立测试包，避免覆盖个人正式账本。系统安装验收应使用相同测试签名的旧包与新包，检查账户、交易及附件在覆盖升级后保留。

更新页真机用例使用独立的 integration 包，默认使用离线夹具；构建时加 `--dart-define=WMM_LIVE_UPDATES=true` 才额外请求公开 GitHub 正式版：

~~~sh
flutter build apk --debug --target-platform android-arm64 --target=integration_test/update_test.dart
flutter drive -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/update_test.dart --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
~~~

驱动会把页面截图保存到 build/integration_screenshots。系统安装与覆盖升级仍需使用相同签名的两个 release 测试包验收；integration 包会主动拒绝创建正式下载和安装任务。
