# 再记一笔 · Android 真机验收（B-38）

2026 年 12 月 31 日（设备时间 UTC+08:00），华为 LYA-AL10，Android 10 / API 29，ARM64。在支出、收入或转账详情的金额下方点「再记一笔」进入新单。点日期可手动修改时间，右侧可在原交易时间与当前时间之间切换。

## 真机结果

[草稿集成测试](../integration_test/transaction_draft_test.dart)中的 3 条再记一笔场景和 3 条原有草稿场景全部通过。驱动耗时约 61 秒，日志中的 `+7` 含 `tearDownAll`。测试包为 `wmm.kariscode.top.integration`，每条场景使用独立的临时 SQLite 账本。设备通过 Wi-Fi ADB 连接，汇率服务模拟网络失败，首页关闭自动刷新和自动备份。[驱动记录](../build/duplicate-entry/integration-drive.log)

| 场景 | 操作与金额核对 | 截图 |
| --- | --- | --- |
| 筛选后复制整单，恢复后入账 | 原价 120 元，实付 108 元。只查看旅行账本的 48 元明细，点「再记一笔」仍带入全部 4 行。自动保存后重开数据库，原单 1 笔，主卡 922 元、零钱 170 元。恢复草稿，点「用原时间」，标题改为「再次采购」后保存。重开共 2 笔，支出 216 元，主卡 844 元、零钱 140 元，草稿已清除。新单的日常、旅行、工作分别为 33.33、48、26.67 元 | [原单筛选](../build/integration_screenshots/duplicate-01-filtered.png) · [完整新单](../build/integration_screenshots/duplicate-02-whole.png) · [拆分付款](../build/integration_screenshots/duplicate-03-split.png) · [入账后明细](../build/integration_screenshots/duplicate-04-posted.png) |
| 外币收入、汇率与独立放弃 | 原单收入 100 美元，汇率 6.80。更新当日本机报价为 7.20 后复制，确认表单显示新报价。放弃后余额 100 美元，另一份草稿保留。再次复制并保存，重开后余额 200 美元，两笔收入分别折合 680 元和 720 元，合计 1,400 元 | [新单汇率](../build/integration_screenshots/duplicate-05-rate.png) · [收入和保留的草稿](../build/integration_screenshots/duplicate-06-income.png) |
| 停用转出账户 | 主卡转账 32 元后停用。复制该笔转账时表单提示重选，保存按钮禁用。更换为备用卡后保存。重开后主卡 968 元，备用卡 168 元，转入卡 64 元，净资产合计 1,200 元 | [停用提示](../build/integration_screenshots/duplicate-07-disabled.png) · [重开后余额](../build/integration_screenshots/duplicate-08-balances.png) |

## 本地回归和调试包

静态检查 0 个问题，全量本地测试 316 项通过。6 项[业务与存储测试](../test/duplicate_entry_test.dart)还覆盖原照片和退款数量隔离、原单删除后继续草稿、跨日时区与精确汇率、隐藏分类、工资扣项、跨币种转账、周期期次及重复提交。2 项[草稿组件测试](../test/transaction_draft_ui_test.dart)覆盖退出时询问、关闭草稿、小屏与大字体，另在[退款组件测试](../test/refund_ui_test.dart)核对入口范围。[静态检查](../build/duplicate-entry/analyze.log) · [全量测试](../build/duplicate-entry/all.log)

普通 WMM Debug 已重新构建，核对包名 `wmm.kariscode.top.debug` 后覆盖安装。安装返回 `Success`，启动返回 `Status: ok`、`LaunchState: COLD`。[调试 APK](../build/app/outputs/flutter-apk/app-debug.apk) · [构建](../build/duplicate-entry/debug-build.log) · [安装](../build/duplicate-entry/debug-install.log) · [启动](../build/duplicate-entry/debug-launch.log)

## 复现

在项目根目录运行，将 `DEVICE_ID` 替换为 ARM64 真机标识。独立测试包和普通调试包共用默认构建路径，先另存测试包。日志、截图和安装包位于本地 `build/` 目录。

```sh
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/duplicate-entry
flutter --no-version-check build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/transaction_draft_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/duplicate-entry/wmm-integration-arm64.apk
flutter --no-version-check drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/transaction_draft_test.dart --use-application-binary=build/duplicate-entry/wmm-integration-arm64.apk
flutter --no-version-check build apk --debug --no-pub
```
