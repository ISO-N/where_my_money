# 标签管理与组合筛选

## Why

第一份变更 `add-offline-ledger` 已完成并归档，用户可以离线记账，但还不能用「出差」「报销」等跨分类标签整理和检索流水。本变更承接既定七项拆分中的第二项，交付标签管理、单笔流水关联及三种标签组合筛选，为后续流水批量处理与普通模板提供基础。

## What Changes

- 从设置进入标签管理，支持标签组的创建、查看、改名、独立排序和空组删除；支持标签的创建、查看、改名、换组、组内排序、隐藏、恢复及流水引用删除检查。
- 组名和标签名分别在账本内唯一，去首尾空白并作 Unicode NFC 规范化后判重；选定组后可逐行批量创建标签，逐项指出空名、批内重复及已有重名，全部有效后一次保存。
- 收入、支出、转账和手动余额调整可跨组关联零至十个不同标签。新选标签须可用，历史编辑可保留原隐藏标签；列表、详情和编辑显示关联及隐藏状态。
- 组合筛选加入「包含全部」「包含任一」「均不包含」，支持隐藏标签；无标签流水符合「均不包含」。清除标签条件保留日期、类型、账户、分类和备注条件，延续确认后生效及稳定分页。
- 账本从数据库 v1 原子升级到 v2，保留既有流水与余额，新增标签数据及关联随账本离线持久化。
- 本次的批量功能限于创建标签。第 3 项负责批量录入及批量修改流水标签，第 6 项补齐模板标签与模板引用删除检查；对账、附件、草稿、图标导入和周期计划仍属于其他变更。

## Capabilities

### New Capabilities

- `transaction-tags`：管理标签组和标签的身份、名称、归属、顺序、可用状态、批量创建与删除依赖。

### Modified Capabilities

- `ledger-transactions`：扩展单笔流水标签关联、隐藏引用、原子提交、三种标签匹配模式及与已有条件的组合查询。
- `offline-ledger`：增加设置中的标签管理及相应返回路径，将标签组、标签和关联纳入账本持久化及旧账本升级验收。

## Impact

- 在现有 `lib/domain/`、`lib/data/repositories/`、`lib/ui/features/` 分层内增加标签模型、规则、Repository 和页面，并在 `LedgerStore` 装配；沿用 `material_ui`、`ChangeNotifier`、`Navigator` 及同一账本写入队列。
- 为 Drift 增加 `tag_groups`、`tags`、`transaction_tags` 及索引、外键和版本迁移，提交 v2 schema 快照与生成文件；更新当前使用模拟 v2 的迁移测试。
- 扩展 `TransactionInput`、`AdjustmentDraft`、流水读取模型、`TransactionFilter`、流水表单与列表详情。不新增平台权限或第三方依赖。
- 对应 TA-01 至 TA-05 的标签管理、单笔关联及筛选部分，TR-01 至 TR-04 的标签部分，以及 OF-01 至 OF-05 对本次功能的要求。范围依据会话文档的第二项拆分、[产品需求](../../../docs/where-my-money-prd.md)、[交互设计](../../../docs/where-my-money-interaction-design.md)、[边界规则](../../../docs/where-my-money-bookkeeping-edge-cases.md)和[数据库设计](../../../docs/where-my-money-database-design.md)。
