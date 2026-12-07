# Where My Money 数据模型与数据库设计

## 1. 存储方案

首期在 Android 应用私有目录使用一个 SQLite 数据库，承载单设备、单用户、单账本。数据库文件即账本的存储边界。数据库及其日志文件、票据、图标和草稿副本放在 `getNoBackupFilesDir()` 下的同一私有存储根目录，排除系统自动备份。应用只持久化由自身生成的相对路径。Flutter 数据层使用 Drift 访问 SQLite。 [产品需求文档](where-my-money-prd.md) · [技术选型](where-my-money-technical-architecture.md#2-技术选型) · [Android Auto Backup](https://developer.android.com/identity/data/autobackup)

所有业务写入经过同一写入队列，读取及校验需要与写入一致时在同一事务内完成。每个连接在事务外启用并检查 `foreign_keys`。数据库采用 WAL 模式，写连接使用 `synchronous=FULL`，设置有限的忙等待，提交成功后才向界面报告保存成功。 [SQLite 外键](https://www.sqlite.org/foreignkeys.html) · [SQLite PRAGMA](https://www.sqlite.org/pragma.html#pragma_synchronous)

### 1.1 字段约定

| 数据 | SQLite 表示 | 规则 |
| --- | --- | --- |
| 实体 ID | `INTEGER PRIMARY KEY AUTOINCREMENT` | 表中简写为 `id`。实体引用使用本地整数 ID，已提交的 ID 删除后不复用。关联表使用组合主键。 |
| 时间戳 | `INTEGER` | UTC Unix 毫秒。流水排序使用 `(occurred_at_ms, id)`，按发生时间和 ID 同向排序。 |
| 本地日期与时区 | `TEXT`、`INTEGER` | 日期使用固定宽度 `YYYY-MM-DD`。时区名称使用 IANA 标识，偏移使用分钟。时区计算使用随应用提供的离线规则。 |
| 布尔值与枚举 | `INTEGER`、`TEXT` | 布尔值以 `CHECK` 限定为 0 或 1。枚举保存稳定的代码值。 |
| 金额 | `INTEGER` | 采用币种最小单位。普通金额为正，余额调整用带符号差额。单个落库金额绝对值上限采用参考项目的 `999999999999999` 最小单位。解析时拒绝超出该币种精度的输入。 |
| 汇率 | `INTEGER` | 以 `1e8` 放大的定点整数保存，含义恒为「1 CNY = rate / 1e8 该币种」。`1e8` 是基准行本身，也是最小可表示汇率 `1e-8`。任意币种对由两行相除得出，不存反向汇率，也不存币种对。 |
| 可空与删除 | `NULL`、外键 | 字段默认必填，下文明确标为可空的字段例外。外键默认 `ON DELETE RESTRICT`。流水标签、流水附件、模板标签、草稿附件、计划规则值和计划期次在各自所属实体删除时级联清除。计划行本身软删除，计划期次的交易快照列刻意不建外键，历史或待处理快照不锁定账户、分类、标签，也不阻止其删除。 |

### 1.2 实体关系

```mermaid
erDiagram
    ACCOUNT_GROUPS o|--o{ ACCOUNTS : groups
    ACCOUNT_TYPES ||--o{ ACCOUNTS : categorizes
    CURRENCIES ||--o{ ACCOUNTS : denominates
    CURRENCIES ||--o{ EXCHANGE_RATES : rates
    CURRENCIES ||--o{ EXCHANGE_RATE_OVERRIDES : overrides
    ACCOUNTS ||--o| ACCOUNT_RECONCILIATIONS : reconciles
    ACCOUNTS ||--o{ TRANSACTIONS : source
    ACCOUNTS o|--o{ TRANSACTIONS : destination
    CATEGORIES o|--o{ CATEGORIES : groups
    CATEGORIES o|--o{ TRANSACTIONS : classifies
    TAG_GROUPS ||--o{ TAGS : groups
    TRANSACTIONS ||--o{ TRANSACTION_TAGS : has
    TAGS ||--o{ TRANSACTION_TAGS : labels
    ACCOUNTS ||--o{ TRANSACTION_TEMPLATES : source
    ACCOUNTS o|--o{ TRANSACTION_TEMPLATES : destination
    CATEGORIES ||--o{ TRANSACTION_TEMPLATES : classifies
    TRANSACTION_TEMPLATES ||--o{ TEMPLATE_TAGS : has
    TAGS ||--o{ TEMPLATE_TAGS : labels
    TRANSACTION_TEMPLATES o|--o| SCHEDULED_PLANS : configures
    SCHEDULED_PLANS ||--o{ SCHEDULED_OCCURRENCES : yields
    SCHEDULED_PLANS ||--o{ SCHEDULED_PLAN_RULE_VALUES : repeats
    SCHEDULED_OCCURRENCES o|--o| TRANSACTIONS : posts
    TRANSACTIONS ||--o{ TRANSACTION_ATTACHMENTS : has
    TRANSACTION_DRAFTS ||--o{ DRAFT_ATTACHMENTS : has
    MEDIA_FILES ||--o{ TRANSACTION_ATTACHMENTS : supplies
    MEDIA_FILES ||--o{ DRAFT_ATTACHMENTS : supplies
    MEDIA_FILES ||--o| CUSTOM_ICONS : supplies
    CUSTOM_ICONS o|--o{ ACCOUNTS : decorates
    CUSTOM_ICONS o|--o{ ACCOUNT_GROUPS : decorates
    CUSTOM_ICONS o|--o{ CATEGORIES : decorates
```

## 2. 账户、流水与对账

### 2.1 账户和币种

| 表 | 字段 | 约束和用途 |
| --- | --- | --- |
| `currencies` | `code TEXT PK`、`minor_digits INTEGER` | 由应用内置数据初始化。升级时保留已使用币种及其小数位，币种名称和符号由界面资源显示。 |
| `account_types` | `code TEXT PK`、`sort_order INTEGER` | 依次初始化 `cash`、`checking`、`credit_card`、`virtual`、`debt`、`receivable`、`investment`、`savings`、`certificate_of_deposit`。信用卡和债务为负债，其余为资产。类型排序持久化。 |
| `account_groups` | `id`、`name TEXT`、`sort_order INTEGER`、`hidden INTEGER DEFAULT 0`、图标字段 | 账户组处于一级。按子账户币种分别汇总余额。 |
| `accounts` | `id`、`group_id INTEGER NULL`、`type_code TEXT`、`currency_code TEXT`、`name TEXT`、`sort_order INTEGER`、`hidden INTEGER DEFAULT 0`、图标字段、`credit_limit_minor INTEGER NULL`、`statement_day INTEGER NULL`、`ledger_revision INTEGER DEFAULT 0` | 分别引用组、类型和币种。`group_id` 为空表示一级资金账户。信用额度为非负金额，账单日为 1–31，仅信用卡可填写。流水改变时递增版本，用于对账确认。 |
| `account_reconciliations` | `account_id INTEGER PK`、`confirmed_local_date TEXT`、`timezone_id TEXT`、`cutoff_at_ms INTEGER`、`confirmed_at_ms INTEGER`、`review_from_ms INTEGER NULL`、`state_revision INTEGER` | 账户最近一次确认的对账记录，主键引用账户并随账户删除级联清理。`cutoff_at_ms` 是确认日期结束后的第一个时刻，`review_from_ms` 是需重新核对的最早时刻，非空时必须严格早于截止时刻。`state_revision` 首次确认为 1，此后每次实际状态更新递增（须大于零），用于识别同一毫秒内的再次确认和设备时钟回拨。日期使用固定宽度文本，时区非空。没有记录表示从未对账，不写半空行或虚构日期。 |

资金账户一旦被流水引用即锁定币种。没有流水但被模板引用时，先调整模板再变更币种，避免旧金额被当成新币种。信用卡欠款为 `max(0, -余额)`，有额度时可用额度为 `额度 + 余额`。账单显示日期取账单日和当月天数中的较小值。

对账确认不修改 `accounts.ledger_revision`，因为确认不改变任何流水；旧预览由 `state_revision` 失效。复核起点变化只更新已有对账记录，不替从未对账的账户创建确认记录。

### 2.2 流水

| `transactions` 字段 | 类型 | 约束和用途 |
| --- | --- | --- |
| `id` | INTEGER | 主键。所有流水各占一行。 |
| `kind` | TEXT | `income`、`expense`、`transfer`、`adjustment`。 |
| `source_account_id`、`currency_code` | INTEGER、TEXT | 引用资金账户和币种。币种随流水固化，写入时须与资金账户一致。 |
| `amount_minor` | INTEGER | 普通流水及转账的源侧正金额。余额调整为已记下的差额，可正、负或零。 |
| `destination_account_id`、`destination_currency_code`、`destination_amount_minor` | INTEGER、TEXT、INTEGER，可空 | 仅转账填写，三项同时存在。目标账户与源账户不同，目标币种与目标账户一致。同币种两侧金额相等，跨币种两侧金额各自为正。 |
| `category_id` | INTEGER，可空 | 关联同类型分类。收入、支出、转账必填，余额调整为空。 |
| `occurred_at_ms`、`local_date`、`timezone_id`、`utc_offset_minutes` | INTEGER、TEXT、TEXT、INTEGER | 由同一业务时刻和用户所选时区生成。显示日期和日期筛选沿用已保存值。编辑交易时间时同时重算。 |
| `note` | TEXT | 默认空串，支持按备注查找。 |
| `is_opening_balance` | INTEGER | 默认 0，仅余额调整可置 1。标识建账时产生的起始调整。 |
| `schedule_occurrence_id` | INTEGER，可空 | 外键到计划期次，删除端限制。非空值由部分唯一索引 `transactions(schedule_occurrence_id) WHERE schedule_occurrence_id IS NOT NULL` 保证一个期次最多一笔流水。只有计划自动补记填写，手动套用模板或手工记账一律为空。删除该流水不影响期次状态，期次历史仍可读。 |
| `created_at_ms`、`updated_at_ms` | INTEGER | 创建与最后提交时间。 |

在数据库用 `CHECK` 约束类型、空值组合、金额范围及同币种等额。可空字段按交易类型显式校验 `IS NULL` 或 `IS NOT NULL`。金额校验要求 SQLite 实际存储类型为整数。账户币种、分类类型、隐藏状态与关联数量在写事务内按最新数据校验。历史流水可保留原有的隐藏账户、分类和标签，替换或新增引用须有效。打开账户组筛选时展开子账户。转账从任一账户可查，全量列表展示一次。跨币种换算比例从两侧金额及小数位计算。 [参考项目交易字段](../reference/ezbookkeeping/pkg/models/transaction.go#L127)

### 2.3 余额与写事务

流水是余额的计算依据。按账户币种汇总本账户流水的有符号变动。

| 流水类型 | 源账户变动 | 目标账户变动 |
| --- | --- | --- |
| 收入 | `+amount_minor` | — |
| 支出 | `-amount_minor` | — |
| 转账 | `-amount_minor` | `+destination_amount_minor` |
| 余额调整 | `amount_minor` | — |

账户列表显示已保存流水的账面余额。对账按指定截止时刻计算区间余额。账户余额和逐笔余额使用精确整数聚合，应用层累计使用 `BigInt`，避免多笔合法流水的合计超出 SQLite 有符号 64 位整数。资金账户按原币种汇总，账户组再按币种分组。

- **建账与调整**　初始余额非零时，账户和起始调整流水一并提交，流水日期取用户指定的起始日期，时间取开户时区当日的第一个有效时刻。普通调整按 `目标余额 − 调整记录之前的账面余额` 计算，使用同一个事务中的流水快照和稳定排序键。提交后将差额作为固定流水，修改其他字段或补录旧账时沿用已记差额。用户主动修改调整目标时，排除被编辑流水后按新时点重算差额。
- **批内调整排序**　批量新增把待提交项与相关账户已有流水合并成一条时间线，按 `(occurred_at_ms, id)` 升序处理已有流水、按 `(occurred_at_ms, 加入序号)` 升序处理新项，同一时刻已有流水全部排在新项之前。已有调整按其已存 `amount_minor` 直接累计，不因补录重算；新调整以 `目标余额 − 该时刻累计余额` 得到差额并计入后续累计。跨币种转账在同一事件对两侧分别按各自币种金额累计。差额为零仍保存为真实流水；超出单笔金额范围则定位该待提交项并阻止整批。实际插入按同一条归并顺序进行，AUTOINCREMENT 生成的新 ID 递增，因此保存后的 `(occurred_at_ms, id)` 顺序与预览一致，无需提前占号或写入虚拟 ID。
- **集中确认**　含调整的批次先在同一读事务内完成整批预检并返回全部调整的账户、时点、调整前余额、目标和差额。用户确认的是完整输入快照；提交进入写事务后重新读取账户、引用、币种和流水，重新预检并重算差额。确认携带输入版本、稳定待提交键及每笔调整的签名，任一不符则整批不写入并返回更新后的完整预览。批次内任意添加、修改或移除都会使旧确认失效；无关账本的写入只要不改变这些签名就不阻止保存。确认状态仅存在于当前会话，未新增批次表或持久化令牌。
- **固定差额搬移**　批量更换手动调整或起始调整的来源账户时，以原行 `amount_minor` 作为唯一固定差额，保留 ID、创建时间、发生时间、标签及 `is_opening_balance`，只替换 `source_account_id`，不按目标账户余额重算。目标账户可已有自己的起始调整，两者并存不合并。单笔 `saveAdjustment` 仍拒绝更换账户，该限制不适用于这条专用批量动作。
- **统一写入边界**　批量新增与六种历史动作（改分类、改来源账户、添加/移除/清空标签、删除）各自占用一次 `LedgerWriteQueue` 排队并开启一个写事务；事务内读取全部去重 ID 或全部待提交项的最新原行及标签，生成整批 before/after 后再写入。任一项预检失败则一项都不写，任何写入异常都向外传播并回滚整批，不在事务内吞掉异常。每个实际受影响的账户（旧来源、新来源、转账对侧）在本次提交递增一次 `ledger_revision`，完全无变化的项目既不更新 `updated_at_ms` 也不改修订号。仅标签或分类变化仍沿用既有修订语义。所有既有写入路径（单笔新增/编辑/删除、`saveAdjustment` 的保留差额与目标重算分支、非零余额开户、四类批量新增、六种历史动作及后续账户迁移）都在各自事务内调用同一个影响处理组件：用整批 before/after 行及其标签集合推导每个账户的复核起点，不再次排队、不另开事务。普通单笔保存即使内容未变仍按既有口径递增修订号，但只有实际字段或标签变化才写复核；历史批量完全无变化项既不更新修订号也不写复核。复核写入失败与流水、标签和修订同批回滚。
- **创建、批量编辑与删除**　事务内读取原行及关联，预检整批数据，再写入流水、标签、附件关系和对账复核标记。批量修改来源账户时校验同币种与转账双方不同。任一项失败即整体回滚。应用通过数据库提交结果刷新余额。在交给写入队列后，禁用同一编辑操作的重复提交。
- **读取分块**　按 ID 读取流水、账户、分类和标签关联时按绑定参数容量分块，单块默认 400 个 ID。分块只拆分读语句，仍处于同一事务和同一快照，不拆分为多次提交。
- **迁移全部流水**　在同一读快照中预检源、目标账户、两端余额和全部相关行，范围只由来源账户决定，不受列表筛选或分页影响。来源可为隐藏资金账户，目标须与来源不同、同币种且当前可用；目标为自身、账户组、已隐藏、已删除或币种不同时阻止整次操作。任一转账在迁移后双方重合时列出全部冲突流水及详情并阻止迁移。确认绑定来源、目标、两端币种精度和两端 `ledger_revision`；提交在写事务内重读两端与全部相关行，任一处变化或范围不同则零写入并返回新预览。全部通过后逐行只更新对应 `source_account_id` 或 `destination_account_id` 及 `updated_at_ms`，不重建行：ID、创建时间、双侧金额和币种、发生时刻、记录时区与本地日期、分类、标签、备注、固定差额及起始标记保持原值，隐藏引用仍可保留；起始调整一起迁移，目标已有起始调整并存不合并。相关账户（旧来源、新来源、未替换的转账对侧）各自递增一次修订并按各自截止写入复核标记。任何行、修订或复核写入失败都回滚整次迁移。模板引用仍由用户在模板管理中处理。
- **删除账户与账户组**　外键限制删除有流水或模板引用的账户。删除组前检查所有子账户，在一个事务内先删除可删除的子账户，再删除组。隐藏账户组会让其下资金账户对新选择失效，历史查询仍可读。删除前在事务内重新检查当时的全部流水引用，因此迁移完成后新增的引用仍会阻止删除，迁移本身不等于账户已获准删除；账户的对账记录（最近确认与复核标记）随账户删除级联清理，只有这些从属记录不构成阻止删除的外部引用。组内任一子账户仍有引用时保留全部成员及各自对账状态；组删除中途失败时整体回滚。

批量录入与六种历史动作本身不新增表、索引或迁移，全部复用已有 `transactions`、`transaction_tags`、`accounts.ledger_revision` 与 `BigInt` 余额聚合。对账记录是随后一项变更引入的 v3 结构，见 §7；写入路径只在该结构存在后于同一事务追加复核标记。

### 2.4 对账口径

按对账选定时区将日期区间转换为 `[起始日首个时刻, 结束日之后的首个时刻)`。期初余额汇总区间开始前的变动，逐笔余额按 `(occurred_at_ms, id)` 顺序计算，期末余额包含区间内全部变动。预览的全部数据在同一个读事务中读取：账户与币种、账户账面余额、逐笔明细、该账户全部当前未对账笔数、`ledger_revision` 和最近对账记录。整条账户时间线按稳定键 `(occurred_at_ms, id)` 分块读完并一次生成不可变明细列表，滚动渲染不混入新快照。确认在写事务中按原条件重新计算边界，并校验账户、币种、`ledger_revision` 和最近对账状态仍与预览一致，任一变化都重新预览且不写入本次确认。所有受影响的资金账户在流水提交时递增版本；确认本身不改变流水，因此不递增 `ledger_revision`。

如果账户的已对账区间发生补录、修改、删除或迁移，取受影响的旧或新发生时刻中早于截止时刻的最小值，写入或前移 `review_from_ms`。未对账笔数是该账户全部当前未对账流水的笔数，不受当前显示区间截断：从未对账时计入全部，无复核标记时从截止时刻起算，有复核时从 `min(cutoff_at_ms, review_from_ms)` 起算。删除或迁出全部流水导致笔数为零时，仍显示复核提示。重新确认前须覆盖 `[复核起点, 原截止时刻)`，覆盖比较使用实际 UTC 毫秒，因此在选定时区变化后即使名义日期看似覆盖也可能不足；确认后清空标记。两个账户都受影响的转账在同一个事务内更新双方状态。

## 3. 分类、标签与模板

| 表 | 字段 | 约束和用途 |
| --- | --- | --- |
| `categories` | `id`、`parent_id INTEGER NULL`、`kind TEXT`、`name TEXT`、`name_key TEXT`、`color_rgb INTEGER`、`sort_order INTEGER`、`hidden INTEGER DEFAULT 0`、图标字段 | 父级必须是同类型一级分类，防止自引用和产生第三级。类型同收入、支出、转账。配色取 `0x000000–0xFFFFFF`。同类型同父级名称唯一，一级与二级分别使用 `parent_id IS NULL` 和 `IS NOT NULL` 的部分唯一索引。 |
| `tag_groups` | `id`、`name TEXT`、`name_key TEXT UNIQUE`、`sort_order INTEGER` | 标签组在本账本内唯一，删除前须移走或删除标签。 |
| `tags` | `id`、`group_id INTEGER`、`name TEXT`、`name_key TEXT UNIQUE`、`sort_order INTEGER`、`hidden INTEGER DEFAULT 0` | 组必填，组间移动保留标签 ID。仍被流水或模板引用时阻止删除。 |
| `transaction_tags` | `transaction_id INTEGER`、`tag_id INTEGER` | 两列为组合主键。删除流水时级联清除关联，标签端限制删除。 |
| `transaction_templates` | `id`、`name TEXT`、`kind TEXT`、`source_account_id INTEGER`、`amount_minor INTEGER`、`destination_account_id INTEGER NULL`、`destination_amount_minor INTEGER NULL`、`category_id INTEGER`、`note TEXT DEFAULT ''`、`hidden INTEGER DEFAULT 0`、`sort_order INTEGER` | 保存收入、支出、转账的预填数据，币种取引用账户，不保存发生时间、附件、余额调整目标或周期规则。`kind` 限 `income`、`expense`、`transfer`；名称去掉首尾空白后非空且不要求唯一；`amount_minor` 与实收金额为正整数、上限 999999999999999；转账必须有不同的两侧账户和实收金额，非转账的目标侧两列必须为空；`category_id` 必填且须同类型。同币种两侧等额、分类同类型由写事务校验。账户与分类外键均限制删除，隐藏不影响引用与币种锁定。普通模板直接使用该表，计划模板通过唯一的 `scheduled_plans.template_id` 一对一关系被计划拥有。普通模板列表、排序和删除按“是否被计划引用”区分对象，计划模板只由所属计划维护；`template_id` 外键限制删除，删除计划时先清空关系再删除模板。计划模板同样参与账户、分类、标签的引用检查和币种锁定。 |
| `template_tags` | `template_id INTEGER`、`tag_id INTEGER` | 两列为组合主键。删除模板时级联清除关联，标签端限制删除。 |

重名键以去掉首尾空白并作 Unicode NFC 规范化后的字符串保存，按精确匹配判重，保留输入大小写。批量创建标签时预检整批并由唯一约束兜底。流水和模板均最多关联十个不同标签，事务内按最终集合校验。内置分类从应用资源读取，按一级、二级顺序导入，在每层匹配 `(kind, parent_id, name_key)`，保留匹配项原有颜色、图标、隐藏状态和排序。

一级分类直接关联流水与模板，也可展开子分类用于查询。新选择的分类及其父级均须可用，历史筛选可见隐藏项。父级、流水和模板外键限制删除。执行分类、标签和模板引用检查时，在同一写事务内返回阻止删除的对象。 [参考项目分类校验](../reference/ezbookkeeping/pkg/services/transactions.go#L3468) · [参考项目标签删除](../reference/ezbookkeeping/pkg/services/transaction_tags.go#L378)

## 4. 周期计划与到期期次

### 4.1 表结构

| 表 | 字段 | 约束和用途 |
| --- | --- | --- |
| `scheduled_plans` | `id`、`template_id INTEGER NULL UNIQUE`、`timezone_id TEXT`、`start_date TEXT`、`end_date TEXT NULL`、`local_minute_of_day INTEGER`、`frequency TEXT`、`interval_days INTEGER NULL`、`paused INTEGER DEFAULT 0`、`next_scan_from_ms INTEGER`、`deleted_at_ms INTEGER NULL`、`created_at_ms INTEGER`、`updated_at_ms INTEGER` | 计划行只保存规则和进度，交易字段全部复用所属模板。`template_id` 唯一，空值表示已软删除的旧计划。`frequency` 为 `daily`、`weekly`、`monthly`、`yearly` 或 `every_n_days`，只有最后一种保存正整数 `interval_days`，其余必须为空。`local_minute_of_day` 为 0–1439，表示计划时区的墙上时刻。开始日与结束日为固定宽度 `YYYY-MM-DD`，均含当天，结束日不得早于开始日，空结束日表示无限期。`next_scan_from_ms` 是下一段尚未扫描区间的闭区间起点，提交扫描时与新期次一同推进。`deleted_at_ms` 非空即停止推算并保留历史身份。 |
| `scheduled_plan_rule_values` | `plan_id INTEGER`、`kind TEXT`、`value INTEGER` | 三列为组合主键，随计划删除级联清除。`kind` 为 `weekday`（ISO 星期 1–7）、`month_day`（1–28 为固定日，29 为月末，30 为倒数第 2 日，31 为倒数第 3 日）或 `yearly_date`（`月份 × 100 + 日`，如 229）。每日和每 N 天不写规则值。数据库按 `kind` 检查取值范围，服务层再校验集合非空、日期合法性和所选规则是否适用于该频率。 |
| `scheduled_occurrences` | `id`、`plan_id INTEGER`、`scheduled_local_date TEXT`、`timezone_id TEXT`、`actual_occurred_at_ms INTEGER`、`actual_local_date TEXT`、`utc_offset_minutes INTEGER`、`status TEXT`、`skip_reason TEXT NULL`、`plan_name TEXT`、`kind TEXT`、`source_account_id INTEGER`、`amount_minor INTEGER`、`destination_account_id INTEGER NULL`、`destination_amount_minor INTEGER NULL`、`category_id INTEGER NULL`、`note TEXT DEFAULT ''`、`tag_ids_json TEXT DEFAULT '[]'`、`failure_code TEXT NULL`、`failure_field TEXT NULL`、`failure_message TEXT NULL`、`created_at_ms INTEGER`、`updated_at_ms INTEGER` | 到期后用唯一索引 `(plan_id, scheduled_local_date)` 去重，一个计划同一名义日最多一行。`status` 为 `pending`、`posted`、`skipped` 或 `cancelled`；`skip_reason` 仅在跳过时填写 `plan_paused` 或 `auto_post_disabled`，用于区分暂停与关闭自动入账。名义日按计划时区规则给出，实际发生时刻、当地日期和偏移按解析结果保存。快照列保存模板名、类型、两侧账户与金额、分类、备注和标签 ID 数组，均为普通值而非外键，因此历史或待处理快照不阻止删除账户、分类或标签。`failure_code`、`failure_field` 和 `failure_message` 记录最近一次入账失败，期次仍为 `pending` 并可重试。 |

本节三张表由 schema v6 引入。v5 及更早账本中没有这些结构，升级后计划集合为空、既有流水的 `schedule_occurrence_id` 为空，因此不存在由旧数据推断出的计划或已部署但未迁移的计划表。

期次快照 v1 固定包含模板名、类型、来源账户 ID、转账目标账户 ID、两侧金额、分类 ID、标签 ID 数组和备注；币种不随快照复制，入账前按当前账户重新读取，避免旧币种被当成新币种。目标侧字段按交易类型可空，`kind` 限收入、支出和转账，转账必须有两个不同账户。快照中的引用在重试时重新校验是否可用，允许按 PRD 只替换该期次的引用；正式流水、模板和期次的已入账状态仍各自独立。

每个计划同一个名义日期最多一笔，多个规则命中同一天时合并。更换时间或时区后，已持久化的同一名义日期仍沿用原期次。每月倒数日期从当月天数倒推。`0229` 只在闰年生成。每 N 天按开始日期到候选日期的日历天数取模。月历和扫描复用同一日期计算函数。夏令时缺失时刻取计划时间后的第一个有效时刻，重复时刻使用较早一次。整日本地日期不存在时使用下一有效日期的首个时刻，并保留原名义日期作为期次键。 [参考项目月度规则](../reference/ezbookkeeping/pkg/models/transaction_template.go#L206) · [参考项目月度选项](../reference/ezbookkeeping/src/components/base/ScheduleFrequencySelectionBase.ts#L34)

### 4.2 到期、补记和设置变更

1. **产生期次**　新计划从启用时刻初始化游标，扫描同时按开始日、结束日和频率过滤。启动、回到前台及前台到期任务均请求扫描。使用设备当前 UTC 时间作上界，逐段计算 `[next_scan_from_ms, 扫描上界]`，已超过结束日的计划仍扫描结束日内未处理的有效期次。
2. **提交扫描结果**　同一事务写入新期次并把游标移到已处理上界之后的第一毫秒。唯一键避免重复落库。计划和全局开关均启用时写 `pending`，暂停或关闭期间发生的期次写 `skipped`。设备时钟回拨到游标之前时保留原游标、不倒退。长区间可分批，对全部计划用同样的分批截止时刻推进；先扫描到本批截止时刻，再按 `(actual_occurred_at_ms, id)` 顺序处理该批待入账记录。
3. **提交入账**　单期次在写事务内复查仍为 `pending`、已到期且两个开关都启用，重新校验快照中的账户、币种、分类和标签，写一笔流水与标签、递增相关账户修订、写入逐账户对账复核，再把期次置为 `posted`。任一步失败即回滚整笔。若数据库仍可写，在独立事务记录失败原因；写不进去时期次保持 `pending` 并报告存储失败。无效引用修正后可重试，后续有效期次继续入账。即使生成的流水被删除，也保留 `posted` 期次。
4. **暂停、恢复、编辑、删除**　这些操作与扫描使用同一写入队列。对每个受影响计划，按旧规则扫描到本次变更时刻之前（右边界不含切换时刻），再在写事务内更新状态或规则。全局开关变更使用同一个当前时刻。时钟回拨时保留原游标，新规则从下一段尚未扫描的区间生效。暂停前保留的待处理记录可以在恢复后入账，已到期的快照继续保留。删除计划时将所有 `pending` 置为 `cancelled`，终止后续扫描，清空计划与模板的关系并删除模板及其标签关联；期次快照仍可解析历史流水来源。模板的 `hidden` 字段只控制套用选择器，不影响自动入账。

## 5. 草稿、附件、图标与设置

| 表 | 字段 | 约束和用途 |
| --- | --- | --- |
| `app_settings` | `id INTEGER PK CHECK (id = 1)`、`auto_save_draft INTEGER DEFAULT 1`、`auto_post_scheduled_transactions INTEGER DEFAULT 1`、`credit_card_display TEXT DEFAULT 'debt'`、`exchange_rate_source TEXT DEFAULT 'euro_central_bank'`、`exchange_rate_cache_expiration INTEGER DEFAULT 0`、`auto_update_exchange_rates INTEGER DEFAULT 0`、`exchange_rate_sort TEXT DEFAULT 'code'`、`exchange_rate_proxy TEXT DEFAULT 'system'`、`exchange_rate_skip_tls_verify INTEGER DEFAULT 0` | 单行设置。信用卡列表可显示欠款 `debt` 或可用额度 `available_credit`。`auto_post_scheduled_transactions` 是全局自动入账开关，新建账本和从旧版本升级的账本都默认为开启；它与计划的 `paused` 相互独立，两者都启用才自动入账。汇率相关列分别为：所选数据源标识（`CHECK` 限定 20 个官方源与 `user_custom`）、缓存秒数（`0` 表示缓存不过期，负值表示禁用缓存，因此每次进入汇率页都刷新）、打开汇率页时是否自动刷新一次（默认关闭）、汇率页排序（`code` / `name` / `rate`）、请求代理（`system` / `none` / 代理 URL）与是否跳过 TLS 校验（默认关闭）。 |
| `transaction_drafts` | `id`、`slot_key TEXT UNIQUE`、`payload_version INTEGER`、`payload_json TEXT`、`updated_at_ms INTEGER` | 槽位键固定为 `new`、`edit:<transactionId>`、`batch`。`payload_json` 保存尚未完成的表单原文（金额、目标余额、日期与时间原文、类型、账户、分类、标签、备注、时区）及批量草稿各子项的稳定键与加入顺序。`payload_version` 与账本版本独立，未知版本整条忽略而不是猜测解码。 |
| `media_files` | `id`、`relative_path TEXT UNIQUE`、`mime_type TEXT`、`byte_size INTEGER`、`created_at_ms INTEGER` | 只登记完整可读的私有文件副本。路径为应用生成的不可变标识，正整数文件长度。 |
| `transaction_attachments` | `transaction_id INTEGER`、`media_file_id INTEGER`、`sort_order INTEGER` | 前两列为组合主键。删除流水时清理关联，文件记录受引用保护。每笔最多十张。 |
| `draft_attachments` | `draft_id INTEGER`、`draft_item_key TEXT`、`media_file_id INTEGER`、`sort_order INTEGER` | 前三列为组合主键，单笔槽位的 `draft_item_key` 为空串。私有图片与草稿同时恢复，批量草稿能定位到对应子行。删除草稿时级联清理关联，文件保留给清理判断。 |
| `custom_icons` | `id`、`name TEXT`、`media_file_id INTEGER UNIQUE`、`created_at_ms INTEGER` | 自定义图标与文件一对一，由账户组、账户和分类共享。三者通用图标字段为 `builtin_icon_key TEXT NULL`、`custom_icon_id INTEGER NULL`，二者有且仅有一项。内置图标键由应用资源维护，自定义图标删除前先检查这三处引用。 |

### 5.1 保存与恢复次序

1. 将选取的文件完整复制到私有存储根目录的临时文件，检查内容可用。同步文件后，在同一文件系统重命名到新路径并持久化目录项，然后才提交媒体记录与引用。文件复制可在事务外进行；发布、清理与数据库写入互斥串行。发布成功的路径由发布它的编辑会话、草稿列表持有租约，清理跳过仍被租约持有的文件，数据库提交成功后释放租约。
2. 构造正式流水关联时引用已登记的文件。图片替换使用新路径，保留旧副本直到数据库提交。草稿正式保存时，流水、关联和草稿清理在一个事务内完成。草稿关闭时的编辑临时文件也受同一文件发布规则保护，在会话结束或中断恢复后清理。
3. 启动或空闲时清理遗留临时文件、无数据库记录的已发布文件，以及无任何流水、草稿或图标引用的媒体。清理跳过活跃编辑会话持有的文件。对无引用记录先提交删除记录，再清理文件。进程中断后可继续清理，已提交引用的文件不参与清理。文件外部损坏时保留流水，标示对应图片不可用。
4. 编辑草稿的流水已删除时清除编辑槽位。恢复其他草稿时重新校验所选账户、分类和标签，保留可用输入供用户修正；已不可用的图片标示后移除。正式提交在同一事务内清除对应槽位并登记最终图片关联，提交失败保留草稿与图片；主动丢弃或确认放弃未保存改动后清除槽位，其专属图片由清理回收。 [参考项目图片元数据](../reference/ezbookkeeping/pkg/models/transaction_picture_info.go#L11)

### 5.2 汇率、覆盖与基准币

| 表 | 字段 | 约束和用途 |
| --- | --- | --- |
| `exchange_rates` | `currency TEXT PK`、`rate_scaled INTEGER NULL`、`source TEXT NULL`、`fetched_at_ms INTEGER NULL` | 每币种至多一行，建库与升级时为全部内置币种预置，因此「未设」是被存下来的答案而不是缺失行。`rate_scaled` 可空且必须为正；`source` 与 `fetched_at_ms` 成对记录最近一次刷新；基准行 `CNY` 只能是 `100000000`，且不写来源与时间。一次刷新整体替换本表的抓取值，`user_custom` 源不写本表。 |
| `exchange_rate_overrides` | `currency TEXT`、`deleted_at_ms INTEGER`、`rate_scaled INTEGER`、`created_at_ms INTEGER`、`updated_at_ms INTEGER` | 前两列为组合主键，`(currency, deleted_at_ms)`。`deleted_at_ms = 0` 表示当前生效版本，大于零表示该版本被取代或删除的时刻，历史版本只保留数据、不参与任何换算。部分唯一索引 `exchange_rate_overrides_current (currency) WHERE deleted_at_ms = 0` 构造性保证同一币种至多一个生效覆盖。`CNY` 不允许出现在本表。 |

有效汇率 = 当前覆盖 `??` 抓取值 `??` 未设，未设绝不当作 `1`。覆盖的新增、修改与删除在同一个事务内「把旧行标记停止时刻 + 插入新行」，停止时刻取 `max(当前毫秒, 该币种已有最大停止时刻 + 1)`，避免同一毫秒内的两次操作撞上组合主键。抓取结果与覆盖都经同一写入队列写入，网络请求在队列与事务之外完成。

## 6. 查询与索引

| 目标 | 索引或查询 |
| --- | --- |
| 流水翻页 | `transactions(occurred_at_ms DESC, id DESC)`。下一页参数使用上页最后一行的时间和 ID，按同一比较顺序过滤。筛选变化或前台补记成功后刷新当前列表，获取新的分页起点。 |
| 日期筛选 | 流水列表用 `local_date` 做包含起止日的范围筛选，索引 `transactions(local_date)`。结果仍按发生时间排序。对账以 `occurred_at_ms` 转换对账时区边界。 |
| 账户余额、账户流水、对账 | `transactions(source_account_id, occurred_at_ms, id)` 和目标侧对应索引，目标侧可使用 `WHERE destination_account_id IS NOT NULL`。计算变动时每侧各读一次，列表多个账户同时筛选时按流水 ID 去重。对账与迁移按同样的双侧索引分别读取账户时间线，再按流水 ID 去重并排序；读取用 `(occurred_at_ms, id)` 稳定键分块，分块只拆分语句，仍处于同一事务与同一快照，不拆分为多次提交。 |
| 分类及备注 | `transactions(category_id, occurred_at_ms, id)`。一级分类展开子分类后查询。备注按用户输入做字面子串匹配并参数绑定。 |
| 标签筛选 | `transaction_tags` 主键支持按流水查标签，另建 `(tag_id, transaction_id)`。选中的标签先去重。包含任一用 `EXISTS`，包含全部以命中的标签数等于选中标签数判断，均不包含用 `NOT EXISTS`。空选择省略标签条件。 |
| 计划日历与补记 | 期次唯一索引 `(plan_id, scheduled_local_date)` 用于名义日期匹配。`scheduled_occurrences(status, actual_occurred_at_ms)` 查询全局待入账期次，`scheduled_occurrences(actual_local_date)` 支撑按月查询已持久化期次。`scheduled_plans(deleted_at_ms, next_scan_from_ms)` 定位仍需扫描的计划，`scheduled_plans(template_id)` 支撑“该模板是否属于计划”的判断。月历按计划时区计算未来期次，并与已持久化期次合并，保留已到期快照。已入账期次通过流水的部分唯一索引 `transactions(schedule_occurrence_id)` 查找可打开的流水。 |
| 统计流量事实 | 一条语句按 `local_date` × 流向 × 币种 × 账户 × 归一后的根分类（`COALESCE(c.parent_id, c.id)`）× 分类分组：收入、支出与余额调整合成一条非转账腿，转账拆成转出腿（源账户与源币种）和转入腿（目标账户与目标币种），三条腿各自套用与流水列表完全相同的过滤谓词并各自命中日期索引。总览、分类构成、账户构成、任意分桶趋势、同比与交易日历都由这一份事实折叠得出，不再按视图各写一条语句。金额按 31 位高低半段分别求和再以 `BigInt` 重组（与账户余额同一手法），分组合计超出 64 位整数时不截断。 |
| 统计标签与分布事实 | 标签事实另发一条语句：按 `local_date` × 流向 × 币种 × 标签分组，标签用左连接，因此没有标签的流水落进「无标签」分组而不是消失。金额分布事实是一条只投影 `(流向, 币种, 本地日期, 金额)` 的逐笔读取，仅在需要中位数、P90 与前五大占比时发起，其合计由查询计划与规则层共同断言等于流量事实同口径合计。 |
| 统计过滤 | 统计不接受独立的查询形状：账户、账户组、分类、分类根、标签三模式、备注关键词与币种都由 `TransactionPredicates` 生成谓词，流水列表与统计三条腿共用同一份实现，因此「同口径」是可机械验证的。账户组与分类根先用一条 SQL 展开为 ID 集合再进入谓词。 |
| 层级、排序和删除检查 | 在 `accounts(group_id, sort_order, id)`、`categories(parent_id, sort_order, id)`、`tags(group_id, sort_order, id)` 建索引。为模板的来源账户、目标账户、分类及 `template_tags(tag_id, template_id)` 建反向索引，以便检查删除约束。 |

外键执行删除检查所需的其他子键根据实际查询补齐。用 `EXPLAIN QUERY PLAN` 核实账户两侧查询、标签组合及日期分页的索引使用。

汇率的读取按主键进行：`exchange_rates` 全表 158 行一次取回，`exchange_rate_overrides` 只按 `(currency, deleted_at_ms = 0)` 读取生效行，两者都命中主键或部分唯一索引，不需要额外索引。

统计同样以此核实，并按实测结论为 v7 补齐了索引：

- `transactions(local_date, kind)`：流量事实、标签事实与分布事实的区间读取。原先只有 `transactions(local_date)`，加 `kind` 后区间与类型条件在同一个索引里收窄，三条腿都不再回表判断类型。
- `transactions(source_account_id, local_date)`、`transactions(destination_account_id, local_date) WHERE destination_account_id IS NOT NULL`：统计按账户或账户组过滤时，源侧腿与目标侧腿各自命中自己的日期索引；原有的 `(…, occurred_at_ms, id)` 索引按时间排序，无法同时服务区间收窄。
- 分类过滤继续使用 `transactions(category_id, occurred_at_ms, id)`；它只在分类条件出现时可被选中，因此没有为分类另建日期索引。

查询计划由 `test/data/statistics_repository_test.dart` 的用例守住：区间读取的三条腿都命中 `transactions_local_date_kind`（或等价的 `transactions_local_date`），账户过滤时同时出现源侧与目标侧日期索引，且没有任何一条腿出现 `SCAN t`。「全部」期间按定义没有日期条件，需要读取整本账，索引扫描或全表扫描与是否存在额外索引无关。

[参考项目标签查询](../reference/ezbookkeeping/pkg/services/transactions.go#L3146)

## 7. 初始化、迁移与实现验证

首次打开在事务内建表、设定 schema 版本并初始化币种、账户类型和设置，之后展示空账本。SQLite 使用 `PRAGMA user_version` 记录账本版本。每次升级以显式的顺序迁移沿用历史数据，并保存版本化 schema 供测试。提交前检查外键与必要的业务不变量，迁移与版本更新一并提交。升级失败时保留数据库并反馈错误，下次可重新尝试。数据库版本高于应用支持版本时提示升级应用。草稿、期次快照格式由各自的版本字段独立迁移或兼容读取。

版本 2 增加标签表及其索引，版本 3 只增加 `account_reconciliations` 表：不回填确认日期，不改写任何流水、标签或账户修订号，因此既有账户全部初始为从未对账。

版本 4 增加 `media_files`、`transaction_attachments`、`transaction_drafts`、`draft_attachments`、`custom_icons` 及 `app_settings.auto_save_draft`（默认开启）；并为账户组、账户和分类加上 `custom_icon_id` 与“内置或自定义恰好一项”的表级约束。既有行的 `custom_icon_id` 为空、`builtin_icon_key` 为空时回填当前界面已显示的回退键（账户组 `folder`、分类 `label`、账户取类型默认键），因此升级不改变任何既有图标显示，也不会把旧数据误判为自定义图标。加表级约束必须用表重建完成，回填与重建同在一个升级事务内。

版本 5 只增加 `transaction_templates` 与 `template_tags` 两张表及其索引：模板排序 `(sort_order, id)`、来源账户、非空目标账户的部分索引、分类索引，以及支持反向依赖查询的 `template_tags(tag_id, template_id)`。此次升级不重建旧表、不移动媒体、不重新编码草稿，也不从流水、备注或草稿推断模板，因此既有账本的模板集合初始为空，原草稿仍可继续或丢弃。

版本 6 增加 `scheduled_plans`、`scheduled_plan_rule_values` 与 `scheduled_occurrences` 三张表及其索引，为 `app_settings` 增加默认开启的 `auto_post_scheduled_transactions`，并为 `transactions` 增加可空且唯一的 `schedule_occurrence_id` 及其部分唯一索引。新增列需要重建 `app_settings` 与 `transactions`，重建只增加列、逐行保留原值：既有流水来源保持空，不从普通模板、备注或草稿推断计划，计划集合初始为空，既有设置和账户修订不变。计划期次的快照列不建外键，因此升级不会新增任何引用检查。

版本 7 只增加统计读取所需的三个索引（`transactions(local_date, kind)`、`transactions(source_account_id, local_date)`、`transactions(destination_account_id, local_date) WHERE destination_account_id IS NOT NULL`）与 `app_settings` 的三个视图偏好列：`hide_balances`（默认关闭）、`overview_layout`（可空，空表示使用默认概览布局）与 `statistics_preferences`（可空，空表示使用默认统计偏好）。`app_settings` 增加了 `hide_balances` 的取值约束，因此该表按现行定义重建，重建逐行保留原值；不新增任何引用检查，既有流水、余额、对账与设置值都不变。

版本 8 增加 `exchange_rates` 与 `exchange_rate_overrides` 两张表及其部分唯一索引，并为 `app_settings` 增加六个汇率列。升级时为 `currencies` 中已有的每个币种插入一行空的 `exchange_rates`，`CNY` 行直接写入固定的 `100000000`，覆盖表初始为空。此次升级不读取、不推断也不改写任何流水、余额、分类、标签、模板、计划、对账或既有设置值，因此升级后的账本在第一次刷新或手工录入之前，除基准币外的币种全部为未设汇率。`app_settings` 因新增带默认值与 `CHECK` 的列而按现行定义重建，重建逐行保留原值。

外键检查需要临时关闭 `PRAGMA foreign_keys`，且 SQLite 在事务内会忽略该 pragma，所以迁移在打开事务之前关闭、在 `finally` 中恢复。同一原子升级事务内可连续执行 v1→v2→v3→v4→v5→v6。任一步骤失败或迁移后的外键检查失败时，结构、数据与 `user_version` 一并回滚，原文件仍可打开并在故障消除后重试；应用不支持更高版本时不修改文件。 [Drift 迁移工作流](where-my-money-technical-architecture.md#34-数据升级与恢复) · [参考项目数据库调查](reference/ezbookkeeping-数据库设计.md) · [SQLite PRAGMA](https://www.sqlite.org/pragma.html)

| 实现验证 | 检查内容 |
| --- | --- |
| 金额与账户 | 覆盖 0、2、3 位小数币种，转换到最小单位后往返无误。同币种两侧金额不相等时拒绝。跨币种转账和余额调整在编辑、删除、重启后按原币种正确计算。多笔大额流水汇总保持整数精度。 |
| 一致性与对账 | 模拟批量写入或流水迁移中途失败，并确认两侧账户及关联回到提交前状态。验证相同时间流水稳定排序，跨时区对账日期边界明确，周期补记或补录旧账会触发复核。 |
| 分类与标签 | 一级分类可直接关联和展开筛选，隐藏标签仍可查，重复预设保留用户修改。组合标签覆盖全部、任一、均不包含及无标签记录。 |
| 计划生命周期 | 覆盖平年、闰年、30 日月、31 日月、月底倒数日期、夏令时、到期后结束、暂停后恢复、跨时区编辑、删除生成流水及设备时钟回拨。分别在期次提交前和流水提交后模拟中断，确认无重复入账。 |
| 文件与升级 | 覆盖复制失败、磁盘空间不足、重命名后与数据库提交后中断、替换失败、草稿恢复和多处共用文件清理。用旧版本账本验证迁移后的余额、引用、附件路径和计划期次。 |
| 模板 | 覆盖三类模板往返、同名独立身份、0/2/3 位币种金额、标签最终集合上限、隐藏引用按角色保留、排序含隐藏项、删除仅级联自身标签关联，以及模板维护不改余额、流水修订或对账状态。 |
| 汇率与迁移 | 覆盖 v7→v8 后全部币种各有 1 行、基准行恰为 `1e8`、覆盖表为空；部分唯一索引拒绝同币种第二个生效覆盖，`CNY` 不能写入覆盖；历史版本可插入但不参与有效汇率；升级不改写任何流水、账户修订或既有设置值。 |

## 8. 需求与章节对照

| PRD 需求 | 数据库设计 |
| --- | --- |
| TR-01 至 TR-05、TR-07、TR-09 | §1.1、§2、§6 的流水、余额、批量写入、按日筛选和对账 |
| TR-06、TR-08 | §5 的媒体副本、草稿与写入恢复 |
| AC-01 至 AC-08 | §2 的分组、币种、额度、迁移与删除，§5 的共享图标 |
| CA-01 至 CA-04、TA-01 至 TA-05 | §3、§6 的两级分类、预设、标签关联和筛选 |
| TP-01 至 TP-06 | §3–§4 的模板字段、期次生成、快照、去重及补记事务，§6 的日历查询 |
| OF-01 至 OF-05 | §1–§2、§5、§7 的本地存储、外键、写入一致性、故障恢复和迁移 |
| 汇率（`exchange-rates`） | §1.1 的定点表示、§5.2 的两张表与有效汇率优先级、§6 的读取路径、§7 的 v8 迁移 |
