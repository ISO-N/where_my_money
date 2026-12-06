# 账本读取基准

这个目录不属于 `test/`：`flutter test`（包括 CI）只收集 `test/`，因此这里的计时不会拖慢或污染普通测试。需要对比优化前后时显式运行。

## 运行

```bash
timeout 30s flutter test benchmark/ledger_benchmark_test.dart \
  --dart-define=BENCH_ROWS=10000 --dart-define=BENCH_FILE=false
```

| 参数 | 含义 | 默认 |
| --- | --- | --- |
| `BENCH_ROWS` | 生成的流水行数 | `10000` |
| `BENCH_FILE` | `true` 用文件库（WAL + `synchronous=FULL`），`false` 用内存库 | `false` |

每次运行先在一个事务里用原始 SQL 播种：20 个账户、100 个分类、200 个标签，流水按固定 seed `20261204` 分布（含跨币种转账、带符号调整、30% 行带标签），播种后校验 `PRAGMA foreign_key_check` 与行数。

## 输出

一行，字段与 [性能报告](../docs/perf-report.md) 的表头对应：

```
BENCH rows=... file=... seed=... accounts=... findAccount=... overview=... page30=... refreshData=... hasAccounts=... refreshDataFast=...
```

- `seed`：播种耗时。
- `accounts`：`accounts.loadAccounts()`，包含每个账户余额。
- `findAccount`：单账户详情（账户 + 组 + 余额）。
- `overview`：账户页分组汇总。
- `page30`：流水首页 30 行（含标签与附件批量读取）。
- `refreshData`：改造前账本页一次刷新的三个读取。
- `hasAccounts`：空态存在性查询。
- `refreshDataFast`：改造后账本页一次刷新的三个读取。

每组预热一次后重复 5 次取中位数（`overview` 3 次）。数字与机器相关，比较时固定机器与 seed，至少重复三次。
