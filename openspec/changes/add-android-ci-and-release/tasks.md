# Tasks

行为以 `specs/release-pipeline/spec.md` 为准，取舍见 `design.md`。实施期遵守仓库规则：默认不跑测试，需要时只跑受影响的最小范围并加 `timeout`；构建属构建，用 `timeout 600s` 包裹。

## 1. 发布签名

- [ ] 1.1 生成专用发布密钥对并离线备份，把 `.jks` 的 base64、store 口令、key 口令与别名写入仓库 secrets（`KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`）；验证：仓库 Settings → Secrets 显示这四个名字，且备份文件与口令存放在仓库之外的位置。
- [x] 1.2 改 `android/app/build.gradle.kts`：当 `android/key.properties` 存在时用它构造 release `signingConfig`，不存在时保留现有的 debug 签名回退；验证：在无 `key.properties` 的干净克隆上 `timeout 600s flutter build apk --release` 成功，把 `key.properties` 放到位后重新构建，`$ANDROID_HOME/build-tools/*/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk` 的证书主体不再包含 `CN=Android Debug`。
- [x] 1.3 新增 `android/key.properties.example`，字段与 1.2 读取的键一一对应；验证：`git check-ignore -v android/key.properties` 命中忽略规则，而 example 文件能被 `git status` 看到。

## 2. 主干推送的自动验证

- [x] 2.1 新增 `.github/workflows/ci.yml`：`push` 到 `master` 与 `workflow_dispatch` 触发，`concurrency` 取消同分支的在途运行，ubuntu + JDK 21 + Flutter 3.50.1（开缓存）+ `libsqlite3-dev`，依次执行 `flutter pub get`、`flutter analyze`、`flutter test`；验证：`python3 -c "import yaml; list(yaml.safe_load_all(open('.github/workflows/ci.yml')))"` 能解析，且文件里不含 `integration_test`、`flutter drive` 或任何设备参数。
- [ ] 2.2 确认主干验证在 Linux 上真实通过：把 `dev` 合并到 `master` 后观察首次运行；验证：Actions 运行显示 `flutter analyze` 无问题、`flutter test` 全部通过，失败时按具体原因单独修而不是放宽检查。

## 3. 标签触发的发布

- [x] 3.1 新增 `.github/workflows/release.yml` 的触发与两条守卫：只响应 `v*` 标签，校验标签匹配 `^v\d+\.\d+\.\d+$`、提交在 `master` 历史上（`git merge-base --is-ancestor`）、版本高于当前最新 release（读 `/releases/latest`），任一不满足则在构建前失败；验证：`python3 -c "import yaml; list(yaml.safe_load_all(open('.github/workflows/release.yml')))"` 能解析，且四类不合规标签（`v1.2`、`v1.2.3-rc1`、非 master 提交、旧版本）都能被守卫文案覆盖。
- [x] 3.2 补齐发布构建步骤：检查四个 secrets 非空（为空直接失败），写 `android/key.properties`，`flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --build-name <标签版本> --build-number <语义码>`，把产物重命名为 `where-my-money-<版本>-<ABI>.apk`，生成 `SHA256SUMS.txt`，用 `gh release create --generate-notes` 发布并授予 `contents: write`；验证：一次真实标签运行后 `gh release view <tag> --json assets` 显示两个 APK 加校验文件，且 `sha256sum -c SHA256SUMS.txt` 通过。

## 4. 文档

- [x] 4.1 在 `README.md` 增加「构建与发布」：标签格式与生成规则、`key.properties` 本地配置、密钥离线备份的警告、`pubspec.yaml` 版本仅供本地开发、CI 跑 `test/` 全量而 `integration_test/` 不参与；验证：按文中命令能复现一次本地 release 构建，且文中没有与 `.github/workflows/*.yml` 实际步骤矛盾的内容。
- [x] 4.2 更新 `AGENTS.md`：在命令表补 `flutter build apk --release` 与发布说明，并写明"代理禁止在开发机跑无过滤全量测试"的纪律不适用于 CI；验证：文中引用的路径与命令均存在，且未改动与本次无关的条目。

## 5. 端到端验收

- [ ] 5.1 打第一个标签（默认 `v1.0.0`）后，在已安装旧构建的真机上安装该 release 的 arm64 包；验证：`adb install -r <apk>` 成功且不要求卸载，应用账本内容不变，`adb shell dumpsys package top.kariscode.wmm | grep versionName` 与标签一致。
- [ ] 5.2 核对发布资产契约：验证：`gh release view v1.0.0 --json assets` 恰好包含 armeabi-v7a、arm64-v8a 两个 APK 与 `SHA256SUMS.txt`，没有 x86_64，且两个 APK 都由 1.2 配置的发布密钥签名。

## Workflow follow-up

- 评审通过后按 `openspec-archive-change` 归档，并在归档记录中写明首次 CI 运行结果、首个 release 的资产清单与真机覆盖安装结果。
- 若后续需要 `dart format` 门禁，另提变更加「全仓重排格式」提交，不在本次范围内追加。
