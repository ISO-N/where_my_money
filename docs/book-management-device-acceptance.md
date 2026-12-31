# 账本管理 · Android 真机验收（A-21）

2026 年 12 月 31 日，在华为 LYA-AL10（Android 10 / API 29，ARM64）上验证了「更多 → 账本管理」和「切换账本 → 账本管理」两个入口。每个账本可以改名、上移、下移、选择默认付款账户、隐藏、恢复和删除。右上角「＋」可新建账本。

## 真机结果

[账本管理集成测试](../integration_test/book_management_test.dart)的 3 个场景全部通过，耗时约 53 秒。驱动输出中的 `+4` 包含 `tearDownAll`。手机通过 Wi-Fi ADB 连接，独立包 `wmm.kariscode.top.integration` 为每个场景创建临时 SQLite 数据库和测试账户。汇率服务模拟断网，首页关闭自动刷新和自动备份。各场景通过关闭仓库、重开数据库及重建首页核对持久化结果。[驱动日志](../build/book-management/integration-drive.log)

| 场景 | 操作和核对结果 | 截图 |
| --- | --- | --- |
| 改名、排序与默认付款 | 将「旅行」改成「日常生活」时出现重名提示。改为「周末出游」，上移至首位，固定使用「零钱」。重开后从「全部账本」点「记一笔」自动选中该账本和账户。支出 26 元，再次重开后该账本支出 26 元，零钱由 200 元降至 174 元，生活卡余额 1,000 元。 | [管理页](../build/integration_screenshots/books-01-order-and-default.png) · [新单默认项](../build/integration_screenshots/books-02-new-entry.png) |
| 隐藏、搜索与备份恢复 | 小票原价 120 元，实付 108 元，旅行分摊 43.20 元。筛选「旅行」后改名为「海岛假期」。删除提示关联 1 笔交易，改选隐藏后首页回到全部账本，支出 108 元。搜索新名称命中 4 行中的 1 行，金额 43.20 元。备份后恢复显示，再用备份替换，重开后该账本恢复为隐藏状态，生活卡余额 892 元。 | [交易保护](../build/integration_screenshots/books-03-used-book.png) · [全部账本](../build/integration_screenshots/books-04-all-books.png) · [按新名称查账](../build/integration_screenshots/books-05-hidden-history.png) |
| 草稿保护与空账本删除 | 从切换菜单新建「装修」，为它保存 36.50 元草稿。删除提示关联 1 份草稿。隐藏后重开，生活卡余额仍为 1,000 元。继续草稿时保留原金额并提示重选。改为「日常生活」入账，再确认删除「装修」。重开后草稿已清除，只有 1 笔 36.50 元支出，生活卡余额 963.50 元。 | [草稿保护](../build/integration_screenshots/books-06-draft-protection.png) · [重选提示](../build/integration_screenshots/books-07-reselect.png) · [重开后明细](../build/integration_screenshots/books-08-after-reopen.png) |

## 本地回归与调试包

[静态检查](../build/book-management/analyze.log)通过，[全量本地测试](../build/book-management/all.log)共 332 项通过。账本专项包括 [11 项业务与存储测试](../test/book_management_test.dart)和 [5 项组件测试](../test/book_management_ui_test.dart)。覆盖 SQLite v9 → v10、备份 schema 8 → 9、合并恢复、版本冲突、最后一个可用账本、退款与周期重试、未完成商品和草稿引用、写入失败重试。320 × 568、1.6 倍字号和关闭动画的组合还验证了账本、账户、分类同时失效时可以重选账本。[专项日志](../build/book-management/widget.log)

重新构建[普通 WMM Debug](../build/app/outputs/flutter-apk/app-debug.apk)，核对包名 `wmm.kariscode.top.debug` 后覆盖安装。安装返回 `Success`，启动返回 `Status: ok`、`LaunchState: COLD`，系统报告主界面进入前台。[构建](../build/book-management/debug-build.log) · [安装](../build/book-management/debug-install.log) · [启动](../build/book-management/debug-launch.log)

## 复现

在项目根目录执行，将 `DEVICE_ID` 替换为 ARM64 真机标识。两种 APK 共用构建路径，先另存独立测试包。日志、截图和 APK 在本地 `build/` 目录。

```sh
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub --concurrency=2 --reporter expanded
mkdir -p build/book-management
flutter --no-version-check build apk --debug --no-pub --target-platform android-arm64 --target=integration_test/book_management_test.dart
cp build/app/outputs/flutter-apk/app-debug.apk build/book-management/wmm-integration-arm64.apk
flutter --no-version-check drive --no-pub -d DEVICE_ID --driver=test_driver/integration_test.dart --target=integration_test/book_management_test.dart --use-application-binary=build/book-management/wmm-integration-arm64.apk
flutter --no-version-check build apk --debug --no-pub
```
