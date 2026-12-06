# Design

## Context

动机见 `proposal.md` 的 Why，行为预期见 `specs/offline-ledger/spec.md` 新增的「构建变体的账本隔离」。实现相关的现状与约束：

- 账本路径完全由应用标识推导：`LedgerDatabaseOpener.open()` → `LedgerPlatform.privateRootPath()` → Kotlin `getNoBackupFilesDir()`，最终为 `/data/data/<applicationId>/no_backup/ledger.sqlite`；媒体副本、自定义图标与草稿在同一私有根下。Dart 侧没有任何硬编码路径，因此隔离只需改应用标识。
- 当前 `android/app/build.gradle.kts` 的 `namespace` 与 `defaultConfig.applicationId` 都是 `com.example.where_my_money`；`MainActivity.kt` 位于 `android/app/src/main/kotlin/com/example/where_my_money/`，方法通道名为 `where_my_money/platform`。
- 构建工具链：Flutter 3.50.1、AGP 9.3.1、Kotlin 2.4.20、Gradle 配置为 Kotlin DSL；未使用任何 flavor。`release` 目前用 debug keystore 签名。
- Flutter 的 Gradle 插件在它的 `apply()` 里自己创建构建类型：`buildTypes.create("profile") { initWith(debug); matchingFallbacks = [debug, release] }`，发生在构建脚本 body 执行之前。
- `flutter run` / `flutter install` 不从 `build.gradle` 读取包名，而是用 aapt 解析已构建 APK 的清单（`AndroidApk.fromApk`，源码注释写明「The gradle build script might alter the application Id, so we need to look at what was actually built」），所以带后缀的包名会被正确安装与启动。
- 两个真机验收脚本把包名写死为 `PKG="com.example.where_my_money"`，并通过 `run-as` 读取应用私有目录、`pm clear`、`pidof`、`monkey -p` 操作应用；它们面向的是调试构建。

## Goals / Non-Goals

**Goals:**

- 生产安装的身份固定为 `top.kariscode.wmm`，调试与性能构建的身份与之不同，三个构建类型的数据互不牵连。
- 让隔离只依赖构建配置，不引入运行时分支、不改账本路径逻辑、不改数据库版本。
- 保持 `flutter run`、`flutter test integration_test`、现有验收脚本的操作方式不变（不加 flavor 参数）。
- 调试包在桌面可见处就能与生产包区分。

**Non-Goals:**

- 不引入 flavor，不新增第四种构建类型，不改 `flutter run --release` 的语义。
- 不迁移旧标识 `com.example.where_my_money` 下的数据，不写导出/导入能力。
- 不改 Dart 包名 `where_my_money`、不改方法通道名、不改桌面回退路径 `$HOME/.where_my_money`。
- 不统一 iOS、macOS、Linux、Windows 的应用标识。

## Decisions

### 只改应用标识，不改账本文件名或路径逻辑

`applicationId` 是 `getNoBackupFilesDir()` 的上层目录名，改它就让账本、媒体与草稿整体落到新目录，无需任何运行时判断。

备选方案是按构建模式改数据库文件名（如 `ledger.debug.sqlite`）。不采用：同一应用里的媒体目录、草稿与账本共享私有根，文件名区分会让「测试数据」和「生产数据」继续挤在同一沙盒，调试构建仍可能覆盖生产媒体文件；而且两个包无法并排安装，调试构建会直接替换生产安装。

### 用构建类型后缀而不是 flavor

```
buildType   applicationId                    私有数据目录
debug       top.kariscode.wmm.debug          /data/data/top.kariscode.wmm.debug/no_backup/
profile     top.kariscode.wmm.debug          同上（共用测试账本）
release     top.kariscode.wmm                /data/data/top.kariscode.wmm/no_backup/
```

`flutter run` 默认走 debug、`flutter build apk --release` 默认走 release，后缀随构建类型自动生效，命令与 IDE 配置都不用改。

备选方案是 `dev` / `prod` 两个 flavor：确实更接近「环境」语义，但本应用没有后端与配置差异，引入 flavor 后 `flutter run`、`flutter test integration_test`、`flutter drive` 与两个验收脚本都要追加 `--flavor`，且 `flutter run` 不带 flavor 会直接失败。症状与收益不成比例，不采用。

### profile 复用 debug 标识

Flutter 的 profile 构建用于在真机上量性能，同样属于测试行为，绝不能落到生产账本，否则「跑一次 profile」就等于对生产库做一次写入与迁移。让它与 debug 共用测试账本能直接在已有测试数据上量，也少一个安装包。

备选方案是给 profile 单独的 `.profile` 标识：隔离更彻底，但设备上会出现第三个图标，而 debug 与 profile 来自同一份源码、schema 完全一致，没有真实的隔离需求，不采用。

### 显式配置 `profile`，并依赖插件创建顺序

Flutter 插件在 `apply()` 阶段 `create("profile")` 并在那一刻 `initWith(debug)`。`initWith` 是即时复制，之后给 debug 设后缀不会传染 profile，所以必须显式再写一次。由于插件先于脚本 body 执行，`getByName("profile")` 是安全的；用 `create("profile")` 反而会因重名失败。

```kotlin
android {
    namespace = "top.kariscode.wmm"

    defaultConfig {
        applicationId = "top.kariscode.wmm"
        manifestPlaceholders["appName"] = "Where My Money"
    }

    buildTypes {
        // profile 由 Flutter Gradle 插件在 apply() 阶段创建，这里只取用。
        getByName("debug") {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appName"] = "WMM Debug"
        }
        getByName("profile") {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["appName"] = "WMM Debug"
        }
        getByName("release") { /* 保持现状：debug keystore 签名 */ }
    }
}
```

`versionCode` 不随后缀变化，两个包各自独立计版本，不需要额外处理。

### `namespace` 与 `applicationId` 保持一致

`namespace` 决定 R 类与源码包名，`applicationId` 决定安装身份，二者可以不同，但让它们相等能避免「一个项目两套 com 名字」。因此把 `MainActivity.kt` 迁到 `android/app/src/main/kotlin/top/kariscode/wmm/MainActivity.kt` 并改 `package` 行；清单里的 `android:name=".MainActivity"` 仍按 `namespace` 解析，不需要改。

### 用占位符切换启动器标签

清单的 `android:label` 改为 `${appName}`，`defaultConfig` 给生产文案，debug 与 profile 覆盖为调试文案。AGP 合并 manifest 占位符的优先级是 buildType 高于 defaultConfig，所以构建类型里的赋值生效。

备选方案是在 `src/debug/AndroidManifest.xml` 里用 `tools:replace` 覆盖 `android:label`，需要额外命名空间与合并规则，且 profile 还要再复制一份；`resValue` + `@string/app_name` 则要新增资源文件并为每个构建类型重复赋值。占位符一份声明即可覆盖三处，采用它。

### 验收脚本的包名指向调试包

`tool/*_interruption_acceptance.sh` 的所有设备侧操作都要求目标是 debuggable 的调试包（`run-as` 才能读私有目录）。因此 `PKG` 改成 `top.kariscode.wmm.debug`，不保留旧标识。

## Risks / Trade-offs

- [`flutter run --release` 仍然等于生产身份，测试用的 release 包会写生产账本] → 在架构文档中明确「release 构建即生产构建，只用于发布与最终验收」；本次不引入第四种构建类型，若将来需要 release 模式的测试包，再按新变更加 `releaseTest` 构建类型或 flavor。
- [Flutter 插件升级后若不再自动创建 `profile`，`getByName("profile")` 会在配置阶段直接失败] → 失败是显式且早于编译的；任务里要求至少成功构建一次 profile APK，升级插件后同一任务会暴露问题。
- [占位符没按预期合并，两个包显示同一标签] → 任务要求分别检查 debug 与 release 的启动器标签，而不是只核对包名。
- [旧标识的安装与新包并存，用户设备上出现两个应用] → 已确认目标设备上没有需要保留的数据；文档与任务说明旧包可卸载，旧账本不可达是预期结果。
- [两个包用同一 debug keystore 签名] → 应用标识不同，签名是否相同不影响并排安装与升级；将来换正式 release keystore 也无需调整调试包。
- [桌面回退路径 `$HOME/.where_my_money` 仍不区分构建模式] → 首期只发布 Android，桌面路径仅用于测试注入口之外的回退；测试与环境都显式注入根目录，不在本次处理。

## Migration Plan

1. 合并构建配置：改 `namespace` / `applicationId`、加后缀与标签占位符、迁移 `MainActivity.kt`、更新两个脚本的 `PKG`。
2. `flutter run` 装调试包（`top.kariscode.wmm.debug`），确认真机与旧包并排、账本从空开始。
3. `flutter build apk --release` 产出 `top.kariscode.wmm`，在同一设备安装，确认生产包使用自己的账本。
4. 可选：在设备上卸载旧标识 `com.example.where_my_money`，其数据目录由系统一并清除。

回滚：还原 `android/app/build.gradle.kts` 与 `MainActivity.kt` 的路径/包名后重新安装，即可回到单一 `com.example.where_my_money` 身份；设备上旧标识的数据目录始终保留，回滚后仍可访问。

## Open Questions

- debug 启动器的最终文案（当前取 `WMM Debug`，也可用「记账（测试）」），只影响标签字符串，不改任务拆分，实施时定。
