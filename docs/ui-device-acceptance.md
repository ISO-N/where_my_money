# 前端 P2、P3 问题修复与 Android 真机验收

验证日期：2027 年 1 月 1 日，UTC+08:00。设备：华为 LYA-AL10，Android 10 / API 29，ARM64，截图输出 1080×2340。使用 Flutter 3.50.4 / Dart 3.14.4。

上一轮验收报告列出的两项 P2、两项 P3 均已修复。本次使用独立的 `wmm.kariscode.top.integration` 安装包、临时 SQLite 数据库和故意失败的汇率服务验证；普通调试包最后重新构建并安装。

## 修复结果

| 优先级 | 原问题 | 修复后的行为与真机证据 |
| --- | --- | --- |
| P2 | 新建周期规则按返回会直接丢弃未保存内容 | 系统返回和顶栏返回均检查名称、记账内容及计划设置。存在改动时可选「继续编辑」或「放弃修改」；继续编辑保留输入，明确放弃后才退出。未修改或保存成功可直接退出。[退出确认](../build/integration_screenshots/p2p3-recurring-exit-confirmation.png)、[继续编辑后的输入](../build/integration_screenshots/p2p3-recurring-input-preserved.png)、[保存后的规则](../build/integration_screenshots/p2p3-recurring-saved.png) |
| P2 | 搜索默认展开全部筛选，首屏看不到结果 | 默认收起筛选，首屏优先展示结果。已选账本、账户、分类、类型、币种、日期及金额范围以可单独移除的摘要显示；展开、收起、移除某项和从详情返回均保留其余条件与关键词。[默认结果](../build/integration_screenshots/p2p3-search-default-results.png)、[筛选摘要](../build/integration_screenshots/p2p3-search-active-filters.png)、[无结果](../build/integration_screenshots/p2p3-search-no-results.png) |
| P3 | 200% 字号下首页月份、日期换行生硬 | 月份使用完整的中文年月；空间不足时将翻月与回到今天按钮放到下一行。日期保持完整，日汇总按可用宽度调整排列，展开和收起仍可操作。[浅色 200%](../build/integration_screenshots/p2p3-light-dates-200.png)、[深色 200%](../build/integration_screenshots/p2p3-dark-dates-200.png) |
| P3 | 窄屏的外币下一步操作变成纯箭头 | 完整文案放不下时显示「继续」，允许两字分行，保留「下一步」读屏语义及提示；金额旁继续说明要补填的到账或扣款币种。[200% 下一步操作](../build/integration_screenshots/p2p3-foreign-next-step-200.png)、[实际到账填写后保存](../build/integration_screenshots/p2p3-foreign-transfer-saved.png) |

年月与日期布局按实际文本宽度和系统字号判断，不压低用户设置的字号。原有底部导航对齐修复继续保留。

## 验证范围

- `flutter analyze --no-pub`：通过，0 个问题。[日志](../build/p2-p3-fixes/analyze.log)
- `flutter test --no-pub --concurrency=2 --reporter expanded`：376 项全部通过，包含本次新增的 10 项组件回归。[日志](../build/p2-p3-fixes/all-tests.log)
- 新增 Android 真机回归共 5 个业务场景，全部通过；框架另计 `tearDownAll` 一次，末尾为 `+6 All tests passed`，运行约 37 秒。[日志](../build/p2-p3-fixes/device-tests.log)、[截图索引](../build/p2-p3-fixes/device-response.json)

五个真机场景分别覆盖：周期规则继续编辑、保存和明确放弃；搜索首屏、详情返回、摘要移除和无结果；浅色大字号年月与日期操作；深色相同流程；大字号下外币转账的下一步及实际到账保存。最后一项核对初始人民币 1,000 元转出 700 元、实际到账 100 美元，保存后人民币余额为 300 元、美元余额为 100 美元，未填写实际到账前没有生成交易。

本地新增回归还覆盖周期规则仅修改计划、还原原值后返回、保存校验失败后继续编辑；320×568 下 100%／150%／200% 字号的外币操作文字；以及 320、430、760 宽度下完整年月和日期、翻月与日期展开。

本轮没有重新执行此前的 36 项综合真机流程，未将其旧定位失败记录改为通过。相关入口仅同步调整了搜索默认收起和窄屏下一步的定位。相机、真实线上更新、release 安装及其他厂商设备不属于这五个场景的结果。

## 复现与交付

永久测试入口为 [ui_acceptance_test.dart](../integration_test/ui_acceptance_test.dart)，复用现有 [integration_test 驱动](../test_driver/integration_test.dart)。将下方的 `DEVICE_ID` 替换为 `flutter devices` 显示的 ARM64 Android 设备标识。

```sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=2 --reporter expanded
flutter build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/ui_acceptance_test.dart
flutter drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/ui_acceptance_test.dart --use-application-binary=build/app/outputs/flutter-apk/app-debug.apk
flutter build apk --debug --no-pub --target-platform android-arm64
```

最后一条命令恢复普通 WMM Debug APK，避免把默认产物留成自动运行的测试包。产物和验证记录保存在忽略提交的 `build/` 中，清理后需重新生成。

- [普通 WMM Debug ARM64 APK](../build/app/outputs/flutter-apk/app-debug.apk)
- [独立真机回归 APK](../build/p2-p3-fixes/ui-acceptance-arm64.apk)
- [普通包构建](../build/p2-p3-fixes/delivery-build.log)、[安装](../build/p2-p3-fixes/delivery-install.log)、[冷启动](../build/p2-p3-fixes/delivery-launch.log)
