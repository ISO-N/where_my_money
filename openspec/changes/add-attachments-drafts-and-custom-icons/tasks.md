# Tasks

本变更仅规划。以下实施任务均未开始；行为以增量规格为准，技术边界见 `design.md`。运行任何测试均须使用 `timeout <N>s <测试命令>`。

## 1. v4 数据库与迁移

- [x] 1.1 为附件、草稿、共享媒体和自定义图标增加 Drift 表、外键、唯一约束、排序字段及索引；为账户组、账户、分类添加自定义图标引用，为设置添加默认开启的 `auto_save_draft`。生成 `.g.dart` 和 v4 schema，运行 `timeout 120s flutter analyze` 验证新模型与生成代码。
- [x] 1.2 增加 v3→v4 迁移并保留原 v1→v2、v2→v3 路径；将旧空图标键回填为当前 UI 等价的稳定内置回退图标。扩展 v1/v2/v3 fixture，运行 `timeout 300s flutter test test/drift/app_database/migration_test.dart` 验证 v3→v4、v1→v4 后流水、余额、标签、对账、设置和图标显示均保留。
- [x] 1.3 为新表创建、约束检查及 v3→v4 迁移增加故障注入，运行 `timeout 300s flutter test test/drift/app_database/migration_test.dart` 验证失败时 schema、数据、外键状态和 `user_version` 整体回滚，旧账本可重开并重试。

## 2. Android 文件选择与私有媒体存储

- [x] 2.1 增加相册、文件选择及 SVG 渲染依赖，接入 Android 平台选择器恢复和私有 no-backup 根目录；按锁文件与最低 API 24 验证兼容性，运行 `timeout 300s flutter build apk --debug` 验证 Android 构建。
- [x] 2.2 实现媒体复制、真实格式验证、临时文件同步、不可变路径发布和文件级错误。运行 `timeout 300s flutter test test/data/media_file_store_test.dart` 覆盖 PNG/JPEG/WebP、PNG/SVG 图标、损坏输入、磁盘写入失败、复制中断及旧文件保留。
- [x] 2.3 实现共享媒体引用检查、活跃编辑租约及可重试垃圾清理；运行 `timeout 300s flutter test test/data/media_cleanup_test.dart` 覆盖流水、草稿、图标和编辑会话各自持有引用、无引用文件清除及清理过程中断。

## 3. 流水附件接入

- [x] 3.1 增加附件领域模型及流水列表、详情和编辑读取，更新交易表单和手动调整表单以添加、预览、替换、排序及移除图片。运行 `timeout 300s flutter test test/data/transaction_attachment_read_test.dart test/widget/transaction_attachment_flow_test.dart` 验证十张上限、零张及现有图片显示、手动调整支持和开户起始调整为空。
- [x] 3.2 将新建、编辑和余额调整的最终图片关联与流水、标签、账户修订及历史复核纳入同一写入事务。运行 `timeout 300s flutter test test/data/transaction_attachment_write_test.dart test/data/transaction_repository_test.dart` 验证新副本发布失败、关联中途失败、替换失败均回滚并保留原图和表单输入。
- [x] 3.3 为批量新建中的每个稳定待提交项保存附件选择，并在一次整批事务中提交全部流水、标签和图片关联。运行 `timeout 300s flutter test test/data/batch_attachment_test.dart test/data/batch_transaction_writer_test.dart` 验证中间图片或流水写入失败时整批不留部分结果。
- [x] 3.4 接通流水删除和账户迁移的附件引用处理，按全部引用保护共享文件。运行 `timeout 300s flutter test test/data/transaction_attachment_write_test.dart test/data/account_migration_test.dart` 验证删除后不误清理共享图，迁移保留流水 ID、图片顺序及原附件引用。

## 4. 交易草稿与恢复

- [x] 4.1 增加草稿 Repository、版本化 payload 和防抖自动保存，并把默认开启的自动保存选项接入设置。运行 `timeout 300s flutter test test/data/transaction_draft_repository_test.dart test/data/settings_repository_test.dart` 验证最近成功快照、payload 版本和默认值。
- [x] 4.2 为新建、指定流水编辑和批量录入接入独立草稿槽位，保存金额/日期原文、标签、备注、图片去留和稳定批次子项键。运行 `timeout 300s flutter test test/data/transaction_draft_controller_test.dart test/widget/transaction_draft_flow_test.dart` 验证字段恢复不生成流水或改变余额，批次移除后不复用身份。
- [x] 4.3 增加继续/丢弃入口、账户/分类/标签引用复查、丢失相册结果匹配，以及原流水已删除时清除编辑槽位。运行 `timeout 300s flutter test test/data/transaction_draft_recovery_test.dart test/widget/transaction_draft_flow_test.dart` 验证无效引用可定位修正且其余输入保留。
- [x] 4.4 设置关闭时停止写入新自动快照，保留旧草稿供明确继续或丢弃；对有未保存改动的表单确认离开。运行 `timeout 300s flutter test test/widget/transaction_draft_flow_test.dart` 验证关闭期间不覆盖旧草稿、确认取消留在表单、丢弃只清理该槽位资源。
- [x] 4.5 将正式单笔或整批提交与其草稿清理放入同一数据库事务。运行 `timeout 300s flutter test test/data/transaction_draft_commit_test.dart test/data/batch_attachment_test.dart` 验证成功后清理对应草稿、事务失败保留草稿及附件供重试。

## 5. 共享自定义图标

- [x] 5.1 实现 PNG 和内容自包含 SVG 图标导入、私有副本登记、共享图标模型及离线渲染。运行 `timeout 300s flutter test test/data/custom_icon_repository_test.dart test/widget/custom_icon_picker_test.dart` 验证无效 SVG、损坏图像和导入失败时保留原图标。
- [x] 5.2 将共享图标库接到账户组、账户及分类选择器和展示组件，并让内置、自定义图标选择互斥。运行 `timeout 300s flutter test test/widget/custom_icon_picker_test.dart test/widget/management_flow_test.dart` 验证三类对象重启后显示原选择并保留其他资料。
- [x] 5.3 实现删除引用检查及图标文件清理；运行 `timeout 300s flutter test test/data/custom_icon_repository_test.dart` 验证被账户组、账户或分类使用时拒删，未引用时仅清理对应图标文件。

## 6. 联合验收与文档

- [x] 6.1 同步数据库设计 §5/§7、媒体恢复架构及交互设计中的图片、草稿恢复、自动保存关闭和共享图标流程；逐项核对六份修改规格及三份新增规格，验证文档行为和实现入口一致。
- [x] 6.2 增加 Android 联合集成流程，运行 `timeout 900s flutter test integration_test/attachment_draft_icon_flow_test.dart -d <device-id>` 验证断网选择图片、原图移除后查看、替换失败保留旧图、草稿进程恢复、图标共享与重开。
- [x] 6.3 在 Android 文件数据库上验证复制、文件发布、数据库关联提交和清理各阶段中断及重开；运行 `timeout 900s flutter test integration_test/media_interruption_recovery_test.dart -d <device-id>` 验证只出现完整提交前或提交后状态，所有仍被引用文件可读且无引用副本可清理。
- [x] 6.4 完成联合回归，运行 `timeout 120s flutter analyze`、`timeout 300s flutter test` 和 `timeout 60s openspec validate add-attachments-drafts-and-custom-icons --strict --no-interactive`；记录实际设备、命令和结果，确认 v1/v2/v3 升级、旧功能回归与全部规划规格一致。

  **验收记录**
  - `timeout 120s flutter analyze` → No issues found。
  - `timeout 300s flutter test` → 579 项全部通过（覆盖 v1/v2/v3→v4 迁移、流水、标签、对账、批量、草稿、图标与媒体清理）。
  - `timeout 60s openspec validate add-attachments-drafts-and-custom-icons --strict --no-interactive` → valid。
  - Android 真机（`LYA AL10`，Android 10 / API 29，`192.168.71.64:5555`）逐个通过：
    `attachment_draft_icon_flow_test`、`media_interruption_recovery_test`、`ledger_flow_test`、
    `tag_flow_test`（含 v1 账本升级）、`batch_transaction_flow_test`、
    `account_reconciliation_migration_flow_test`。
  - 9 份规格（3 新增 + 6 修改）逐条对照实现入口，见 `HANDOFF.md` §2。
