# 汇率功能 · Android 真机验收

验证日期：2026 年 12 月 29 日，UTC+08:00。设备为华为 LYA-AL10，Android 10 / API 29，ARM64。功能范围及与参考项目的对照见[汇率业务语义](exchange-rates.md)。

## 结果

| 检查 | 实际结果 |
| --- | --- |
| 静态检查 | `flutter analyze --no-pub` 通过，0 个问题 |
| 本地回归 | 102 项全部通过，包含 47 项新增汇率领域、仓库、来源格式与组件测试，以及原有 55 项账务/退款测试 |
| 真机业务回归 | 17 条全部通过：新增 3 条汇率业务流程，加原有 4 条退款与 10 条账务流程 |
| 真机实连诊断 | 另 1 条诊断用例通过，分别记录 3 个真实来源的连接结果及本地数据保留情况，详情见下表 |
| 截图 | 8 张汇率截图，另重新生成 7 张退款回归截图；已复核汇率金额、币种、来源、缓存、错误和禁用状态 |
| 普通调试包 | 已重新构建 `app-debug.apk`，核对包名 `wmm.kariscode.top.debug`；使用 `adb install -r` 更新安装到同一设备，冷启动返回 `Status: ok` |

真机共 18 条用例，耗时约 3 分 49 秒；测试框架额外把 `tearDownAll` 计为一次成功，所以日志末尾显示 `+19`。实连诊断用例通过表示完成了成功或失败分支与数据保留检查，并不表示 3 个端点都可达。

## 新增业务流程

| 场景 | 操作与核对 |
| --- | --- |
| 离线自定义汇率与换算基准 | 填写 7.2 CNY = 1 USD，换算后将 USD 行设为基准，输入显示 1.00 USD，而报表本位币仍是 CNY。关闭自动更新，重开 SQLite 后设置与 7.20 汇率保留，模拟服务没有收到请求。删除 USD 的自定义报价后不再显示旧值 |
| 来源与缓存设置 | 从 Frankfurter 切换到 ECB，等待模拟报价更新；关闭自动更新，将缓存期限设为 1 天。清除联网缓存后按钮禁用，手工 GBP 报价保留；重开后来源、开关、期限仍一致，USD 联网值已清除 |
| 失败重试与历史快照 | 模拟断网时使用本地 7.20 报价，72 CNY 换算显示 10.00 USD；重试后使用新 7.00 报价，显示 10.29 USD。原 3 USD 消费仍按保存的 7.20 折为 21.60 CNY，重开 SQLite 后一致 |

所有业务用例均在独立 `wmm.kariscode.top.integration` 包中运行，每条使用临时 SQLite 数据库，未清除或写入正式版账本。模拟联网服务验证可重复的成功和失败行为，真实来源诊断单独启用。设备保持 Wi-Fi ADB 连接，没有切换飞行模式。

## 真实来源结果

| 运行环境 | 来源 | 结果 |
| --- | --- | --- |
| 华为真机 | Frankfurter | 成功获取 154 条外币报价；生效日 2026-12-29。已在页面显示 100 CNY → 14.97 USD，保存缓存后重开换算结果一致 |
| 华为真机 | 匈牙利央行 | 成功获取 32 条外币报价；生效日 2026-12-28，SOAP、逗号小数与单位归一化正常 |
| 华为真机 | ECB | `HandshakeException`，系统返回 `CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate`。保留本地手工报价，没有禁用证书校验 |
| Linux 开发机 | 全部 21 个在线来源 | 20 个成功请求并解析；乌兹别克斯坦央行 `HandshakeException`。该结果单独写入来源诊断文件，不替代真机结论 |

每个来源的真实可用性会随设备、网络、证书链及官方服务变化。本轮没有在手机上逐一实连其他 18 个在线来源；iOS、macOS、Windows、Linux 桌面界面与 Web 未作平台验收。

## 本轮修正

- 为手工报价历史折叠项增加独立 `PageStorageKey`，避免与列表滚动偏移共用键而触发类型错误。
- 自定义汇率保存或放弃后，先更新 `PopScope`，在下一帧关闭，与现有退款表单保持一致。
- 双金额编辑准确还原 9 位整数、4 位小数的比值；无法放入双金额输入范围的旧精度报价显示原值并要求新输入，防止误写 1:1。
- 意大利银行请求明确声明 `Accept: application/json`；匈牙利央行使用其 WSDL 公布的 HTTP SOAP 地址，并仅对对应域名配置平台例外。
- 来源选择的测试通过 `ListTile` 定位，避免搜索框中相同文字被算作第二个选项。

## 复现与产物

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
dart run tool/check_exchange_rates.dart
mkdir -p build/integration
flutter build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/app_test.dart --dart-define=WMM_LIVE_RATES=true
cp build/app/outputs/flutter-apk/app-debug.apk build/integration/wmm-rates-integration-arm64.apk
flutter drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart --use-application-binary=build/integration/wmm-rates-integration-arm64.apk
flutter build apk --debug --no-pub
```

将 `DEVICE_ID` 替换为 ARM64 Android 真机标识。真实源诊断可能因端点不可达返回退出码 1，可独立运行；不需要联网诊断时，构建测试包可省略 `--dart-define=WMM_LIVE_RATES=true`。最后一步恢复普通 WMM Debug 包，避免通用输出路径遗留测试 APK。

- [业务与实连诊断日志](../build/integration/exchange-rate-device.log)、[结构化结果与截图索引](../build/integration_response_data.json)。
- [静态检查](../build/integration/exchange-rate-analyze.log)、[102 项本地回归](../build/integration/exchange-rate-local-tests.log)。
- [全部来源联网诊断](../build/integration/exchange-rate-sources.json)、[来源诊断日志](../build/integration/exchange-rate-sources.log)。
- [自定义双金额输入](../build/integration_screenshots/rates-01-custom-two-amounts.png)、[切换换算基准](../build/integration_screenshots/rates-02-conversion-baseline.png)、[删除自定义币种](../build/integration_screenshots/rates-03-custom-deleted.png)。
- [来源与缓存设置](../build/integration_screenshots/rates-04-source-and-policy.png)、[清缓存后禁用](../build/integration_screenshots/rates-05-cleared-cache.png)。
- [失败后离线换算](../build/integration_screenshots/rates-06-offline-cache.png)、[重试后的新报价](../build/integration_screenshots/rates-07-refreshed-cache.png)、[真实 Frankfurter 报价](../build/integration_screenshots/rates-08-live-source.png)。
- [独立测试 APK](../build/integration/wmm-rates-integration-arm64.apk)、[普通 WMM Debug APK](../build/app/outputs/flutter-apk/app-debug.apk)、[安装记录](../build/integration/exchange-rate-debug-install.log)、[启动记录](../build/integration/exchange-rate-debug-launch.log)。

产物位于忽略提交的 `build/`，清理目录后需重新生成。此前商品退款的独立验收记录保留在[退款真机验收](refund-device-acceptance.md)。
