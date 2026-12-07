# Tasks

## 1. 依赖与数据库骨架

- [ ] 1.1 在 `pubspec.yaml` 增加 `xml` 依赖并执行 `flutter pub get`，用 `timeout 30s flutter analyze` 确认依赖解析成功且无新增告警
- [ ] 1.2 在 `lib/data/database/tables.dart` 新增 `ExchangeRates` 表（`currency` 外键引用 `currencies.code`；`rate_scaled`、`source`、`fetched_at_ms`，汇率列可空并带正数与范围 CHECK）与 `ExchangeRateOverrides` 表（主键 `(currency, deleted_at_ms)`，`rate_scaled`、`created_at_ms`、`updated_at_ms`，部分唯一索引保证同一币种至多一行 `deleted_at_ms = 0`），用 `dart run build_runner build --delete-conflicting-outputs` 确认生成成功
- [ ] 1.3 在 `AppSettings` 增加 `exchange_rate_source`（默认 `euro_central_bank`）、`exchange_rate_cache_expiration`（默认 `0`）、`auto_update_exchange_rates`（默认 `false`）、`exchange_rate_sort`、`exchange_rate_proxy`（默认 `system`）、`exchange_rate_skip_tls_verify`（默认 `false`）并补 CHECK，重新生成代码确认通过
- [ ] 1.4 把 `AppDatabase.schemaVersion` 提升到 7，执行 `dart run drift_dev make-migrations` 生成 v7 快照与 `.steps.dart`，确认 `drift_schemas/app_database/` 与 `test/drift/app_database/generated/` 出现 v7 产物
- [ ] 1.5 在 `onUpgrade` 中以单个事务建两张表与部分唯一索引、为全部 158 个内置币种预置 `exchange_rates` 行（汇率列全 NULL）、覆盖表初始为空、补 `app_settings` 新列默认值，提交前执行 `PRAGMA foreign_key_check`；用新增的 v6→v7 迁移测试（`test/support/v6_fixture.dart` 提供旧数据）验证升级后表、索引与数据符合预期
- [ ] 1.6 更新 `docs/where-my-money-database-design.md` 的表清单、约束与版本升级章节，并确认文档描述与生成的 schema 快照一致

## 2. 领域层：汇率定点换算与规则

- [ ] 2.1 在 `lib/domain/` 新增汇率模型与常量（`1e8` 放大因子、基准行恒为 `1e8`、可表示范围），用 `test/domain/exchange_rate_rules_test.dart` 验证边界值与非法值被拒绝
- [ ] 2.2 实现有效汇率选择（覆盖 ?? 抓取 ?? 未设）与「未设不得当作 1」的规则，用同一测试文件验证三种来源与回落行为
- [ ] 2.3 实现 `rate[目标] ÷ rate[源]` 的 BigInt 整数换算与按目标币种小数位截断，用 `test/domain/exchange_rate_conversion_test.dart` 验证 0/2/3 位小数币种、极大金额不溢出、截断方向正确
- [ ] 2.4 实现比例式录入解析（「基准金额 : 目标金额」）与小于 `1e-8` 的拒绝规则，用同一测试文件验证 `1 : 7.24`、极小值、零与负值
- [ ] 2.5 扩展展示格式：自适应 `x : 1` / `1 : x` 与小汇率至少 6 字符、首个非零后 4 位有效位，用 `test/domain/exchange_rate_display_test.dart` 验证；确认既有 `Money.formatConversionRate` 行为未被改变（`test/domain/money_test.dart` 仍通过）

## 3. 领域层：20 个官方源解析与合并

- [ ] 3.1 定义数据源抽象（源标识、显示名、参考链接、基准币、请求列表、解析函数、更新时间格式与时区），并实现合并规则（按请求顺序合并、后写覆盖先写、最终基准币与元数据取最后一次响应、基准币置 1），用 `test/domain/exchange_rate_source_merge_test.dart` 验证
- [ ] 3.2 实现内置币种白名单过滤与跳过非正数、无法解析汇率的规则，用同一测试文件验证整篇解析失败时整体失败且不产生部分结果
- [ ] 3.7 实现「源基准币 → CNY」的落库前换算（`rate_src[X] ÷ rate_src[CNY]`）与源缺 CNY 时整体失败并保留原汇率，用 `test/domain/exchange_rate_source_merge_test.dart` 验证两种情形
- [ ] 3.3 实现 JSON 类源解析（阿根廷、白俄罗斯、加拿大、格鲁吉亚、以色列、意大利、马来西亚、缅甸、乌克兰、乌兹别克斯坦），逐源用 `test/domain/exchange_rate_sources_json_test.dart` 以固定样例响应验证基准币、单位归一与更新时间
- [ ] 3.4 实现 XML/RSS/SDMX 类源解析（丹麦、ECB、哈萨克斯坦、挪威、波兰、罗马尼亚、俄罗斯、瑞士），逐源用 `test/domain/exchange_rate_sources_xml_test.dart` 以固定样例响应验证
- [ ] 3.5 实现特殊格式源解析：捷克（两次请求 + 管道分隔文本 + `14:30` 推导）、匈牙利（SOAP POST 响应内嵌 XML + 逗号小数 + `unit`）、白俄罗斯与以色列等的 `unit / rate` 方向，用 `test/domain/exchange_rate_sources_special_test.dart` 逐源验证
- [ ] 3.6 实现纯手工源（不发请求、只用手工覆盖值、最近覆盖时间作为更新时间），用 `test/domain/exchange_rate_source_manual_test.dart` 验证

## 4. 数据层：汇率仓储与写入

- [ ] 4.1 新增 `ExchangeRateRepository` 接口与 Drift 实现（读取全部币种的有效汇率与来源标记、按币种读取），用 `test/data/exchange_rate_repository_test.dart` 验证初始 158 行、未设、覆盖优先与回落
- [ ] 4.2 实现手工覆盖的新增、修改与删除（基准币拒绝；同一事务内把旧行标记 `deleted_at_ms` 并插入新行；删除不存在的生效覆盖返回未找到；写入经 `LedgerWriteQueue.run`，事务内不回调会再次排队的公开方法），用同一测试文件验证拒绝基准币、版本保留、失败回滚与并发写入顺序
- [ ] 4.6 实现当前生效覆盖的读取（`deleted_at_ms = 0`）与历史版本保留但不可见的读取边界，用 `test/data/exchange_rate_repository_test.dart` 验证历史行不参与有效汇率计算
- [ ] 4.3 实现抓取结果的整体替换写入（保留手工覆盖列、记录数据源与抓取时间），用同一测试文件验证覆盖不被抓取结果冲掉
- [ ] 4.4 以常量 `kBaseCurrencyCode = 'CNY'` 固定基准币：覆盖与删除对 CNY 一律拒绝、覆盖表不预置 CNY 行、汇率表 CNY 行恒为 `1e8`，用同一测试文件验证三种情形
- [ ] 4.5 实现设置项读写（数据源、缓存过期、自动刷新、排序、代理、TLS 校验）并接入现有 `SettingsRepository`，用 `test/data/settings_repository_test.dart` 补充用例验证默认值与持久化

## 5. 平台层：抓取、缓存与刷新协调

- [ ] 5.1 实现汇率抓取客户端（`package:http` + `IOClient`，支持 `system` / `none` / URL 代理、10 秒超时、`skip_tls_verify` 默认关闭），用 `test/data/exchange_rate_fetcher_test.dart` 以本地替身服务验证超时、代理与证书校验开关
- [ ] 5.2 实现刷新协调：网络请求在写队列之外完成，结果再经 `LedgerWriteQueue` 写入；失败时保留原汇率与手工覆盖，用同一测试文件验证失败不写库且账本读写不受影响
- [ ] 5.3 实现缓存过期与自动刷新策略（默认不联网；开启后仅在打开汇率页时请求一次；`cache_expiration < 0` 时禁用缓存），用同一测试文件验证三种配置下的请求次数
- [ ] 5.4 确认抓取请求只包含数据源固定地址、不携带任何账本数据，用同一测试文件断言请求内容
- [ ] 5.5 实现刷新节流（同日或同小时复用缓存）、强制刷新「已是最新」判定、自动刷新静默与缓存过期自动清理，用 `test/data/exchange_rate_fetcher_test.dart` 验证四种情形下的请求次数与提示
- [ ] 5.6 实现「清除抓取到的汇率」（只清空 `exchange_rates` 的抓取值与抓取时间、保留手工覆盖版本与 CNY 行），用 `test/data/exchange_rate_repository_test.dart` 验证清除后的回落与覆盖保留

## 6. 界面：账户页入口与汇率页

- [ ] 6.1 在账户页新增汇率入口卡（照统计入口的 `Card + ListTile` 形态，稳定 Key `openExchangeRates`），用 `test/widget/accounts_page_test.dart` 验证入口可见且可进入
- [ ] 6.2 实现汇率页列表：全部内置币种、有效汇率或未设标记、手工覆盖标记、数据源与更新时间，用 `test/widget/exchange_rates_page_test.dart` 验证
- [ ] 6.3 实现展示基准与基准金额（默认 100）切换并按 `rate[展示基准] ÷ rate[目标]` 现算，确认切换不写库，用同一测试文件验证
- [ ] 6.4 实现搜索（无结果态与清除搜索）与排序（代码 / 名称 / 汇率），用同一测试文件验证
- [ ] 6.5 实现手工覆盖的新增、修改、删除与 CNY 行不可编辑，用同一测试文件验证成功、拒绝与回落
- [ ] 6.6 实现刷新按钮、失败提示与离线时继续显示已保存汇率，用同一测试文件验证成功、失败与离线三种路径
- [ ] 6.7 实现数据源原生语言名称、抓取时间与参考链接展示、删除覆盖后展示基准回落、清除抓取汇率入口，用 `test/widget/exchange_rates_page_test.dart` 验证
- [ ] 6.8 在 `docs/frontend-spec.md` 补汇率页与账户页入口的版面说明，并确认与实现一致

## 7. 界面：净资产折算视图

- [ ] 7.1 实现只读折算视图（展示基准选择、按当前余额折算合计、未设币种单列且不计入），用 `test/widget/net_worth_view_test.dart` 验证
- [ ] 7.2 实现固定说明文案（按当前汇率、仅供参考、非统计口径）并确认视图不写入任何账本数据，用同一测试文件验证进入视图前后余额与流水不变
- [ ] 7.3 确认统计视图口径与数值不受影响，用 `timeout 30s flutter test test/domain/statistics_rules_test.dart` 与 `timeout 30s flutter test test/data/statistics_repository_test.dart` 验证仍通过

## 8. 界面：转账表单的实收金额建议

- [ ] 8.1 在转账表单实现按汇率换算并截断的实收金额建议（实收为空时填入），用 `test/widget/transaction_form_rate_suggestion_test.dart` 验证
- [ ] 8.2 实现「仅在实收为空或仍等于上一次换算值时覆盖」与「缺汇率不动作」，用同一测试文件验证用户已改值被保留、缺汇率时保持手填
- [ ] 8.3 确认落库口径不变（两侧输入金额入库、偏离汇率不阻止保存、详情页只显示由两侧金额推导的比例），用 `timeout 30s flutter test test/data/transaction_repository_test.dart` 与同一 widget 测试文件验证
- [ ] 8.4 实现金额标签的基准币折算参考（非基准币账户显示、缺汇率不显示、不参与校验与落库），用 `test/widget/transaction_form_rate_suggestion_test.dart` 验证三种情形

## 9. 文档与不变量同步

- [ ] 9.1 更新 `docs/where-my-money-prd.md`：把「在线汇率」移出「核心功能稳定后再评估」，写明两条受控网络路径与请求内容边界
- [ ] 9.2 更新 `docs/where-my-money-technical-architecture.md`：新增汇率分层、数据源解析、抓取与写队列的关系
- [ ] 9.3 更新 `docs/where-my-money-bookkeeping-edge-cases.md`：新增汇率相关 E 编号（未设汇率、过小汇率、覆盖与回落、刷新失败、建议不覆盖用户输入）
- [ ] 9.4 更新 `docs/invariants.md`：登记新增不变量（有效汇率优先级、基准行恒为 `1e8`、`rate_scaled` 为正且在范围内、换算截断、建议不覆盖用户值、纯手工源不发请求）并标注证据
- [ ] 9.5 同步本地 `AGENTS.md` 的「明确不做：在线汇率」与「网络仅用于版本与更新」表述，确认与新规格一致

## 10. 集成检查

- [ ] 10.1 运行 `timeout 30s flutter analyze` 确认无新增错误与告警
- [ ] 10.2 运行 `timeout 30s flutter test test/drift/app_database/migration_test.dart` 确认 v1→v7 全部升级路径通过
- [ ] 10.3 运行 `timeout 30s flutter test test/widget/statistics_page_test.dart` 确认统计页行为未变
- [ ] 10.4 走查汇率页 → 折算视图 → 跨币种转账建议的完整流程，确认未设汇率、覆盖回落与刷新失败三条路径的用户可见反馈符合规格

## Workflow follow-up

- 在项目评审要求满足后归档本变更，并用 `openspec validate` 复核归档结果。
