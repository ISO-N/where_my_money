# 账户管理 · Android 真机验收

验证日期：2026 年 12 月 30 日，UTC+08:00。设备为华为 LYA-AL10，Android 10 / API 29，ARM64。

本轮使用独立的 `wmm.kariscode.top.integration` 安装包，每条场景使用临时 SQLite 数据库和测试账户。汇率服务固定模拟网络失败，首页不启动联网刷新和自动备份。设备通过 Wi-Fi ADB 连接，未切换飞行模式；验证的是网络服务不可用时本地账户管理、记账及备份恢复的行为。

## 验收结果

三条真机业务场景全部通过，运行约 30 秒；Flutter 另将 `tearDownAll` 记作一次成功，日志最终显示 `+4 All tests passed`。保存了六张截图，并复核账户开关、资产范围和删除保护的显示。

| 场景 | 实际操作与金额核对 |
| --- | --- |
| 编辑、停用、资产范围、排序与手动记账 | 主卡期初 1,000 元，备用卡 200 元。通过页面把主卡改名为“离线生活卡”，停用后总资产仍为 1,200 元；关闭参与资产汇总后为 200 元。将主卡下移，新记一笔时提示原默认账户已停用，回退到备用卡；保存 10 元支出，主卡仍为 1,000 元，备用卡为 190 元，支出为 10 元。关闭并重开数据库后，交易、开关和顺序均保留 |
| 引用保护和删除误建账户 | 删除被账本默认值引用的账户时显示“账户仍被引用”，说明“默认账户 1 项”，并可选择停用。之后通过页面新建无引用账户，再确认删除；原账户及其 1,000 元期初记录保留 |
| 停用负债、外币缺汇率与备份恢复 | 人民币资产 1,000 元、信用卡欠款 300 元、美元资产 100 美元。停用信用卡仍计负债 300 元，排除美元账户后不产生资产缺汇率提示。再排除信用卡，净资产为 1,000 元。完整备份恢复并重开数据库后，停用及汇总设置保持，信用卡原币余额仍为 −300 元，美元账户仍为 100 美元 |

## 本地回归

静态检查通过，0 个问题。账户管理专项包含 13 项领域、存储及 ViewModel 测试和 3 项组件测试，均通过，覆盖四种状态组合、历史交易与退款、旧草稿失效及恢复、模板与周期重试、引用保护、陈旧版本、事务回滚、v7 升级、旧备份默认值，以及备份替换和合并。组件测试同时检查 320×568 屏幕、1.6 倍字体和减少动画设置。

完整本地回归通过，共 **290 项测试**。执行记录见 [tests.log](../build/account-management/tests.log)，静态检查记录见 [analyze.log](../build/account-management/analyze.log)。

已重新构建普通 WMM Debug APK，核对应用标识为 `wmm.kariscode.top.debug`，覆盖安装到同一真机并冷启动成功。安装返回 `Success`，启动返回 `Status: ok`、`LaunchState: COLD`。独立测试 APK 已另行保留。

## 复现

在项目根目录执行；将 `DEVICE_ID` 替换为 `flutter devices` 显示的 ARM64 Android 真机标识。

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/account-management
flutter build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/account_management_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/account-management/wmm-integration-arm64.apk
flutter drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/account_management_test.dart --use-application-binary=build/account-management/wmm-integration-arm64.apk
flutter build apk --debug --no-pub
```

最后一步恢复普通 WMM Debug 安装包。测试包和普通调试包使用不同的应用标识，但会占用相同的 Flutter 默认 APK 输出路径，因此先保留测试 APK。

## 截图与入口

入口为“更多 → 账户管理”或“账户 → 账户管理”，账户详情页也可进入编辑和管理。

- [停用仍计入资产](../build/integration_screenshots/accounts-01-stopped-still-counted.png)
- [独立的资产汇总开关与顺序](../build/integration_screenshots/accounts-02-independent-assets-and-order.png)
- [手动记账后重开](../build/integration_screenshots/accounts-03-manual-entry-after-reopen.png)
- [删除引用保护](../build/integration_screenshots/accounts-04-protected-deletion.png)
- [删除未使用账户](../build/integration_screenshots/accounts-05-unused-account-deleted.png)
- [恢复后的汇总范围与原币余额](../build/integration_screenshots/accounts-06-asset-scope-after-restore.png)

测试代码见 [account_management_test.dart](../integration_test/account_management_test.dart)，截图索引见 [integration_response_data.json](../build/integration_response_data.json)。构建产物和日志位于忽略提交的 `build/`，清理后需重新生成。

- [普通 WMM Debug APK](../build/app/outputs/flutter-apk/app-debug.apk)
- [独立测试 APK](../build/account-management/wmm-integration-arm64.apk)
- [普通包构建记录](../build/account-management/debug-build.log)、[安装记录](../build/account-management/debug-install.log)、[冷启动记录](../build/account-management/debug-launch.log)
