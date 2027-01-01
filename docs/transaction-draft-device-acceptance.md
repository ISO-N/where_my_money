# 记账草稿 · Android 真机验收（B-37）

设备为华为 LYA-AL10，Android 10 / API 29，ARM64。设备本地日期为 2026 年 12 月 31 日（UTC+08:00）。验收使用独立安装包 `wmm.kariscode.top.integration`、临时 SQLite 账本和测试账户。设备通过 Wi-Fi ADB 连接，汇率服务模拟网络失败，首页关闭自动刷新和自动备份。

## 验收结果

[真机专项](../integration_test/transaction_draft_test.dart)的三条业务场景均通过，耗时约 32 秒。Flutter 将 `tearDownAll` 也计入，最终显示 `+4: All tests passed!`。[驱动日志](../build/drafts/integration-drive.log)

| 场景 | 操作与核对结果 | 截图 |
| --- | --- | --- |
| 自动保存与恢复 | 输入 `7+` 后等到自动保存，重开数据库。交易为 0 笔，余额 1,000 元。打开草稿后补入 `5` 并保存，再次重开只有一笔 12 元支出，余额 988 元，草稿已清除 | [明细页入口](../build/integration_screenshots/drafts-01-home.png) · [恢复算式](../build/integration_screenshots/drafts-02-expression.png) · [入账结果](../build/integration_screenshots/drafts-03-posted.png) |
| 多份草稿与独立删除 | 在完整编辑中输入 `8.123` 元，重开后另存一份 `6` 元的草稿。第一份保留原文且保存交易按钮禁用。放弃第一份后，另一份仍可单独删除。重开后草稿、交易均为空 | [退出选项](../build/integration_screenshots/drafts-04-exit.png) · [草稿列表](../build/integration_screenshots/drafts-05-list.png) · [金额校验](../build/integration_screenshots/drafts-06-invalid.png) |
| 原交易版本冲突 | 为已保存的小票写入编辑草稿，另行更新原交易。重开后从「更多 → 记账草稿」打开旧草稿，页面提示版本冲突并提供可复制摘要。原交易保留新备注，草稿保留供核对 | [冲突预览](../build/integration_screenshots/drafts-07-conflict.png) |

## 强制停止与冷启动

另用临时入口启动同一独立包，保留测试账本跨进程重开。录入全程使用页面操作，在键盘仍显示 `7+` 且自动保存已完成时执行 `adb shell am force-stop wmm.kariscode.top.integration`。确认原进程退出后冷启动，明细页显示一份草稿，余额仍为 1,000 元。打开草稿补入 `5`，页面显示 12 元。点击保存后再次强制停止并冷启动，交易为一笔 12 元支出，余额 988 元，草稿为零。两次启动均返回 `LaunchState: COLD`，三次进程标识各不相同。[冷启动记录](../build/drafts/cold-start.log)

自动保存会在输入停顿 600 毫秒或应用离开前台时发起写入。若进程在写入提交前就被终止，重启可恢复最近一次提交成功的版本。

## 本地回归及普通调试包

[静态检查](../build/drafts/analyze.log)通过，0 个问题。[全量本地测试](../build/drafts/all.log)通过 308 项，其中记账草稿专项包含 [13 项存储和 ViewModel 测试](../test/transaction_draft_test.dart)及 [5 项组件测试](../test/transaction_draft_ui_test.dart)。覆盖 v8 升级至 v9、原始字段与未完成商品、精确汇率与偏移、分摊、收付拆分、退款、周期事项、模板试用、保存失败重试、图片清理、并发版本和备份恢复。

普通调试包 `wmm.kariscode.top.debug` 已覆盖安装，冷启动成功。在「更多 → 记账草稿」确认默认方式为「自动保存」，可查看空列表。[普通调试包](../build/app/outputs/flutter-apk/app-debug.apk) · [安装记录](../build/drafts/debug-install.log) · [启动记录](../build/drafts/debug-launch.log) · [独立测试包](../build/drafts/wmm-integration-arm64.apk)

## 复现

以下命令运行本地检查及三条真机自动化场景。将 `DEVICE_ID` 换成 `flutter devices` 中的 ARM64 设备标识。两种构建共用 APK 输出路径，先另存测试包，再构建普通调试包。

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/drafts
flutter build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/transaction_draft_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/drafts/wmm-integration-arm64.apk
flutter drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/transaction_draft_test.dart --use-application-binary=build/drafts/wmm-integration-arm64.apk
flutter build apk --debug --no-pub
```

强制停止场景另行手动执行。在独立测试账本按上文步骤录入，分别在自动保存及入账后强制停止应用，再从桌面启动并核对。临时入口、截图、日志和 APK 位于本地 `build/` 目录，清理后需要重新生成。
