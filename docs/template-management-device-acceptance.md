# 模板管理 · Android 真机验收（D-06）

2026 年 12 月 31 日，在华为 LYA-AL10（Android 10 / API 29，ARM64）上验证了「交易模板」管理页、快捷记账的模板页签和「更多 → 周期交易」中的模板复制入口。管理页支持拖动与上下箭头排序、隐藏、恢复及确认删除；新模板排在最前。

## 真机结果

[模板管理集成测试](../integration_test/template_management_test.dart)的 2 个场景全部通过，耗时约 36 秒。驱动输出中的 `+3` 包含 `tearDownAll`。手机通过 Wi-Fi ADB 连接，独立包 `wmm.kariscode.top.integration` 为每个场景创建临时 SQLite 数据库和测试账户。汇率服务模拟断网，首页关闭自动刷新和自动备份。各场景通过关闭仓库、重开数据库及重建首页核对持久化结果。[驱动日志](../build/template-management/integration-drive.log)

| 场景 | 操作和核对结果 | 截图 |
| --- | --- | --- |
| 隐藏、排序、恢复与删除 | 创建咖啡 18 元、午餐 26 元、房租 120 元，顺序为房租、午餐、咖啡。隐藏午餐后仍保留在管理页并显示已隐藏；上移至首位再下移回第二位。重开后顺序和隐藏状态保持，快捷记账只显示房租和咖啡。从咖啡模板入账 18 元，账户由 1,000 元结余 982 元。恢复午餐并确认删除咖啡，重开后只剩房租和午餐，余额和交易保持。 | [隐藏状态](../build/integration_screenshots/templates-01-hidden.png) · [选用时隐藏](../build/integration_screenshots/templates-02-hidden-in-entry.png) · [恢复并删除后](../build/integration_screenshots/templates-03-restored-and-deleted.png) |
| 草稿、周期规则与全部隐藏 | 模板全部隐藏后，选用页提示到管理页恢复并保留入口。恢复后重开草稿，保留未入账的 21.50 元并成功入账。周期规则继续显示独立快照「工作日咖啡」。删除手动模板并重开后，模板为空，草稿已清除，交易仍为 21.50 元，账户余额 978.50 元，周期规则保留。 | [全部隐藏](../build/integration_screenshots/templates-05-all-hidden.png) · [草稿入账后的周期规则](../build/integration_screenshots/templates-06-draft-and-rule.png) · [删除模板并重开](../build/integration_screenshots/templates-07-rule-after-delete.png) |

## 本地回归与调试包

[静态检查](../build/template-management/analyze.log)通过，[全量本地测试](../build/template-management/all.log)共 340 项通过。模板专项包括 [4 项业务与存储测试](../test/template_management_test.dart)和 [4 项组件测试](../test/template_management_ui_test.dart)。覆盖 SQLite v10 → v11、备份 schema 9 → 10、合并恢复、版本冲突、隐藏与恢复、排序与删除、草稿恢复、周期快照独立性，以及 320 × 568、1.6 倍字号和关闭动画下的操作布局。

重新构建[普通 WMM Debug](../build/app/outputs/flutter-apk/app-debug.apk)，核对包名 `wmm.kariscode.top.debug` 后覆盖安装。安装返回 `Success`，启动返回 `Status: ok`、`LaunchState: COLD`。见[构建](../build/template-management/debug-build.log)、[安装](../build/template-management/debug-install.log)和[启动](../build/template-management/debug-launch.log)。

## 复现

在项目根目录执行，将 `DEVICE_ID` 替换为 ARM64 真机标识。两种 APK 共用构建路径，先另存独立测试包。日志、截图和 APK 在本地 `build/` 目录。

```sh
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/template-management
flutter --no-version-check build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/template_management_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/template-management/wmm-integration-arm64.apk
flutter --no-version-check drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/template_management_test.dart --use-application-binary=build/template-management/wmm-integration-arm64.apk
flutter --no-version-check build apk --debug --no-pub
```
