# 商品退款 · Android 真机验收

验证日期：2026 年 12 月 29 日，UTC+08:00。设备为华为 LYA-AL10，Android 10 / API 29，ARM64。

本轮在独立的 `wmm.kariscode.top.integration` 安装包中运行，每个用例使用临时 SQLite 数据库与测试账户。汇率服务模拟网络失败，外币用例使用本地缓存报价；设备通过 Wi-Fi ADB 连接，本轮没有切换飞行模式。

## 验收结果

| 检查 | 实际结果 |
| --- | --- |
| 静态检查 | `flutter analyze --no-pub` 通过，0 个问题 |
| 本地回归 | `flutter test --no-pub --concurrency=2 --reporter expanded` 通过，55 项，包含 16 项退款领域、存储、ViewModel 与组件测试 |
| Android 真机 | 14 条业务流程全部通过：4 条新增退款流程与 10 条既有账务流程，耗时约 3 分 7 秒 |
| 视觉复核 | 已检查 7 张退款真机截图，覆盖商品与数量、错误提示、保存禁用、原单保护、到账账户、净支出及异币实际到账 |
| 普通调试包 | 已重新构建 `app-debug.apk`，核对包名为 `wmm.kariscode.top.debug`，通过 `adb install -r` 更新到真机并冷启动成功；独立测试 APK 保留在 `build/integration/` |

Flutter 测试输出中的 `tearDownAll` 另计一次成功，日志最终显示 `+15`；其中业务流程为 14 条。

### 退款场景与金额核对

人民币小票沿用原价 120 元、实付 108 元的测试夹具，包含日常、旅行和工作三个账本，银行卡期初 1,000 元。每条场景独立建账。

| 场景 | 真机操作与核对结果 |
| --- | --- |
| 部分退货、编辑与删除 | 从原小票选择鲜牛奶，购买 2 件退 1 件，建议及实际退款 11.25 元。原实付仍为 108 元，净支出 96.75 元，银行卡余额 903.25 元。重新打开数据库后已退 1、可退 1；退款改成 10 元后余额 902 元，删除后恢复为 892 元且原单保留 |
| 数量校验、仅退差价与原单保护 | 输入退货 3 件时显示最多可退 2，保存禁用。切换仅退差价、填写 3 元，返回后继续编辑保留草稿。保存并重开后已退数量仍为 0、可退 2，余额 895 元；删除有关联退款的原单时显示中文错误并保留两笔记录 |
| 多账户付款与跨账本退款 | 原单银行卡付 80 元，微信零钱付 28 元，零钱期初 50 元。退鲜牛奶 1 件和旅行洗漱包 1 件，明确选择微信零钱收款 54.45 元。重开后银行卡余额 920 元，微信零钱 76.45 元；日常、旅行、工作支出分别为 24.75、0、28.80 元，退款资金流入 54.45 元 |
| 外币退款与人民币实际到账 | 昨日购买 100 美元商品，原消费汇率 7.20；今日退 0.5 件、退款 50 美元，使用缓存汇率 6.80，人民币卡实际收到 340 元。重开后人民币卡余额 1,340 元、美元卡余额 100 美元，原汇率保留 7.20，退款汇率 6.80，合计净支出折人民币 380 元 |

既有 10 条流程继续覆盖模板创建与复用、工资扣项、示例账本生成、快捷录入与完整表单草稿、离线计算与账户默认值、跨账本小票编辑删除、转账、估值、异币转账实际到账，以及缺汇率保存和手工补录。

## 测试流程修正

- 外币原单使用昨日日期，先展开昨日分组；跨月时切回上个月，避免定位尚未展开的交易。
- 实际到账输入框的定位显式使用 `ValueKey<(String, String?)>`，与页面控件一致；`ValueKey` 的类型参数不同会导致查找失败。
- 所有真机用例通过统一包装，在 `finally` 中卸载页面，随后才关闭仓库和删除临时数据库，避免失败用例的监听器影响后续流程。
- 驱动在成功或失败后均保存已捕获截图，并在 JSON 结果中记录截图路径。

## 复现与产物

在项目根目录运行。将 `DEVICE_ID` 换成 `flutter devices` 显示的 ARM64 Android 真机标识。

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/integration
flutter build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/app_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/integration/wmm-integration-arm64.apk
flutter drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart --use-application-binary=build/integration/wmm-integration-arm64.apk
flutter build apk --debug --no-pub
```

最后一步恢复供日常使用的 WMM Debug 包。测试包与普通调试包共用 Flutter 的默认构建输出文件名，因此先复制测试包再构建普通包。

- [真机业务日志](../build/integration/real-device.log)、[静态检查记录](../build/integration/final-analyze.log)、[本地回归记录](../build/integration/final-tests.log)。
- [独立测试 APK](../build/integration/wmm-integration-arm64.apk)、[普通 WMM Debug APK](../build/app/outputs/flutter-apk/app-debug.apk)。
- [普通调试包安装记录](../build/integration/debug-install.log)、[冷启动记录](../build/integration/debug-launch.log)。
- [商品与部分退款](../build/integration_screenshots/refund-01-partial-form.png)、[退款后小票](../build/integration_screenshots/refund-02-receipt-summary.png)、[数量超限](../build/integration_screenshots/refund-03-quantity-validation.png)。
- [原单删除保护](../build/integration_screenshots/refund-04-original-protection.png)、[选择到账账户](../build/integration_screenshots/refund-05-split-account.png)、[跨账本退款汇总](../build/integration_screenshots/refund-06-cross-ledger-summary.png)、[异币实际到账](../build/integration_screenshots/refund-07-foreign-actual-deposit.png)。
- [截图路径索引](../build/integration_response_data.json)。以上产物位于忽略提交的 `build/`，清理构建目录后需重新生成。

本轮不包含真实相机与相册选取、线上汇率端点和飞行模式下的系统行为；对应的历史页面验收见 [UI / UX / Motion 规范](ui-ux-motion.md#本次交付验证)。
