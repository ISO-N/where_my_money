# Proposal

## Why

账本路径来自 `LedgerDatabaseOpener` 调用的 `getNoBackupFilesDir()`，实际落在 `/data/data/<applicationId>/no_backup/ledger.sqlite`。当前 debug、profile、release 三个构建共用同一个应用标识 `com.example.where_my_money`，因此在真机上调试会直接读写生产账本：开发分支把数据库版本升到新值后，已安装的生产包再打开就会因版本过高拒绝启动；反向操作也可能让调试数据进入生产账本。把调试构建与生产构建拆成两个应用标识即可彻底隔离，且 `com.example.*` 无法用于上架，应用标识改名本来就是发布前必须完成的一步。

## What Changes

- 应用标识改为 `top.kariscode.wmm`：Android `applicationId` 与 `namespace` 保持一致，Kotlin 源码包与 `MainActivity.kt` 目录同步迁移。
- debug、profile 构建追加 `.debug` 后缀，得到 `top.kariscode.wmm.debug`；release 保持 `top.kariscode.wmm`。两个包可并排安装，账本、媒体副本与草稿分别落在各自的私有目录。
- debug 启动器标签改为可区分（`WMM Debug`），release 标签保持 `Where My Money`。
- `tool/scheduled_interruption_acceptance.sh`、`tool/template_interruption_acceptance.sh` 的硬编码包名改为调试包，否则 `run-as`、`pm clear`、`pidof`、`monkey -p` 会静默作用于不存在的包。
- 文档补一节「构建身份与账本隔离」，写明三个构建类型各自的标识与数据目录。
- 不改 Dart 代码、不改 Drift schema 与账本版本、不新增依赖。
- 明确不做：旧包账本迁移（已确认目标真机上没有需要保留的数据）；Dart 包名 `where_my_money` 改名；iOS、macOS、Linux、Windows 的应用标识统一；flavor 化或新增第四种构建类型。
- **BREAKING**：应用标识变更使现有安装成为独立应用，旧包账本对新包不可达。这是预期行为，不是缺陷。

## Capabilities

### New Capabilities

无。本次不引入新的系统行为，只改变既有能力所依托的构建身份与存储位置。

### Modified Capabilities

- `offline-ledger`: 新增「构建变体的账本隔离」要求。调试与性能构建使用独立应用标识，因此其账本、媒体副本与草稿位于独立的应用私有目录；运行或升级调试构建 SHALL NOT 改变生产构建的账本，生产构建 SHALL NOT 因此无法打开自己的账本。

## Impact

- **构建配置**：`android/app/build.gradle.kts`（`namespace`、`applicationId`、构建类型后缀、启动器标签占位符）、`android/app/src/main/AndroidManifest.xml`（`android:label`）、`android/app/src/main/kotlin/com/example/where_my_money/MainActivity.kt` 迁移到 `top/kariscode/wmm/`。
- **工具脚本**：上述两个验收脚本的 `PKG`；两者都用 `run-as` 读应用私有目录，包名错误时因 `|| true` 而静默失败。
- **文档**：`docs/where-my-money-technical-architecture.md` 增加构建身份与账本隔离说明。
- **数据**：无 schema 变更、无迁移、无版本号变更；应用身份变更后旧包账本不可达属于已确认的预期结果。
- **测试**：不新增 Dart 单元或组件测试；验证以构建产物的包名与真机并排安装、独立账本为准，集成测试按仓库规则只抽查受影响的最小范围。
