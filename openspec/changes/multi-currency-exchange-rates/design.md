# Design

## Context

现状与约束（动机见 `proposal.md`）：

- **已有的多币种底座**：`currencies(code, minor_digits)` + 内置 158 种币种资源；账户独立币种并被流水/模板引用即锁定；流水固化 `currency_code`，跨币种转账用 `destination_currency_code` + `destination_amount_minor` 双金额；`Money.formatConversionRate` 从两侧金额推导 `1 SRC ≈ x DST` 仅用于展示。
- **完全没有汇率**：无汇率表、无汇率列、无基准币、无折算视图；网络只服务「版本与更新」（`offline-ledger` 规格明文禁止其他网络请求）。
- **统计口径冻结**：`statistics` 规格「按币种分组且不折算」禁止任何汇率换算，AGENTS §9 禁止为统计加汇率、缓存表或第二套口径。
- **金额与写入约束**：金额一律 `int` 最小单位、汇总 `BigInt`，禁用 `double`；所有业务写入经 `LedgerWriteQueue` 单事务；schema 变更走七步流程并配 `test/drift` 相邻版本迁移测试。
- **参考项目形态**：单值表相对基准币（`user.default_currency`）、`1e8` 定点、手工覆盖表（版本化软删）、20 个官方源单值切换 + `user_custom`、前端 localStorage 缓存与过期设置、汇率页可换展示基准与基准金额、概览按当前汇率折算、**交易表不存汇率快照**。

## Goals / Non-Goals

**Goals:**

- 汇率数据可离线读取、可手工维护、可从 20 个官方源刷新，且语义与参考项目一致（单值表相对基准币、`1e8` 定点、反向靠相除、覆盖优先于抓取、删除覆盖回落）。
- 汇率只影响三处：转账表单的实收金额**建议**、汇率页展示、净资产折算**只读**视图。
- 网络边界可控：默认不联网；只有汇率页手动刷新或用户显式开启自动刷新时才请求；请求只含数据源固定 URL。
- 新增结构限于「新增表 + `app_settings` 新列」，`transactions` 不变。

**Non-Goals:**

- 交易汇率快照与基于快照的历史折算（参考项目同样不做快照）。
- 手工覆盖历史版本的查看与恢复界面（历史行只保留数据）。
- 统计折算、统计 SQL 或统计口径的任何改动。
- 多源并发抓取或按币种自动选源（参考项目为单值 `data_source`）。
- 导入导出、备份同步、服务端。

## Decisions

### 1. 基准币（枢轴）+ 158 行单值表，反向汇率靠相除

```
  抓取层（当前值，迁移时预置 158 行）
    exchange_rates(currency PK -> currencies.code)
      rate_scaled   NULL = 该源未提供该币种
      source        数据源标识
      fetched_at_ms 抓取时间

  手工覆盖层（版本化软删，对齐参考项目 user_custom_exchange_rate）
    exchange_rate_overrides(currency, deleted_at_ms) PK
      rate_scaled        放大 1e8，含义「1 基准币 = rate × 该币种」
      created_at_ms / updated_at_ms
      deleted_at_ms = 0  表示当前生效；> 0 表示已被取代或删除的历史版本
      部分唯一索引：同一 currency 至多一行 deleted_at_ms = 0

  语义：1 基准币 = rate × 该币种        基准币不可覆盖、不可删除（恒为 1e8）
  任意币种对：rate[目标] / rate[源]      不存反向行、不存币种对
  有效汇率：当前覆盖 ?? 抓取值 ?? 未设（NULL，绝不当 1）
```

- **为什么不用币种对表**：币种对最多 158×157 行，缺路径时无法折算合计，且与参考项目的单值表、`1e8` 定点、反向推导全部不一致。
- **为什么拆成「抓取表 + 版本化覆盖表」**：抓取值是「某次刷新的快照」，每次刷新整体替换，不需要历史；手工覆盖是用户逐次维护的值，参考项目用 `(currency, deleted_unix_time)` 复合主键做版本化软删——改一次就把旧行标记删除时间并插入新行，历史全部保留。我们照此实现（去掉 `uid`，用 `deleted_at_ms`），「删除覆盖回落抓取值」= 把当前行标记删除时间；「当前生效覆盖」= `deleted_at_ms = 0` 的那一行。
- **历史版本的用途与边界**：历史行只保留数据，不参与任何换算或合计；本次不提供历史查看与恢复界面（参考项目也没有该界面），为将来的审计与恢复留数据。
- **基准币固定为 CNY**：作为应用常量 `kBaseCurrencyCode = 'CNY'`，**不提供设定或更改入口**，`app_settings` 也不新增该列。汇率表与覆盖表的语义恒为「1 CNY = rate × 该币种」；CNY 行恒为 `1e8`，不写入覆盖表（覆盖与删除都被拒绝）。参考项目让用户自选默认币种且可改，但改完不迁移已有汇率，会导致自定义汇率整体不可用（读表时找不到新基准行当分母）；固定 CNY 从根上消除该问题，同时让 `1e-8` 精度下限在现实中无法被触发（最强目标币约 `1 CNY ≈ 0.043 KWD`，`rate_scaled ≈ 4.3e6`）。
- **展示基准与存储枢轴分离**：汇率页与折算视图各自持有「展示基准 + 基准金额（默认 100）」，按 `rate[展示基准] / rate[目标]` 现算，不写库——对齐参考项目 `ExchangeRatesPageBase.setAsBaseline`。

### 2. `1e8` 定点 + BigInt 整数换算，舍入分两档

- 汇率一律 `int`（`rate_scaled`，放大 `1e8`），与参考项目 `UserCustomExchangeRateFactorInDatabase` 一致；换算全程 `BigInt`：`amount_minor × rate_scaled[目标] ÷ rate_scaled[源]`，再按两侧 `minorDigits` 修正 10 的幂。**不引入 `double`**（参考项目在 Go 侧用 `float64`、前端用 BigDecimal，我们统一为整数运算）。
- **落值用截断（truncate）**：转账建议值与折算合计按目标币种小数位截断，对齐参考项目 `setTransactionSuitableDestinationAmount` 的 `truncate()` + `getAmountWithDecimalNumberCount`。
- **展示比例沿用现有 half-up**：详情页与表单的 `1 SRC ≈ x DST` 继续用 `Money.formatConversionRate`（4 位、half-up），不因本次改动改变既有展示。
- **精度边界**：`rate_scaled` 必须为正且不超过 int64；`rate < 1e-8` 时定点后只剩个位数，录入与抓取都要拒绝或提示（参考项目没有该校验）。录入采用**比例式**（基准金额 : 目标金额，默认 1:1），与参考项目 `UpdateDialog` 一致，可规避极小值输入。
- **上限**：`amount_minor ≤ 1e15`、`rate_scaled` 可达 `1e14` 量级，乘积约 `1e29`，必须 `BigInt`。

### 3. 20 个官方源 + 手工源，单值切换

`app_settings.exchange_rate_source` 取以下之一（与参考项目 `data_source` 一一对应）：

| 源 | 基准 | 请求 | 格式 | 单位归一 | 更新时间推导 |
| --- | --- | --- | --- | --- | --- |
| `central_bank_of_argentina` | ARS | GET | JSON | `unit / tipoCotizacion`，unit 从 `descripcion` 的「每 N 单位」正则解析 | `fecha` + `America/Buenos_Aires` |
| `national_bank_of_belarus` | BYN | GET | JSON | `Cur_Scale / Cur_OfficialRate` | `Date` + `Europe/Minsk` |
| `bank_of_canada` | CAD | GET | JSON | 序列名 `FX<CCY>CAD` 取 `v`，`1 / v` | 取最新 `d` + `America/Toronto` |
| `czech_national_bank` | CZK | GET ×2（月度其他币种 + 每日） | 管道分隔文本 | `Rate / Amount` | 首行日期 + `14:30` `Europe/Prague` |
| `danmarks_national_bank` | 响应 `refcur` | GET | XML | 直接用 `rate` | `id` + `Europe/Copenhagen` |
| `euro_central_bank` | EUR | GET | XML | 直接用 `rate` | `time` + `15` `Europe/Berlin` |
| `national_bank_of_georgia` | GEL | GET | JSON | `quantity / rate` | `date`（含 Z） |
| `central_bank_of_hungary` | HUF | **POST SOAP**（`http://www.mnb.hu/arfolyamok.aspx`） | XML 套 XML 字符串 | `unit / rate`，小数分隔符为逗号 | `date` + `11` `Europe/Budapest` |
| `bank_of_israel` | ILS | GET | XML | `Unit / CurrentExchangeRate` | `LastUpdate`（7 位小数秒） |
| `bank_of_italy` | EUR | GET | JSON | 直接用 `eurRate` | `referenceDate` + `Europe/Rome` |
| `national_bank_of_kazakhstan` | KZT | GET | RSS XML | `quant / description` | `pubDate` + `Asia/Almaty` |
| `central_bank_of_malaysia` | MYR | GET | JSON | `unit / middle_rate` | `meta.last_updated` + `Asia/Kuala_Lumpur` |
| `central_bank_of_myanmar` | MMK | GET | JSON map | 直接用 `rates` | `timestamp` |
| `norges_bank` | NOK | GET | SDMX XML | 仅取 `QUOTE_CUR == NOK` 的序列，按 `UNIT_MULT` 指数换算 | `TIME_PERIOD` + `16` `Europe/Oslo` |
| `national_bank_of_poland` | PLN | GET ×2（表 B + 表 A） | XML | 直接用 `Mid` | `EffectiveDate` + `Europe/Warsaw` |
| `national_bank_of_romania` | 响应 `OrigCurrency` | GET | XML | `multiplier / rate` | `PublishingDate` + `13` `Europe/Bucharest` |
| `bank_of_russia` | RUB | GET | XML | 直接用 `VunitRate` | `Date` + `Europe/Moscow` |
| `swiss_national_bank` | CHF | GET | RSS XML | 仅取 `baseCurrency == CHF` 且 `observation.unit == CHF`，按 `unit` 与 `unit_mult` 换算，每币种取最新 `period` | `pubDate`（RFC1123 带时区） |
| `national_bank_of_ukraine` | UAH | GET | JSON | `Units / Amount` | `StartDate` + `Europe/Kiev` |
| `central_bank_of_uzbekistan` | UZS | GET | JSON | `Nominal / Rate` | `Date` + `Asia/Samarkand` |
| `user_custom` | 基准币 | 无 | — | — | 最近一次覆盖时间 |

- **解析器是纯函数**（`lib/domain/`）：输入原始字节 + 源定义，输出「基准币 + 每币种 rate 文本 + 更新时间 + 数据源名 + 参考链接」，不触网、不触库，便于逐源单测。
- **合并规则照抄参考项目**：按请求顺序合并到一张 map（同币种后写覆盖先写），最终基准币取**最后一个**响应的基准币并置 `1`，`dataSource` / `referenceUrl` / `updateTime` 取最后一个响应。
- **源基准币 → CNY 的换算（落库前）**：解析结果以**源自身的基准币** `B_src` 表示，落库前按 `rate_CNY[X] = rate_src[X] ÷ rate_src[CNY]` 换算，使 `exchange_rates` 始终是「1 CNY = rate × 该币种」。若源未提供 CNY 的汇率，本次刷新**整体失败**并提示「所选数据源未提供 CNY 的汇率」，保留刷新前的全部汇率与手工覆盖——对齐参考项目 `There is no exchange rates data for your default currency` 的处理。不做「经其他币种桥接」的兜底：桥接会把抓取值与手工覆盖/旧抓取值混合，来源语义变复杂，等确实遇到缺 CNY 的源再评估。
- **过滤照抄**：只保留内置 158 币种白名单；跳过非正数或无法解析的汇率；整篇解析失败即该源失败（不部分写入）。
- **HTTP 栈**：`package:http` 已在本项目依赖中；用 `IOClient(HttpClient)` 以支持代理（`system` / `none` / URL，默认 `system`）、`badCertificateCallback`（`skip_tls_verify`，默认关）与超时（默认 10s，对齐参考项目）。XML/RSS/SDMX/SOAP 解析新增 `xml` 依赖；管道分隔文本手写解析。
- **不照抄的两处**：参考项目为马来西亚额外指定 TLS cipher suite（`TLS_RSA_WITH_AES_128_GCM_SHA256`），Dart 无法指定 cipher suite，改为依赖平台默认并在失败时明确报错；参考项目的服务端代理/TLS 配置在移动端改为应用内设置项。
- **精度守卫在固定 CNY 基准下不会触发**：现实中最强的目标币约为 `1 CNY ≈ 0.043 KWD`，`rate_scaled ≈ 4.3e6`，距 `1e-8` 下限有八个数量级；最弱的目标币约为 `1 CNY ≈ 5,900 IRR`，`rate_scaled ≈ 5.9e11`，仍在 `int64` 内。因此 `< 1e-8` 的拒绝规则只是手工录入的安全网，数据源汇率不会触及。

### 4. 缓存、刷新与网络边界

- 抓取结果写入 `exchange_rates`（整源替换：清空旧抓取值后写入本次结果），经 `LedgerWriteQueue`；**网络请求在队列外完成**，拿到结果后再入队写库。手工覆盖表不受抓取影响。
- `exchange_rate_cache_expiration`：`0` = 启用且不过期（默认，对齐参考项目前端默认值），`< 0` = 禁用缓存（每次进页面都刷新）。
- `auto_update_exchange_rates`：**默认关闭**；开启后仅在打开汇率页时刷新一次，不做后台轮询（对齐参考项目「打开应用时请求一次」但收紧触发点，以满足离线边界）。
- 请求只包含数据源固定 URL；不携带账本、账户、分类、标签、草稿、媒体任何内容；失败只影响汇率页与折算视图，账本读写不变；离线时使用缓存。
- `user_custom` 源完全不发网络请求，只用手工覆盖值。
- **刷新节流**（对齐参考项目 `getLatestExchangeRates`）：非强制刷新时，若缓存的抓取时间与当前时刻同一日或同一小时则直接复用缓存；强制刷新时若数据与缓存一致则提示「汇率数据已是最新」而不重写。
- **自动刷新静默**（对齐参考项目 `silent` / `ignoreError`）：自动刷新失败不弹错误、不打断当前页面；只有用户手动刷新失败才提示原因。
- **缓存可见与清理**（对齐参考项目 `getExchangeRatesCacheSize` / `resetLatestExchangeRates` / `removeExpiredExchangeRates`）：汇率页显示抓取时间与数据源；提供「清除抓取到的汇率」入口，只清空 `exchange_rates` 的抓取值与抓取时间、保留全部手工覆盖版本与基准币；`cache_expiration > 0` 且已超期时自动清理。

### 5. 转账表单的实收金额建议

对齐参考项目 `setTransactionSuitableDestinationAmount`，只改「建议」不改口径：

1. 两侧币种不同且两侧都有有效汇率时，用 `rate[目标] / rate[源]` 换算源金额，按目标币种小数位**截断**。
2. 仅当「实收为空」或「实收仍等于按**上一次**源金额换算出的值」时覆盖；用户手改过的实收不被冲掉。
3. 源金额变化或两侧账户变化时重新评估；缺任一侧汇率时不动作，保持手填。
4. 落库仍是两侧输入金额；偏离汇率**不**构成校验错误；同币种转账行为不变。

**金额标签的基准币折算参考**（对齐参考项目 `sourceAmountTitle`）：当所选账户币种不是基准币且存在有效汇率时，金额标签旁显示按当前汇率折算到基准币的参考金额。该值只作参考，不参与金额校验、落库与余额计算；缺汇率时不显示，也不因此阻止保存。

### 6. 汇率页与净资产折算视图

- **入口**：账户页第二张卡（照 `_buildStatisticsEntry` 的 `Card + ListTile`，稳定 Key `openExchangeRates`）。
- **汇率页**：展示基准选择器 + 基准金额（默认 100）；158 行按内置币种列出，每行显示有效汇率或「未设」、手工覆盖标记；`rate[展示基准] / rate[目标]` 现算，方向自适应（`x : 1` 或 `1 : x`，对齐 `getAdaptiveDisplayAmountRate`）；小汇率展示至少 6 字符且首个非零后保留 4 位有效位（对齐 `formatExchangeRateAmount`）；支持搜索（复用 `SearchablePickerScaffold` 的无结果态与清除搜索）与排序（代码 / 名称 / 汇率）；显示数据源名、参考链接与更新时间；刷新按钮与失败提示；基准币行不可编辑。
- **数据源名称**：采用各源官方原生语言名称（如「Нацыянальны банк Рэспублiкi Беларусь」「မြန်မာနိုင်ငံတော်ဗဟိုဘဏ်」），与参考项目常量一致；纯手工源显示为「手工维护」。
- **删除覆盖后的展示基准回落**：删除某币种的手工覆盖时，若它正是当前展示基准，展示基准回落到基准币（对齐参考项目 `remove()`）。
- **缓存信息与清理入口**：显示抓取时间与数据源；提供「清除抓取到的汇率」，只清空抓取值、保留手工覆盖（含其历史版本）与基准币。
- **净资产折算视图**：只读；基准临时选（默认基准币）；按各账户**当前**余额折算并合计；未设汇率的币种单独列出且不计入合计；固定文案「按当前汇率折算，仅供参考，非统计口径」；不写任何表、不改统计 SQL 与口径。

### 7. 不做快照的取舍

参考项目不存快照（矩阵 §7.2 点名其历史折算会随汇率漂移）。本项目统计不折算，因此现有口径不存在漂移；新增的折算视图只折算**当前余额**、不折算历史期间，并在文案中固定说明。详情页继续显示由两侧金额推导的实际换算比例，不显示「当时参考汇率」。`transactions` 不加列，schema 迁移面最小。

### 8. 写入路径与不变量

- 覆盖与抓取结果写入均经 `LedgerWriteQueue.run`，一次操作一个事务；事务内辅助类不回调会再次排队的公开方法。覆盖的新增、修改、删除在同一事务内完成「旧行标记删除时间 + 插入新行」，删除不存在的当前覆盖返回未找到。
- 新增不变量（登记到 `docs/invariants.md`）：有效汇率 = 当前覆盖 ?? 抓取值 ?? 未设；同一币种至多一行 `deleted_at_ms = 0` 的覆盖（部分唯一索引构造性保证）；基准币不可覆盖/删除且恒为 `1e8`；`rate_scaled` 为正且在 int64 内；历史覆盖行不参与任何换算或合计；换算结果按目标币种截断；建议不覆盖用户已修改的实收；`user_custom` 源不发起网络请求。

### 9. 与参考项目的差异清单

为便于后续审计，把所有**有意偏离**参考项目的地方集中登记：

| 参考项目行为 | 本设计 | 原因 |
| --- | --- | --- |
| 默认币种由用户自选且可改，改时不迁移已有自定义汇率 | 基准币固定为 CNY，不提供设定或更改入口 | 参考项目改完后读表找不到新基准行当分母，自定义汇率整体失效；固定 CNY 同时让 `1e-8` 精度下限无法被触发 |
| 自动刷新默认开启、打开应用即触发 | 默认关闭、仅打开汇率页时请求一次 | 离线边界与 `offline-ledger` 规格 |
| 基准行懒创建；读表缺基准行则整表作废 | 迁移时预置 158 行，基准行恒为 `1e8` | 从根上消除「换基准即失效」 |
| 自定义汇率存「用户汇率 × 基准行 rate」 | 直接存相对基准币的 rate | 基准行恒为 `1e8` 时两者等价，读取更简单 |
| 自定义汇率历史提供查看与恢复界面 | 历史行只保留数据、不提供界面 | 参考项目同样只保留数据；本次不做交易快照 |
| 汇率以十进制字符串传递，运算用 `float64` / BigDecimal | `1e8` 定点 + `BigInt` 整数运算 | AGENTS 禁 `double` 参与金额；代价是超过 8 位小数的汇率被截断 |
| 不拒绝过小汇率 | 拒绝 `< 1e-8` 并保持未设 | 定点无法表示，写入失真值比保持未设更危险 |
| 为马来西亚源指定 TLS cipher suite | 不指定，依赖平台默认握手 | Dart 无法指定 cipher suite；失败时明确报错并允许换源 |
| 折算分散在净资产趋势、日历热力图、Explorer 数据表、导入预览 | 只有一个只读折算视图 | 本项目没有这些页面；统计口径冻结 |
| 移动端独立「更新汇率」页、桌面对话框 | 单一页面内编辑 | 本项目只有 Android 一种布局 |
| `DeleteAllCustomExchangeRates`、关于页展示数据源、MCP `query_latest_exchange_rates`、汇率设置云同步 | 不做 | 本项目没有「清空全部数据」入口、没有关于页、没有服务端与云同步 |

## Risks / Trade-offs

- **1e8 精度下限**（`rate < 1e-8` 时定点后只剩个位数，弱币种做基准时严重失真）→ 录入用比例式、校验拒绝过小值并在 UI 说明；抓取到的过小值同样拒绝并保留「未设」。
- **20 个源格式脆弱**（上游改格式、限流、停服）→ 每源独立解析器 + 逐源单测 + 失败仅影响该源 + 本地缓存兜底 + 手工覆盖始终可用。
- **单位归一方向易错**（`unit / rate` 与 `1 / rate` 混用）→ 每源在实现时与参考项目公式逐条对齐并写单测。
- **马来西亚源需要特定 TLS cipher suite** → Dart 无法指定；依赖平台默认握手，失败时明确报错并允许改用其他源。
- **`skip_tls_verify` 是安全降级** → 默认关闭，开启时在设置项给出明确警示。
- **网络边界放宽的隐私与规格风险** → 请求只含固定 URL；`offline-ledger` 规格以 MODIFIED 明确两条受控路径；默认不自动联网；抓取失败不影响账本。
- **无快照导致折算视图数值随汇率变化** → 视图只折算当前余额、固定文案说明、不做历史期间折算。
- **截断与用户预期（四舍五入）不一致** → 建议值旁标明「按汇率换算并截断」，用户可继续修改；落库口径不变。
- **158 行中大量「未设」** → 明确标记与折算排除规则，避免静默当 1。
- **schema v7 迁移** → 只新增表与设置列、不改 `transactions`，无历史数据回填；仍按七步流程与相邻版本迁移测试提交。

## Migration Plan

1. `tables.dart` 新增 `exchange_rates`（`currency` 外键引用 `currencies.code`，`rate_scaled` / `source` / `fetched_at_ms`）与 `exchange_rate_overrides`（主键 `(currency, deleted_at_ms)`，`rate_scaled` / `created_at_ms` / `updated_at_ms`，并建部分唯一索引保证同一币种至多一行 `deleted_at_ms = 0`；覆盖表不预置 CNY 行），`app_settings` 新增 `exchange_rate_source`（默认 `euro_central_bank`）、`exchange_rate_cache_expiration`（默认 `0`）、`auto_update_exchange_rates`（默认 `false`）、`exchange_rate_sort`（默认按代码）、`exchange_rate_proxy`（默认 `system`）、`exchange_rate_skip_tls_verify`（默认 `false`）。
2. `schemaVersion` 升至 7，重新生成 `.g.dart` 与 `drift_schemas` 快照，在 `onUpgrade` 中于单事务内建两张表与部分唯一索引、为全部 158 个内置币种预置 `exchange_rates` 行（汇率列全 NULL）、覆盖表初始为空、补设置默认值，提交前 `PRAGMA foreign_key_check`。
3. 增加 v6→v7 迁移测试与 `test/support/v6_fixture.dart`；既有流水、账户、分类、标签、模板、计划、附件、草稿与对账状态不变。
4. 无降级路径：旧版本应用打开 v7 账本会按既有「版本过高」流程提示升级应用。

## Open Questions

- 汇率页在 expanded 布局下是否与统计入口卡并排（不影响规格与任务拆分）。
- 是否为每个源在页面上提供「参考链接」外链跳转。
- 抓取失败时是否记住「上一次成功的源」并提示切换（当前设计仅提示失败，不自动切换）。
