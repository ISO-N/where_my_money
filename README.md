# where_my_money

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## CI 与 APK 发布

GitHub Actions 工作流位于 [`.github/workflows/ci.yml`](.github/workflows/ci.yml)，
使用 Flutter 3.50.4；APK 构建使用 Temurin Java 21。

- 推送到 `master` 时，按 `pubspec.lock` 安装依赖，并运行 `test/` 下的全部单元测试和组件测试。
- 推送任意 tag 时，重新测试 tag 指向的提交；仅当该提交属于 `master` 历史且测试通过时，
  才运行 `flutter build apk --release --split-per-abi`。tag 可以随提交一起推送，也可以在之后补推。
- 构建产物会作为附件上传至对应 tag 的 GitHub Release，并自动生成发布说明。
  重跑工作流时会更新已有 Release 的同名 APK 附件。

发布前，先将版本号和构建号更新到 `pubspec.yaml`，并将需要发布的提交合入 `master`。
然后在本地为该提交创建并推送 tag，例如：

```sh
git switch master
git pull --ff-only origin master
git tag -a v1.0.0 -m "Release v1.0.0"
git push origin v1.0.0
```

Release 附件包括：

- `app-armeabi-v7a-release.apk`
- `app-arm64-v8a-release.apk`
- `app-x86_64-release.apk`

发布使用工作流内置的 `GITHUB_TOKEN`，仅发布任务申请 `contents: write` 权限，
无需额外配置个人访问令牌。`integration_test/` 中需要设备的集成测试不在此流程内。
APK 使用独立的 release 签名。首次发布前，请按
[Android release 签名配置](docs/android-release-signing.md)
生成并备份密钥，并配置工作流所需的四个 GitHub Actions Secrets。
本地构建可复制 `android/key.properties.example` 为 `android/key.properties` 后填写配置；
release 构建缺少签名配置时会明确失败。
