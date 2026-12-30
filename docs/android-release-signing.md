# Android release 签名配置

项目的 release APK 使用专用签名密钥，debug 构建继续使用 Android 的 debug 密钥。
release 构建会检查四个签名参数及密钥文件，配置缺失时终止。

## 1. 生成并备份密钥

以下命令适用于 Linux、macOS 和 WSL。需要先安装 JDK，确认终端可以运行 `keytool`。
在自己的开发机上执行一次：

```sh
mkdir -p "$HOME/.keystores"
chmod 700 "$HOME/.keystores"
keytool -genkeypair -v \
  -keystore "$HOME/.keystores/where-my-money-release.jks" \
  -storetype JKS \
  -alias release \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000
chmod 600 "$HOME/.keystores/where-my-money-release.jks"
```

命令会交互式询问密钥库密码、证书身份信息和 `release` 私钥密码。
密码不要写在命令行中；使用强密码，并将两份密码保存在密码管理器中。
若在询问私钥密码时直接回车，私钥密码与密钥库密码相同。
证书身份信息不需要与 GitHub 账号一致。

这里的 `.jks` 是包含私钥的密钥库，`release` 是其中的私钥别名。
本项目通过 GitHub Release 直接分发 APK，因此这份密钥就是应用的签名密钥。
请加密备份密钥库和密码，后续版本持续使用同一份密钥，不要每次发版重新生成。

## 2. 配置本地 release 构建

在项目根目录执行：

```sh
cp android/key.properties.example android/key.properties
chmod 600 android/key.properties
```

编辑 `android/key.properties`，将示例值替换为自己的实际配置：

```properties
storeFile=/home/YOUR_USER/.keystores/where-my-money-release.jks
storePassword=你的密钥库密码
keyAlias=release
keyPassword=你的私钥密码
```

`storeFile` 建议填写绝对路径；`~` 和 `$HOME` 不会在此文件中展开。
也可以使用相对于 `android/` 的路径。Windows 路径请使用正斜杠，
例如 `C:/Users/YOUR_USER/.keystores/where-my-money-release.jks`。
密码中的反斜杠等字符需要按 Java Properties 规则转义；可使用环境变量保留原始值。
`android/key.properties`、Android 目录内的 `.jks` 和 `.keystore` 已被 Git 忽略。
示例文件可以提交，实际密钥和包含密码的配置文件不要提交。

然后执行：

```sh
flutter build apk --release --split-per-abi
```

也支持下列环境变量，非空环境变量的优先级高于 `key.properties`：

| `key.properties` 属性 | 环境变量 |
| --- | --- |
| `storeFile` | `ANDROID_KEYSTORE_PATH` |
| `storePassword` | `ANDROID_KEYSTORE_PASSWORD` |
| `keyAlias` | `ANDROID_KEY_ALIAS` |
| `keyPassword` | `ANDROID_KEY_PASSWORD` |

## 3. 配置 GitHub Actions Secrets

在 GitHub 仓库中打开 `Settings → Secrets and variables → Actions`，
选择 `New repository secret`，创建以下四个仓库级 Secret：

| 名称 | 内容 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 整个 `.jks` 文件的 Base64 编码 |
| `ANDROID_KEYSTORE_PASSWORD` | 生成密钥库时设置的密码 |
| `ANDROID_KEY_ALIAS` | `release`，或生成时使用的其他别名 |
| `ANDROID_KEY_PASSWORD` | 对应私钥的密码；生成时若直接回车，则与密钥库密码相同 |

同时在同页的 **Variables** 中配置仓库变量 `ANDROID_RELEASE_CERT_SHA256`，填写已经确认的正式发布证书 SHA-256 指纹。首次发布时先核对计划长期使用的正式证书；后续发布保持该值稳定，独立于四个签名 Secret。CI 会通过 `apksigner verify --verbose --print-certs` 校验每个 split APK，并与该指纹比对；变量缺失、签名无效、多签名者或证书不一致都会阻止发布。指纹可按下文命令从可信正式 APK 或密钥库的公开证书读取。

推荐使用 GitHub CLI 直接上传 Base64，不在终端打印密钥内容。
先完成 `gh auth login`，把 `OWNER/REPO` 替换为自己的仓库，再执行：

```sh
base64 < "$HOME/.keystores/where-my-money-release.jks" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 --repo OWNER/REPO
gh secret set ANDROID_KEYSTORE_PASSWORD --repo OWNER/REPO
gh secret set ANDROID_KEY_ALIAS --repo OWNER/REPO
gh secret set ANDROID_KEY_PASSWORD --repo OWNER/REPO
```

后三条命令会交互式询问 Secret 的值；别名填写 `release`。
Base64 只是编码，仍应作为私密信息保存。
只在 GitHub 网页配置时，可以将 Base64 输出到仓库外、权限为 `600` 的临时文件，
复制到 Secret 后删除临时文件。

CI 会在测试通过后，验证上述 Secret、将密钥还原至 runner 临时目录，
通过环境变量向 Gradle 传递密码和别名，构建 APK，校验包信息与固定证书后发布 Release。
任务结束时，无论成功与否，都会执行临时密钥清理步骤。
推送 `master` 运行的单元测试和组件测试不需要签名 Secret。

## 4. 检查签名并发布

可用 Android SDK Build Tools 中的 `apksigner` 检查 APK 的证书：

```sh
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

若命令未加入 `PATH`，请使用 SDK 中 `build-tools/<已安装版本>/apksigner` 的完整路径。
另用以下命令查看密钥库证书的 SHA-256 指纹，并与 APK 输出的 SHA-256 指纹比对
（忽略大小写及冒号分隔差异）：

```sh
keytool -list -v -keystore "$HOME/.keystores/where-my-money-release.jks" -alias release
```

指纹一致后，将版本号和构建号更新到 `pubspec.yaml`，将改动合入并推送 `master`。
在需要发布的 `master` 提交上创建并推送 tag，例如：

```sh
git tag -a v1.0.0+1 -m "Release v1.0.0+1"
git push origin v1.0.0+1
```

如果设备上已安装同包名、由 debug 密钥签名的旧 release APK，换签名后不能直接覆盖安装。
请先备份记账数据，再处理旧安装；卸载应用通常会删除本地数据。
项目正常 debug 包使用 `.debug` 包名后缀，可与 release 包共存。

参考：Flutter Android 发布文档、Android 应用签名文档，以及 GitHub Actions Secrets 文档。
