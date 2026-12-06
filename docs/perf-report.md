# 性能基准与改造报告

本文记录一次只读路径优化的基线、改动与实测结果。所有数字都能用文末命令复跑；报告只承诺实测值，不承诺跨机器恒定倍率。

## 1. 环境与方法

| 项 | 值 |
| --- | --- |
| 工具链 | Flutter 3.50.1 / Dart 3.14.0，Linux 开发机 |
| 数据库 | `sqlite3` 3.9（native assets），内存库与文件库两组；文件库使用 WAL + `synchronous=FULL`，与生产一致 |
| 数据集 | 20 个账户、100 个分类、200 个标签；流水 1k / 10k / 100k 行，含收入、支出、同币种与跨币种转账、带符号调整，30% 行带 1–2 个标签；固定 seed `20261204` |
| 采样 | 每组先预热一次，再重复 5 次取中位数（overview 3 次）；同一进程内顺序采样 |
| 用例 | `benchmark/ledger_benchmark_test.dart` |

性能断言没有进 CI：只在 `test/data/query_plan_test.dart` 一类结构性用例里保证命中索引与结果行数，墙钟数字由本报告记录，避免机器抖动导致红灯。

## 2. 改动

| 编号 | 改动 | 位置 |
| --- | --- | --- |
| S1 | 账本页刷新不再读取全部账户余额；空态改为 `EXISTS(SELECT 1 FROM accounts)` | `lib/ui/features/ledger/view_models/ledger_view_model.dart`、`lib/data/repositories/drift_account_repository.dart` |
| S2 | 余额读取改为单条精确分组聚合；用 2^31 高低位拆分规避 SQLite 64 位溢出，Dart 侧还原 `BigInt` | `lib/data/repositories/account_balance_reader.dart` |
| S3 | 批量/日历读取账户时不再逐账户查组，改为每 chunk 一次 join | `lib/data/repositories/transaction_write_store.dart` |
| S4 | 写入队列增加“嵌套排队”快速失败守卫，死锁变成可解释错误 | `lib/data/database/ledger_write_queue.dart` |

S2 删除的两套旧实现：`DriftAccountRepository` 的行展开求和、`TransactionWriteStore.accountBalance` 的全账户扫描。两者对同一账本必须给出相同结果，现由 `test/properties/balance_properties_test.dart` 与既有“超过 64 位范围”用例共同守护。

## 3. 结果

单位 ms，中位数。`refresh` 是账本页一次刷新的三个读取（账户/空态、标签、首页流水）；`refreshFast` 是改造后的同一条路径。

### 内存库

| 流水行数 | accounts 基线 → 现在 | findAccount 基线 → 现在 | refresh 基线 → 现在 | refreshFast | hasAccounts |
| --- | --- | --- | --- | --- | --- |
| 1,000 | 2.64 → 1.53 | 0.62 → 0.63 | 3.51 → 1.47 | 1.47 | 0.12 |
| 10,000 | 5.69 → 3.73 | 1.34 → 0.46 | 6.60 → 1.26 | 1.26 | 0.07 |
| 100,000 | 78.52 → 50.45 | 8.66 → 2.81 | 79.19 → 1.19 | 1.19 | 0.06 |

### 文件库（WAL，`synchronous=FULL`）

| 流水行数 | accounts | findAccount | refresh | refreshFast |
| --- | --- | --- | --- | --- |
| 10,000 基线 | 5.65 | 1.27 | 6.94 | — |
| 10,000 现在 | 3.94 | 0.48 | 1.39 | 1.39 |

### 读法

- **账本页刷新在 100k 行时 79.19ms → 1.19ms（约 66x）**；其中被删掉的余额读取本身从约 78ms 降到 0.06ms（约 1300x）。这是本次最大的收益，也是“100x”唯一成立的精确说法。
- 10k 行时刷新 6.60ms → 1.26ms（约 5x）；1k 行时 3.51ms → 1.47ms（约 2.4x）。绝对延迟已经很低，倍率随账本变小而收窄。
- `loadAccounts()`（账户页需要余额）只提升约 1.5x：SQL 仍要扫一遍全表，收益来自不再把 12.5 万行物化到 Dart 并逐行做 `BigInt` 加法。`findAccount()` 因为只扫一个账户，提升约 3x。
- 1k 行时个别用例（如 `page30`）出现 ±1ms 抖动，属于进程内噪声，不代表回归。

## 4. 为什么没有全局 100x

| 限制 | 原因 |
| --- | --- |
| 写入 | 每次提交都 `synchronous=FULL` fsync；单笔写入的下限由存储介质决定。要 100x 只能牺牲掉电持久性，需产品单独决策，本次不动 |
| 账户页余额 | 不物化余额就必须扫 `transactions`；100k 行约 50ms。下一步只能加 schema v7 的余额缓存列，属于另一项带迁移风险的变更，本次不做 |
| 列表渲染 | 一页 30 行加标签/附件批量查询已接近 1ms，剩余成本在 Flutter 构建与栅格化，受帧预算约束 |
| 首帧 | 数据库在后台 isolate 打开、时区库初始化，属于固定启动成本 |

## 5. 复跑

```bash
timeout 30s flutter test benchmark/ledger_benchmark_test.dart \
  --dart-define=BENCH_ROWS=100000 --dart-define=BENCH_FILE=false
timeout 30s flutter test benchmark/ledger_benchmark_test.dart \
  --dart-define=BENCH_ROWS=10000 --dart-define=BENCH_FILE=true
```

输出一行 `BENCH ...`，字段与本报告的表头一一对应。比较时请使用同一台机器、同一 seed，并至少重复三次观察波动。

## 6. 代码缩减：目标、实测与停止点

本次没有为凑数字删除代码，这里记录真实账本。

### 6.1 实测

| 口径 | 数值 |
| --- | --- |
| 手写 lib（不含 `.g.dart` / `.steps.dart` / 生成资源） | 39,842 行，其中 `lib/ui` 20,003、`lib/domain` 7,183、`lib/data` 手写 11,973、`lib/app` 671 |
| 手写测试 | 约 33,100 行（另有约 31,500 行生成 schema） |
| 8 行块重复率 | lib 2.8%（约 957 行）、测试 9.2%（约 3,105 行） |
| 零引用的 lib 文件 | 0（导入图完整） |
| 生成代码 | `app_database.g.dart` 21,718、`app_database.steps.dart` 3,631、测试 schema 约 31,500 |

结论：**“删一半”等于删掉整个 `lib/ui`（20,003 行）或全部手写 data+domain（19,156 行）**，与“什么都别弄坏”直接冲突。没有可整文件删除的死代码，重复也集中在测试夹具与表单页局部，不在可安全删除的规模上。

### 6.2 本次实际变化

- 删除：两套余额实现（行展开求和 ~30 行、单账户扫描 ~24 行）约 70 行；另删除 19 个全仓零引用的公开成员（含未被任何页面调用的视图模型方法、模型便捷判断、附件路径读取等）约 160 行。
- 新增：精确分组聚合读取器 130 行、`hasAccounts` 10 行、队列守卫 17 行、属性/证明/基准与文档。
- 生产代码实测：手写 lib 39,842 → 39,812 行，**净减 30 行**；与 800 行的缩减目标差距很大，未达成。

### 6.3 仍然可安全缩减的候选（未执行）

| 候选 | 预计 | 为什么没做 |
| --- | --- | --- |
| v1–v5 夹具合并为参数化构建器 | −1,100（测试） | 每个版本使用不同的生成表类，重写风险集中在迁移测试本身；本次预算优先给了性能与证明 |
| 计划/模板、账户/分类两组表单页共用段抽到 `lib/ui/core/` | −300–600（lib） | 需要逐页视觉与交互回归，本次没有真机/截图验证手段 |
| 被属性测试严格蕴含的例子用例 | −2,000–4,000（测试） | 每条删除都要有“被哪条属性蕴含”的证据；目前只有部分规则能给出，未达到可批量删除的门槛 |

按计划中的停止规则：宁可不删，也不为数字删测试或功能。
