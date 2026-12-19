# Schema v2 总体升级与多来源账单导入技术方案

本方案以当前代码为准完成调研，全程未修改仓库文件。当前数据库仍为 v1，所有隐式升级都会直接拒绝；`accounts` 已预留组合账户、信用卡账单日、额度和对账水位字段；备份 v1 固定为十张业务表且附件列表必须为空。

## 1. 现状核查摘要

以下是用户列出的八个能力组，其中“图片附件/图库/缓存”合并为一组：

| 模块 | 当前事实 | v2 结论 |
|---|---|---|
| 07-01 多来源导入 | 只有 CSV 导出；没有解析、来源身份和导入领域合同 | 新增批次与来源链接表 |
| 07-03 导入预设 | 无预设实体或持久化格式 | 新增 `import_presets` |
| 07-04 导入预检与结果 | 无预检、批次、进度或撤销语义 | 新增 `import_batches` 和提交/撤销合同 |
| 02-05/02-02/11-04 附件、图库、缓存 | 无附件元数据、对象存储和备份内容；账单只有列表/详情，无图库；缩略图缓存不存在 | 新增 `transaction_attachments`；缩略图只做可再生文件缓存，不进数据库和备份 |
| 03-01 组合子账户 | `accounts.kind`、`parent_id` 及索引已在 v1；领域和 UI 尚未开放 | 不需要新 Schema |
| 03-02 信用卡 | `statement_day`、`credit_limit_minor` 已在 v1；`reconciled_until_at` 已用于对账 | 不需要新 Schema；额度和账单日随账户币种解释 |
| 01-02 总览布局 | 当前首页固定 | 不建表，写入版本化 `app_settings['overview.layout']` |
| 10-06 应用锁 | 不存在 | 不进入业务数据库；使用 Android Keystore/安全存储，排除完整备份 |

关键基线位置：

- v1 账户预留字段见 `lib/data/local/schema/ledger.drift:23`。
- 当前 `schemaVersion == 1`，`onUpgrade` 明确拒绝迁移，见 `lib/data/local/app_database.dart:24`。
- 备份 v1 只接受 `backupFormatVersion=1`、`databaseSchemaVersion=1`，见 `lib/data/backup/backup_manifest.dart:9`。
- 导入预设中引用的本地账户、分类 ID 只是可失效配置，不应建立外键，也不应阻止这些业务对象删除。
- 组合账户的父级关系、信用卡额度类型等跨表约束继续由领域审计保证，不通过复杂 SQL `CHECK` 伪装成数据库保证。

## 2. Schema v2 变更清单

**设计原则**

v2 只新增表，不修改 v1 已发布的十张业务表。这样 v1 数据行、备份行格式和余额贡献不需要重建，也减少一次“升级中同时改旧表”的失败面。

新增四张业务表：

- `import_presets`：可复用、纯声明式的导入配置。
- `import_batches`：成功提交或撤销的批次摘要，不存原文件、绝对路径和逐行原文。
- `transaction_import_links`：来源记录到本地交易的链接，也承担全域去重身份。它允许一条来源记录拆成主交易和手续费，也允许两条来源记录合并到同一笔转账。
- `transaction_attachments`：交易图片元数据及 blob 生命周期，不存绝对文件路径。

**STRICT DDL 草案**

```sql
CREATE TABLE import_presets (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  config_version INTEGER NOT NULL CHECK (config_version>=1),
  config_json TEXT NOT NULL CHECK (length(config_json) BETWEEN 2 AND 65536),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;

CREATE UNIQUE INDEX ux_import_presets_live_name
  ON import_presets(name_key) WHERE deleted_at IS NULL;
CREATE INDEX ix_import_presets_changes
  ON import_presets(updated_at, id);

CREATE TABLE import_batches (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  parser_version INTEGER NOT NULL CHECK (parser_version>=1),
  normalization_version INTEGER NOT NULL CHECK (normalization_version>=1),
  source_file_sha256 TEXT NOT NULL CHECK
    (length(source_file_sha256)=64
      AND source_file_sha256 NOT GLOB '*[^0-9a-f]*'),
  source_file_bytes INTEGER NOT NULL CHECK (source_file_bytes>0),
  source_file_name TEXT CHECK
    (source_file_name IS NULL OR length(source_file_name) BETWEEN 1 AND 255),
  source_encoding TEXT NOT NULL CHECK (length(source_encoding) BETWEEN 1 AND 32),
  source_timezone TEXT NOT NULL CHECK (length(source_timezone) BETWEEN 1 AND 64),
  configuration_json TEXT NOT NULL CHECK
    (length(configuration_json) BETWEEN 2 AND 262144),
  status TEXT NOT NULL CHECK (status IN ('committed','reverted')),
  source_row_count INTEGER NOT NULL CHECK (source_row_count>=1),
  created_transaction_count INTEGER NOT NULL CHECK (created_transaction_count>=0),
  linked_existing_transaction_count INTEGER NOT NULL
    CHECK (linked_existing_transaction_count>=0),
  emitted_transaction_count INTEGER NOT NULL
    CHECK (emitted_transaction_count=
      created_transaction_count+linked_existing_transaction_count),
  skipped_source_row_count INTEGER NOT NULL CHECK (skipped_source_row_count>=0),
  excluded_source_row_count INTEGER NOT NULL CHECK (excluded_source_row_count>=0),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;

CREATE INDEX ix_import_batches_file
  ON import_batches(source_file_sha256, created_at DESC, id DESC);
CREATE INDEX ix_import_batches_changes
  ON import_batches(updated_at, id);

CREATE TABLE transaction_import_links (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  batch_id TEXT NOT NULL REFERENCES import_batches(id) ON DELETE RESTRICT,
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  source_identity_hash TEXT NOT NULL CHECK
    (length(source_identity_hash)=64
      AND source_identity_hash NOT GLOB '*[^0-9a-f]*'),
  effect_key TEXT NOT NULL CHECK (length(effect_key) BETWEEN 1 AND 32),
  content_fingerprint_hash TEXT NOT NULL CHECK
    (length(content_fingerprint_hash)=64
      AND content_fingerprint_hash NOT GLOB '*[^0-9a-f]*'),
  created_transaction INTEGER NOT NULL CHECK (created_transaction IN (0,1)),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT;

CREATE UNIQUE INDEX ux_import_links_live_identity
  ON transaction_import_links(source_identity_hash, effect_key)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_batch
  ON transaction_import_links(batch_id, transaction_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_transaction
  ON transaction_import_links(transaction_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_live_fingerprint
  ON transaction_import_links(content_fingerprint_hash, transaction_id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_import_links_changes
  ON transaction_import_links(updated_at, id);

CREATE TABLE transaction_attachments (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  original_name TEXT NOT NULL CHECK (length(original_name)<=255),
  media_type TEXT NOT NULL CHECK (length(media_type) BETWEEN 3 AND 127),
  byte_length INTEGER NOT NULL CHECK (byte_length>0),
  sha256 TEXT NOT NULL CHECK
    (length(sha256)=64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  width_px INTEGER NOT NULL CHECK (width_px>0),
  height_px INTEGER NOT NULL CHECK (height_px>0),
  sort_order INTEGER NOT NULL DEFAULT 0,
  purged_at INTEGER,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  CHECK (purged_at IS NULL OR
    (deleted_at IS NOT NULL AND purged_at>=deleted_at
      AND purged_at<=updated_at))
) STRICT;

CREATE UNIQUE INDEX ux_attachment_live_transaction_blob
  ON transaction_attachments(transaction_id, sha256)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_attachment_live_transaction
  ON transaction_attachments(transaction_id, sort_order, id)
  WHERE deleted_at IS NULL;
CREATE INDEX ix_attachment_retained_blob
  ON transaction_attachments(sha256) WHERE purged_at IS NULL;
CREATE INDEX ix_attachments_changes
  ON transaction_attachments(updated_at, id);
```

**约束和生命周期补充**

- `source_format`、`media_type` 不在 DDL 中枚举，避免以后增加 OFX 或图片格式时再次升版；当前实现用领域白名单解析，旧版本恢复时只原样保存不能识别的预设/历史值。
- `import_batches` 的整批撤销只把 `status` 推进为 `reverted` 并照常推进 `updated_at`、`revision`，必须保持 `deleted_at IS NULL`；批次不是可删除业务对象，撤销摘要继续参与历史查询和备份。
- 切片 A 保持零新增第三方依赖。附件 PNG / JPEG / WebP 的魔数与宽高读取采用纯 Dart 头部解析，不引入图像解码库；`chinese_codec` 留到切片 B 再按依赖评估结论决定是否引入。
- 附件二进制放在应用私有、内容寻址的不可变 blob 目录，路径由 `sha256` 派生；数据库不保存用户提供的路径或 URI。相同图片可共享 blob。
- 正常删除先软删元数据；GC 在同一维护队列内确认无任何保留引用后，先以显式 CAS 维护操作写 `purged_at` 并推进 `revision/updated_at`，提交后再删除物理 blob。该操作只能用于附件墓碑，不能复用来复活或更改其他业务墓碑；崩溃最多留下可再次回收的已 purge 文件，不会让保留引用缺文件。
- 活动附件必须 `purged_at IS NULL` 且 blob 完整；已 purge 的行必须仍是墓碑。备份允许保存“已删除但尚未 purge”的文件，因此恢复不必推断丢失文件是损坏还是已清理。
- 缩略图按 `(sha256, 解码器/尺寸配方版本)` 放在可由系统清理的私有缓存目录，不建表、不进备份。
- `overview.layout` 使用带 `schemaVersion`、已知组件类型白名单和有序配置的 JSON；失效账户 ID 只是显示配置，不阻止删除账户。
- 应用锁凭据、生物识别开关、超时策略和 Android Keystore 别名不进入 `app_settings` 或 `.wmmbackup`，否则恢复到另一台设备会造成伪锁定或凭据泄漏。

**Drift 1 → 2 迁移**

1. 将 `schemaVersion` 提升到 2，重新生成 Drift 代码并导出冻结的 `drift_schema_v2.json`。
2. `onUpgrade` 只接受 `1 → 2`，在同一迁移事务中按依赖顺序创建四张表及全部索引。使用 Drift 生成的表/索引实体或等价固定 SQL，不从动态输入拼 DDL。
3. 连接级 `foreign_keys/WAL/synchronous/busy_timeout` 在打开连接、进入迁移事务之前配置，迁移后再次验证。迁移内不尝试切换这些 PRAGMA。
4. 迁移前后运行完整性、外键和事实审计。新表不影响余额贡献，因此不要求重建投影，也不得静默修复已有投影缺陷；失败则整个 DDL 事务回滚，`user_version` 仍为 1。
5. 遇到 `v2 → v1` 或任何更高版本继续拒绝，不删库、不忽略未知表。

迁移测试矩阵必须全部使用真实 SQLite，并同时保留 Drift `SchemaVerifier`：

| 场景 | 关键断言 |
|---|---|
| 空 v1 文件升级 | 结构等于全新 v2；四张新表为空 |
| 完整 v1 数据升级 | 含组合账户、信用卡字段、交易/转账/期初、标签、模板、计划发生、对账水位、汇率及墓碑；所有旧行字节内容和投影不变 |
| 已发布快照升级 | 用冻结的 v1 生成代码/真实文件，不用当前代码反推旧结构 |
| 迁移失败注入 | 创建部分新表后抛错，重开后仍为完整 v1，随后可正常重试 |
| 约束、外键与索引 | `STRICT`、UUID、哈希、唯一来源、批次计数、附件 purge 条件均由 SQLite 拒绝非法写入 |
| 高版本与降级 | 明确拒绝，数据不被修改 |
| 审计与大库 | 迁移前后事实/余额一致，投影不重建；流式审计与旧审计结果一致 |

## 3. `.wmmbackup` 兼容方案

**版本策略**

- v1 包继续严格按冻结的 v1 manifest、十张表和空附件列表校验，含义不变。
- v2 应用生成 `backupFormatVersion=2`、`databaseSchemaVersion=2` 的包，新增四张表的 JSONL 和结构化附件清单。
- v2 应用可把合法 v1 包恢复到空 v2 库：先完整执行 v1 校验和 v1 事实审计，再保留原行导入 v2，四张 v2 表保持为空；不得凭空生成“导入历史”、预设或设置默认值。
- v1 应用必须拒绝 v2；v2 应用拒绝 v3。不做静默降级。需要降级时不得删除附件或导入溯源来伪造一个“旧版完整备份”。
- WMM CSV 是交换格式，不是备份。导入它不保留本地主键、revision 和创建时间；完整恢复仍只走 `.wmmbackup`。

**v2 manifest 与附件**

```json
{
  "backupFormatVersion": 2,
  "databaseSchemaVersion": 2,
  "attachments": [
    {
      "path": "attachments/sha256/ab/<64位hash>.bin",
      "bytes": 123456,
      "sha256": "<64位hash>"
    }
  ]
}
```

- 文件行序列化继续使用现有规范 JSON 算法；不与数据库版本强行绑定。
- 每个未 purge 的 blob 在清单中最多出现一次；每个 `purged_at IS NULL` 的附件元数据必须有对应 blob，purge 行不得有 blob。无元数据引用的孤儿 blob 不能进入合法包。
- blob 路径只允许规范派生的位置，拒绝绝对路径、重复项、穿越、未知文件和大小不一致。恢复仍在目标库外完成解压上限、散列、图片魔数、尺寸、引用和跨表校验。
- 空库恢复先在目标库外完成全部校验；进入共享维护队列并复核目标为空后，先把 blob 原子安装到私有内容寻址目录，再在单一数据库事务内再次确认空库并导入全部表。文件先落盘、数据库后提交；崩溃最多留下无引用 blob，由 GC 清掉，绝不会出现已提交元数据却没有文件。
- 哈希只能证明包里内容和清单一致，不是数字签名。v2 仍不宣称防恶意重写，也不加密明文财务数据。

## 4. 导入领域语义与架构设计

**首版格式闭环**

- `where_my_money CSV v1`：按固定 21 列严格识别；来源交易 UUID 可作为强来源身份，但必须生成新的本地 UUID，不信任源 revision/时间戳。
- ezBookkeeping CSV/TSV：支持其 14 个导出列及类型名称；`Transfer` 本来就是单行逻辑交易。`Balance Modification`、位置等当前模型无等价字段的项目不能被偷偷改成期初或丢弃，必须报错或由用户明确排除。
- 微信、支付宝：支持有明确表头指纹、能够识别版本且未加密的官方 CSV 变体。首版不含 PDF、图片 OCR、XLSX、加密压缩包和支付平台网络读取。
- 通用自定义 CSV：只支持声明式列映射、分隔符、表头、日期/金额格式、类型字典、时区和标签分隔符；不执行脚本、公式或表达式。
- 编码支持严格 UTF-8（有无 BOM）、GBK、GB18030。BOM 只用于权威识别 UTF-8；无 BOM 且严格 UTF-8 失败时让用户明确选择 GBK/GB18030。禁止替换字符式容错解码，因为无法区分乱码和真实字符。

**五段管线**

`Parse → Normalize → Match/Map → Preflight → Commit`

- **Parse**：流式解码和有界 RFC 4180 状态机，记录原始行号/记录位置、列数、引号内换行和文件散列；不把 CSV 当代码或公式执行。
- **Normalize**：将十进制字符串一次性解析成`×100`整数，经 `BigInt` 检查单笔/int64 范围；解析 UTC 毫秒和偏移。缺失时间区或 DST 歧义必须由用户确认，不能默认为 UTC。
- **Match/Map**：只解析到本地账户、分类、标签和显式新建计划；完成转账配对、同记录拆分和退款分类。这里不写目标账本。
- **Preflight**：检查来源内冲突、历史去重候选、账户 opening、编辑范围、隐藏/删除对象、币种、引用、余额增减和最终 int64 范围。计划可写入应用私有临时 SQLite，供分页预览；它不是事实源，退出/成功都清理。
- **Commit**：在一个 `DriftLedgerUnitOfWork` 内重新读取当前账户、规则、来源链接和 revision，重新执行全部检查；任何变化导致提交结果不同于预检时整批回滚并要求重新预检。所有记录共用单调 `MutationStamp`，投影按账户聚合 `BigInt` 后检查最终值，只落最终投影，最后执行一次全量 `auditSnapshot`。

大批量前需要把当前一次性加载全部行的审计实现改为分页/游标折叠：Data 只供应有界页，领域仍逐条使用同一余额贡献和引用规则并用 `BigInt` 汇总，不能改用 SQL `SUM`。这样提交仍调用同一个逻辑上的全量 `auditSnapshot`，但内存不随整本账本和导入量无限增长。

**六个边界问题的明确裁决**

1. **期初边界**：交易必须严格晚于期初（`occurred_at > opening.occurred_at`），等于或早于期初均阻断，不自动前移或重建 opening。普通导入行不得生成、修改或删除 `opening`。用户只能改选已有账户，或在向导中明确新建一个带真实期初日期和余额的账户。转账双方都必须通过各自期初边界。WMM 的 opening 和 ezBookkeeping 的余额修改行只展示为“不导入”。

2. **编辑范围与对账水位**：导入创建和整批撤销都直接调用现有 `TransactionEditScopePolicy`，不能另写一套。`all` 下对账水位不额外阻断；其他范围按今日、滚动七天、本月边界判断；`lastReconciled` 下普通交易看账户水位，转账看双方较晚水位，采用严格大于。任一必需行超出范围就整批阻止，用户可在预检中明确排除该行，但不能在导入页绕过策略。导入绝不自动推进或回退 `reconciled_until_at`。

3. **去重**：`creation_hash` 只做同一本地创建命令的重试校验，不用于跨来源去重。定义三层身份：
   - 平台/WMM 有稳定交易号时，用带域分隔的来源命名空间和发行方交易 ID 计算强身份哈希；同一来源记录再次出现可直接识别。
   - 无稳定 ID 时，用“文件 SHA-256 + 原始记录位置/内容及同内容出现序号”识别同一文件中的特定记录。这样同文件两笔同分钟同金额消费有两个不同序号，首次都能导入；同一文件再次导入又能逐条安全跳过。
   - 语义指纹只用于提示候选。跨来源、不同导出文件或与手工交易相似时绝不自动删除或合并；用户选择“关联为重复”只是给原交易附加来源链接，选择“仍然导入”则创建新交易。发送方交易号在文件内异常重复时也要阻断确认，不能靠指纹猜测。

4. **退款、中性交易、转账和手续费**：
   - 已发生购买退款映射为同类型负金额支出，收入冲销映射为负收入；当前贡献公式已正确支持这种冲销。未成功、关闭、等待确认的账单不能伪装成已入账，首版排除。
   - 微信/支付宝内部转账只有在双方账户都已明确映射，且有发行方关联键或用户明确人工配对时才合并成一行 `transfer`。同时间同金额绝不自动配对。只有单侧时，用户可指定对手账户形成单行转账；不自动创建一个“外部清算账户”。无法归属的中性/不计收支行默认排除并说明原因，不造零金额或伪收支。
   - 手续费不修改转账双方金额，始终形成独立费用交易。若来源提供精确手续费字段，可由同一来源记录产生 `main` 和 `fee` 两个 effect；若总额包含手续费却无拆分金额，则阻断并要求人工拆分，不能反推。
   - 一笔支付拆自多个本地账户时允许按精确组件生成多个 effect；组件不全就阻断。跨币种转账必须拿到双方金额和币种，不用导入时汇率猜算。

5. **缺失映射与自动创建**：名称匹配只用统一的 trim/NFKC/casefold，隐藏和已删除对象均不可作为新目标；重名或同名异币种必须人工选择。账户默认不自动创建，因为它决定性质、币种和期初；向导只能一次确认一批明确的新账户。分类和标签可以显式勾选“以后按此规则创建”：分类必须指定同类型既有或同时批准的一级父类，标签不能命中隐藏项。所有批准的新对象与导入在同一提交内创建，失败一起回滚；整批撤销不删除这些主数据。多币种只做精确币种匹配，绝不自动换算。

6. **规模、原子性和撤销**：解析缓冲、数据库页和有状态临时文件均设硬上限，首版建议输入不超过 64 MiB、原始行不超过 20,000、最终逻辑交易不超过 10,000；UI 只保留当前页和聚合结果。批次没有什么“部分成功”状态：提交前的进度是临时进度，提交阶段只能显示“校验/写入/投影/审计中”，任一行失败即完整回滚。成功批次支持整批撤销，但只删除该批标记为 `created_transaction=1` 的交易；关联到旧交易的重复来源不删除旧交易。若交易有仍存活的附件，或后来批次又给它添加了来源链接，则阻止撤销；手工修改过的交易在预览中明确标出并携带当前 revision 做 CAS。撤销同样遵守编辑范围并做最终审计。账户、分类、标签和预设保留，不再提供“重做”。

**提交幂等与进度结果**

批次 UUID 在提交前生成并作为操作幂等键。事务提交后结果响应丢失时，用同一批次 UUID 查询已提交批次即可返回原结果；若事务已回滚则不存在任何半成品。批次摘要只在提交时写入，进程被杀后要么整批不存在，要么完整存在。预检临时文件不跨重启保留。

**UI 向导**

按“文件与编码 → 格式/预设 → 映射 → 预检 → 重复与特殊项 → 确认提交 → 结果”拆成全屏步骤。账号和分类映射用虚拟化列表加搜索，预检用可展开卡片而不是宽表格。360×800、2.5 倍字号下允许整页滚动、文字换行和底部操作区随内容增长，不固定多列表格高度或重叠按钮；浅色、深色都要覆盖。重复项必须区分“已确定重复”“仅相似待决定”，批量跳过只能应用于确定项。

## 5. 依赖评估

建议只新增一个纯 Dart 依赖：`chinese_codec`，当前评估版本 `0.1.4`。

- 它同时完整支持 GBK 和 GB18030（含四字节序列），MIT 许可、无传递依赖、无 FFI/原生库、无网络能力，满足离线要求。
- 更成熟的 `charset` 主要覆盖 GBK；为补齐 GB18030 自行搬用或生成大字符表会带来更大的正确性和维护风险。`gbk_codec`/较旧包还存在 Dart 3 SDK 兼容风险。
- 该包较新且社区体量小，因此实施前应固定精确版本、审阅编码表生成来源和变更记录，并用项目内真实银行样本及官方边界码位测试；封装在自有编码端口后，不能散落到 Feature 层。
- 发布的源码表约 200 KiB；AOT 编译和 APK 压缩后的真实增量必须用 Android release 分包构建及体积分析测量。验收门槛建议为单 ABI 压缩 APK 增量不超过 0.5 MiB；超限需重新做依赖决策，不能凭源码大小猜测。
- 不新增 CSV 库。统一解析器需要流式输入、保真记录位置、原始字节散列、严格上限和引号内换行，实验性投入在本项目自己的有界 RFC 4180 状态机上更可控。
- 首版不增加 XLSX、PDF、OFX/QIF 或脚本执行依赖。

## 6. 垂直切片计划

**切片 A：Schema v2、迁移与备份基线**

- 落四张 v2 表、全部索引和 `MutationWriter` 注册；实现 v1→v2 迁移。
- 冻结 v2 快照，完成真实 v1 文件升级矩阵和失败回滚测试。
- 实现 v2 备份读取、v1 向上恢复、v2 完整往返及附件 blob 安装、purge 和孤儿回收。
- 为附件提供最小的领域/数据写入路径，供备份真实往返验证，但暂不交付完整附件编辑 UI。

退出标准：空库与迁移库结构完全一致；完整 v1 数据升级零行变化；v1 备份可恢复且新表为空；带附件及 tombstone/purge 状态的 v2 包可完整恢复；篡改、缺文件、多余文件、高版本和降级全部拒绝；迁移或恢复任一步失败后目标仍为完整的旧库或空库。

**切片 B：通用导入闭环**

- 实现有界解析、规范化、临时分阶段存储、匹配、预检和单事务提交。
- 支持 WMM CSV v1、ezBookkeeping CSV/TSV、自定义 CSV，以及 UTF-8/BOM、GBK、GB18030。
- 实现预设 CRUD、批次结果、强身份与文件记录去重、弱候选确认、批次整批撤销。
- 完成 opening、编辑范围、隐藏项、缺失映射和失败回滚语义；避免逐行调用现有 `TransactionService`，抽取共同领域校验/贡献原语，避免嵌套 UoW 和重复审计。

退出标准：重复导入同一文件不会制造重复，同一文件两笔完全相同消费仍都保留；跨来源弱相似只提示不自动处理；任一非法行、陈旧映射或最终审计失败使交易、标签、关系、投影和批次全部回滚；撤销不能误删较早批次或后续链接；向导在指定布局和主题下无溢出。

**切片 C：微信/支付宝与万级批量**

- 增加经表头指纹锁定的微信、支付宝版本适配器及退款、手续费、拆分支付和转账配对规则。
- 完成流式全量审计，以 2,000 和 10,000 行固定样本验证内存不随行数线性增长、原子提交和失败回滚。
- 覆盖组合账户映射、同号重复、状态冲突、多账户拆分、跨币种缺金额、隐藏/删除目标及异常中断恢复。

退出标准：一对明确关联的双侧账单只生成一行转账；单侧、模糊配对和中性行不会被自动误合并；手续费始终是独立费用；10,000 行在硬上限内可完成预检、一次事务提交和全量余额/引用审计，进程被杀后目标库只有“完全未导入”或“整批已完成”两种状态。达到这些门槛后，方案中的附件图库、组合账户 UI、信用卡信息、总览布局和应用锁均可沿现有表/设置/安全存储实现，无需再升 Schema。
