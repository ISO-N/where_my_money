# 不变量登记、属性测试与反例日志

本文件回答三件事：我们修过的 bug 现在由哪个测试守着、代码里有哪些隐式不变量、这些不变量是被证明了还是找到了反例。规则编号对应 [记账边界规则](where-my-money-bookkeeping-edge-cases.md) 的 E01–E37。

## 0. 摘要

| 项 | 结果 |
| --- | --- |
| 修复过的 bug | 4 条 `fix` 提交（B1–B4）全部有测试；B5 是测试基建问题，豁免并记录原因 |
| 边界规则 | E01–E37 全部登记，见 §4；其中 19 条由属性/证明用例直接覆盖，其余由既有用例覆盖或属于无代码路径的产品组合规则 |
| 隐式不变量 | 登记 32 条（INV-1–INV-32），见 §3 |
| 证明 | schema 构造性保证、有限域穷举、随机属性 + 收缩、代数归纳证明草图；不声称机器验证的全称证明 |
| 反例 | 未发现产品 bug 反例；发现 2 处语义澄清（§5）和 4 处“仅靠代码、数据库不强制”的缺口（§6） |

## 1. “证明”在这里指什么

Dart 没有依赖类型或精化类型，仓库也没有 TLA+/Coq 工具链。因此不写“已形式化证明”这种无法兑现的话，只用三类可复跑的证据：

1. **构造性（SCHEMA）**：数据库 CHECK、UNIQUE、外键直接拒绝违规状态。证明方式是“违规写入会失败”，由迁移与约束用例覆盖。
2. **有限域穷举（EXHAUSTIVE）**：状态空间有限时逐项跑完，例如 2020–2040 的每一个月、每一个月末选项，或 v1–v5 每一条升级路径的索引集合。
3. **随机属性 + 收缩（PROPERTY）**：固定 seed 生成输入，失败时收缩并打印最小反例；seed 可复现。对于余额这类代数性质，另附归纳证明草图说明“为什么每一步都保持”。

超过上述范围的性质，一律在 §6 标为未证明，不冒充证明。

## 2. 修复过的 bug → 测试

| 编号 | 原始问题 | 现在由什么守住 |
| --- | --- | --- |
| B1 | v5→v6 迁移漏建 `scheduled_occurrences_nominal` 索引 | `test/proof/migration_index_exhaustive_test.dart`：v1–v5 每个真实 fixture 升级后，表与索引集合必须与全新建库完全一致 |
| B2 | 测试里写死 schema 版本，升级后断言过期 | 同一用例对每个来源版本断言 `PRAGMA user_version == AppDatabase.currentSchemaVersion`；`test/data/database_test.dart` 的未来版本替身继续跟随常量 |
| B3 | 删除计划后月历把历史也清空 | `test/properties/schedule_properties_test.dart`「deleting a plan keeps posted history and stops predictions」：已入账日保留，未入账预测为空 |
| B4 | 首次发布时把 `releases/latest` 的 404 当成失败 | `tool/release_guard.sh` + `tool/release_guard_test.sh`：空 latest 必须通过，同版本/旧版本/畸形版本必须失败；CI 改为调用该脚本 |
| B5 | 附件 widget 用例在真实异步区挂起 | 测试基建问题，不是产品行为；已由原提交修复。豁免属性化，原因记录在此 |

## 3. 不变量登记

状态图例：`SCHEMA` 数据库强制；`归纳` 有证明草图；`穷举` 有限域跑完；`属性` 随机用例；`既有` 只有既有例子用例；`缺口` 仅靠代码且未属性化。

| ID | 不变量（全称陈述） | 执行点 | 状态 | 证据 |
| --- | --- | --- | --- | --- |
| INV-1 | 转账 ⇔ 存在转入账户，且转出 ≠ 转入 | `transactions` CHECK | SCHEMA | 迁移约束用例、schema 快照 |
| INV-2 | 非调整金额 > 0；调整可正可负可零；调整无分类，其它必须有 | CHECK | SCHEMA | 同上 |
| INV-3 | 转入侧三字段同生同灭；同币种两侧金额相等 | CHECK | SCHEMA | 同上 |
| INV-4 | 金额绝对值 ≤ `kMaxMinorAmount`；`local_date` 形如 `YYYY-MM-DD`；偏移在 -720..840 | CHECK | SCHEMA | 同上 |
| INV-5 | 同一计划同一名义日至多一个期次 | UNIQUE 索引 | SCHEMA + 穷举 | 迁移索引集合；计划属性用例 |
| INV-6 | 草稿槽、标签/分类规范化名称唯一 | UNIQUE 索引 | SCHEMA | 迁移索引集合、标签用例 |
| INV-7 | 外键始终成立；被引用对象不能删除 | FK + `RESTRICT` | SCHEMA + 属性 | 每个属性用例后的 `foreign_key_check` |
| INV-8 | 账户余额 = 所有触及该账户流水的带符号增量之和（精确整数） | `BalanceRules` + 读取器 | 归纳 + 属性 + 穷举边界 | §3.1；`balance_properties`；`balance_model_exhaustive`；既有 10,000 × kMax 溢出用例 |
| INV-9 | 调整保存的差额 = 目标余额 − 该笔之前的余额；补录更早流水不改已存差额 | 调整入口 | 归纳 + 属性 + 穷举排序 | `balance_properties`「adjustment stores the difference…」；`balance_model_exhaustive` 的 `(occurred_at, id)` 全组合 |
| INV-10 | 转账两侧各记一次；编辑/删除先撤销旧效果再应用新效果 | 写入漏斗 | 属性 | `balance_properties` 每个操作后重算行和 |
| INV-11 | 新选/替换引用必须可用；已有隐藏引用可保留；被引用对象阻止删除 | 引用校验 | 属性 | `reference_properties`；`template_dependencies_test` |
| INV-12 | 单笔最多十个标签 | 校验 + 读写 | 属性（检查）+ 既有 | `ledger_invariants` 标签计数；标签用例 |
| INV-13 | 账户组/一级分类筛选展开子项；同时命中转账两端的只出现一次 | 筛选 SQL | 属性 | `filter_properties` 参考实现比对 |
| INV-14 | 游标分页无重复、无遗漏，顺序为 `(occurred_at, id)` 降序 | 分页 SQL | 属性 | `filter_properties`「cursor page sequence…」 |
| INV-15 | 对账区间左闭右开；期初 = 区间前余额；逐笔链式余额最终等于区间期末 | 对账预览 | 属性 | `reconciliation_properties`（含边界时刻专门行） |
| INV-16 | 同一名义日至多入账一笔；暂停跳过；删除保留已入账；回拨不重记 | 扫描/入账 | 属性 | `schedule_properties` 5 个用例 |
| INV-17 | 所有业务写入经同一队列；一次操作一个事务；队列不可重入 | 队列 + 漏斗 | 属性 + 快速失败 | `write_atomicity_properties`；`LedgerWriteQueue` 守卫 |
| INV-18 | 流水币种 = 转出账户币种；转入币种 = 转入账户币种 | 写入校验 | 属性（检查） | `ledger_invariants` 每笔校验；账户锁币种用例 |
| INV-19 | 被引用的媒体文件存在；替换提交前旧图仍可读；清理保留仍被引用的文件 | 媒体协调器 | 既有 | `media_*`、附件用例 |
| INV-20 | 金额解析/格式化互逆；精度与上限按币种 | `Money` | 属性 | `money_properties` |
| INV-21 | 名称键 = trim + NFC，大小写保留，幂等 | `normalizeLedgerName` | 属性 | `naming_properties` |
| INV-22 | 每个表单槽位至多一份草稿；保存/丢弃清除对应槽位 | 草稿 | SCHEMA + 既有 | `transaction_drafts_slot_key`；草稿用例 |
| INV-23 | `local_date` 等于 `occurred_at_ms + 保存偏移` 的本地日期 | 写入派生 | 属性（检查） | `ledger_invariants` 每笔校验 |
| INV-24 | 账户修订号只在有流水变更时递增，且每次写入至多一次 | 写入漏斗 | 属性 | `reference_properties`「revisions move by exactly one…」；批量失败/对账用例 |
| INV-25 | 有效汇率 = 当前手工覆盖 ?? 抓取值 ?? 未设；未设绝不按 1 参与换算或合计 | `ExchangeRateEntry` + 仓储 join | SCHEMA + 既有 | `exchange_rate_repository_test`（覆盖优先、删除回落、未设）；`exchange_rate_rules_test` |
| INV-26 | 同一币种至多一行生效覆盖（`deleted_at_ms = 0`）；基准币不出现在覆盖表 | 部分唯一索引 + CHECK | SCHEMA | `migration_test`「upgrades a real v7 ledger to v8…」重复插入用例；仓储删除用例 |
| INV-27 | 汇率表 CNY 行恒为 `1e8`，刷新与清除都不写来源与抓取时间 | CHECK + 写入漏斗 | SCHEMA | 迁移与仓储用例（刷新后 CNY 行、清除后 CNY 行） |
| INV-28 | `rate_scaled` 为正且不超过 int64；小于 `1e-8` 的汇率被拒绝并保持未设 | CHECK + 录入/抓取校验 | 有限域 + 既有 | `exchange_rate_conversion_test` 精度上下界；各数据源解析用例；约束由迁移用例覆盖 |
| INV-29 | 换算 = `BigInt` 精确乘除并按目标币种小数位截断，全程不用 `double` | `ExchangeRateRules` | 属性 + 既有 | `exchange_rate_conversion_test`（0/2/3 位小数、截断方向、极大金额）；`exchange_rate_display_test` |
| INV-30 | 实收建议只在为空或仍等于上一次换算值时填入；用户改过的值不被覆盖；缺汇率不动作 | 表单控制器 | 既有 | `transaction_form_rate_suggestion_test` 四个覆盖/不覆盖用例 |
| INV-31 | 纯手工源不发起任何网络请求；刷新请求只含数据源固定地址 | 用例分支 + 抓取客户端 | 既有 | `exchange_rate_fetcher_test`「the manual source never requests」「the request carries only the fixed source address」「a manual source never opens a connection」 |
| INV-32 | 刷新写库整体替换且经写队列；失败不改变任何汇率与手工覆盖 | 仓储 + 用例 | 既有 | `exchange_rate_repository_test`（整体替换、清除、写入顺序）；`exchange_rate_fetcher_test`（失败保留、账本仍可写） |

### 3.1 INV-8 的归纳证明草图

- 基态：无流水时余额为 0，行和为空和。
- 一步：写入漏斗对每一笔插入/更新/删除都调用一次 `applyWriteEffects`，被改动的账户恰好收到 `delta(after) − delta(before)`；`BalanceRules` 是符号的唯一来源，SQL 读取器只是把同一函数按位拆成两段求和。
- 归纳：设写入前余额 = 行和，写入后余额 = 旧余额 + Δ，而行和也恰好增加 Δ，故等式保持。
- 读取器无损：`delta = hi·2^31 + lo`，`hi`、`lo` 各自在 64 位内可安全求和（每账户百万行时上界约 2.1e15 / 4.7e11）；Dart 侧用 `BigInt` 还原。
- 机器检查：`balance_properties` 随机序列每步重算；既有用例以 10,000 行 × `kMaxMinorAmount` 越过 64 位边界。

## 4. E01–E32 覆盖表

| 规则 | 覆盖 | 证据 |
| --- | --- | --- |
| E01 零/负数 | 新增属性 | `money_properties` 符号与零值 |
| E02 精度/上限 | 新增属性 | `money_properties` 精度、上限边界 |
| E03 同账户转账/跨币种 | 新增属性 + SCHEMA | `balance_properties` 同币种与跨币种；INV-1/3 |
| E04 手续费单列 | 产品组合规则 | 无专门代码路径，由两条流水组成 |
| E05 信用卡/额度/账单日 | 既有用例 | 账户与账单日用例 |
| E06 退款/报销/录错 | 产品组合规则 | 无专门代码路径 |
| E07 币种变更与多币种余额 | 既有 + 新增检查 | 锁币种用例；INV-18 |
| E08 初始余额 | 既有用例 | 开户与起始调整用例 |
| E09 调整历史时点 | 新增属性 | `balance_properties` 预览与回填 |
| E10 补录/编辑/删除调整 | 新增属性 | 同上，差额保持断言 |
| E11 编辑/删除转账、同时命中两端 | 新增属性 | `balance_properties`；`filter_properties` 去重 |
| E12 批量整批成败 | 新增属性 | `write_atomicity_properties` |
| E13 重复提交/中断 | 新增属性 | 队列串行与非重入用例 |
| E14 时区与日期 | 新增检查 + 既有 | `ledger_invariants` INV-23；既有跨午夜/时区用例 |
| E15 对账半开区间 | 新增属性 | `reconciliation_properties` |
| E16 确认前另有写入 | 既有用例 | 对账过期与复核用例 |
| E17 已对账流水被改动 | 既有用例 | `reconciliation_write_effects_test` |
| E18 未对账计数 | 既有用例 | 对账用例 |
| E19 隐藏引用 | 新增属性 + 既有 | `reference_properties`；模板依赖用例 |
| E20 删除依赖对象 | 新增属性 + 既有 | `reference_properties`；分类/标签删除阻塞用例 |
| E21 分类预设/一级分类/批量标签 | 新增属性（规范化）+ 既有 | `naming_properties`；分类/标签用例 |
| E22 多标签筛选与去重 | 新增属性 | `filter_properties` any/all/none |
| E23 月末/闰日 | 新增穷举 | `schedule_dates_exhaustive` 2020–2040 × 全部月选项 |
| E24 每 N 天/夏令时 | 新增穷举 | 同上，含 DST 缺口的首个有效时刻 |
| E25 起止日期/补记 | 新增属性 | `schedule_properties` 日计划逐日 |
| E26 暂停/关闭/隐藏/删除 | 新增属性 | `schedule_properties` 暂停与删除 |
| E27 修改计划/引用不可用/写入失败 | 既有用例 | 计划失败与修正用例 |
| E28 重复触发/回拨/删流水 | 新增属性 | `schedule_properties` 幂等与回拨 |
| E29 模板与计划同日 | 既有用例 | 模板套用用例 |
| E30 草稿失效/恢复 | 既有用例 | 草稿用例；INV-22 |
| E31 附件上限/替换中断 | 既有用例 | 附件与媒体用例 |
| E32 进程终止 | 部分 | 事务回滚由 SQLite 保证；进程强杀只能设备验收脚本覆盖，无法在单测中证明 |

## 5. 反例日志

| # | 现象 | 结论 |
| --- | --- | --- |
| 1 | 对账预览的 `closingBalanceMinor` 不等于账户当前余额（差一笔落在区间右端点之后的流水） | **不是 bug**：期末余额指区间截止时的余额，不是账面余额。属性改为 `期初 + 区间内逐笔 = 期末`，并另断言账面余额 |
| 2 | 夏令时缺口 02:30 解析到 03:00 而不是 03:30 | **符合 E24**：“顺延到该时刻后的第一个有效时刻”。用例外为精确断言 |
| 3 | 其余随机属性（余额、筛选、游标、计划、对账）在固定 seed 下未发现反例 | 已记录的 seed：`20261206` |

## 6. 缺口与未证明项

1. **INV-18、INV-23 只有代码派生，数据库不强制**：直接 `INSERT` 可以写出币种不一致或 `local_date` 不一致的行。产品写入路径都会派生，但 schema 层没有 CHECK。若要把它们变成构造性保证，需要一次 schema v7（触发器或重建表）；本次不做。
2. **INV-19、INV-22** 仍依赖既有用例，未属性化；附件与草稿属于高成本场景，本次没有改写成随机属性。
3. **E32 进程强杀**只能由 `tool/*_acceptance.sh` 在真机验收，单测无法证明。
4. 余额读取器与 `BalanceRules` 的符号一致性由属性守护，但 SQL 字符串本身没有类型检查；这是设计上的重复，已在读取器注释中标注。

## 7. 运行方式

```bash
# 单个属性文件
timeout 30s flutter test test/properties/balance_properties_test.dart
# 更换 seed 复现
timeout 30s flutter test test/properties/filter_properties_test.dart \
  --dart-define=PROPERTY_SEED=20261206
# 有限域穷举
timeout 30s flutter test test/proof/balance_model_exhaustive_test.dart
timeout 30s flutter test test/proof/schedule_dates_exhaustive_test.dart
timeout 30s flutter test test/proof/migration_index_exhaustive_test.dart
# 发布守卫（不依赖 GitHub）
bash tool/release_guard_test.sh
```

失败时属性运行器会打印 seed、示例序号、收缩后的最小输入和原始输入；用同一个 seed 重跑即可复现。
