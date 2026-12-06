# ezBookkeeping 功能矩阵

> 调查对象：`reference/ezbookkeeping`（Go + Vue 自托管记账服务端）
> 调查方式：只读源码，以「路由注册 + 服务实现 + 视图文件」三重落地为准，不采信 README 宣传口径
> 路径约定：全文路径均相对 `reference/ezbookkeeping/`（如 `pkg/api/...`、`src/views/...`、`README.md:12`）
> 完备度标记：✅ 完整（路由+服务+视图齐全）｜🚧 部分（有实现但缺环节）｜🧪 实验/可选（配置开关控制或 beta）｜🖥 仅特定端｜💤 预留（仅有字段/占位）｜🔒 需特定部署条件

---

## 1. 项目定位与形态概览

| 维度 | 结论 | 证据（file:line） |
| --- | --- | --- |
| 项目定位 | 开源自托管个人财务应用，强调轻量、单机可跑、隐私可控；面向家用服务器 / NAS / 树莓派 | `README.md:12`、`README.md:13` |
| 后端技术栈 | Go 1.27.4 + gin v1.12.0（HTTP）+ xorm v1.4.1（ORM）+ urfave/cli v3（CLI） | `go.mod:3`、`go.mod:12`、`go.mod:36`、`go.mod:31` |
| 前端技术栈 | Vue 3.5.44 + TypeScript 6.0.3 + Vite 8.3.5；桌面端 Vuetify 4.3.1 + vue-router 5.4.0；移动端 Framework7 9.3.0；图表 ECharts 6.1.0 | `package.json:31`、`package.json:32`、`package.json:46`、`package.json:49`、`package.json:51`、`package.json:72`、`package.json:73` |
| 端形态 | 双前端入口：`DesktopApp.vue`（Vuetify）与 `MobileApp.vue`（Framework7），同域名下 `/desktop` 与 `/mobile` 两套静态资源根 | `src/DesktopApp.vue:1`、`src/MobileApp.vue:1`、`cmd/webserver.go:154`、`cmd/webserver.go:172` |
| PWA | 由 `vite-plugin-pwa` 生成 manifest 与 workbox service worker，独立缓存策略实现 `src/sw.ts` | `vite.config.ts:153`、`src/sw.ts:1` |
| 部署方式 | 单二进制（`ezbookkeeping server run`）/ Docker 单命令 / 支持 Windows、macOS、Linux、FreeBSD | `README.md:27`、`README.md:68`、`README.md:74`、`Dockerfile:1` |
| 数据库支持 | SQLite3 / MySQL / PostgreSQL 三选一，`auto_update_database` 自动建表 | `conf/ezbookkeeping.ini:47`、`conf/ezbookkeeping.ini:49`、`pkg/settings/setting.go:774` |
| 对象存储 | local_filesystem / s3 / minio / webdav 四种后端 | `conf/ezbookkeeping.ini:117`、`conf/ezbookkeeping.ini:119`、`pkg/storage/storage_container.go:169` |
| 商业模式 | MIT 许可、无付费墙、无 SaaS 版；全部功能自托管可得 | `LICENSE`、`package.json:10` |
| 国际化 | 25 种界面语言（含 zh-Hans / zh-Hant） | `src/locales/`（25 个 json）、`README.md:141` |
| **API 端点总数** | **130 个 JSON API 端点**（`/api/v1` 下 120 个 + `/api` 直属与子路由 10 个），另 **15 条非 `/api` 前缀路由**：MCP JSON-RPC 2 条、OAuth2 登录/回调 2 条、地图瓦片与高德代理 3 条、二维码 PNG 1 条、healthz 1 条、`server_settings.js` 3 条、`/avatar`·`/pictures`·`/icons` 文件路由 3 条 | `cmd/webserver.go:274`（`apiRoute`）、`cmd/webserver.go:326`（`apiV1Route`）、`cmd/webserver.go:190`–`cmd/webserver.go:260`（非 API 路由组）、`cmd/webserver.go:330`–`cmd/webserver.go:524`（`/api/v1` 注册体） |
| 代码规模（可量化） | 后端 API 层 14,038 行 / 服务层 14,115 行；前端 142 个 `.vue` 视图、49 个桌面组件 | `pkg/api/`、`pkg/services/`、`src/views/`、`src/components/desktop/` |

端点分布（`/api/v1` 120 个，按源码分组注释统计）：

| 分组 | 端点数 | 代表路由 |
| --- | --- | --- |
| Tokens | 6 | `/tokens/list.json`、`/tokens/generate/api.json`、`/tokens/generate/mcp.json` |
| Users | 5 | `/users/profile/get.json`、`/users/avatar/update.json`、`/users/verify_email/resend.json` |
| External Authentications | 3 | `/users/external_auth/list.json`、`/users/external_auth/oauth2/link.json` |
| Application Cloud Settings | 3 | `/users/settings/cloud/get.json`、`/users/settings/cloud/disable.json` |
| Two-Factor Authorization | 5 | `/users/2fa/enable/request.json`、`/users/2fa/recovery/regenerate.json` |
| Data | 6 | `/data/statistics.json`、`/data/export.csv`、`/data/clear/all.json` |
| Accounts | 9 | `/accounts/list.json`、`/accounts/move.json`、`/accounts/sub_account/delete.json` |
| Transactions | 27 | `/transactions/list.json`、`/transactions/batch_update/category.json`（其中 4 个为导入端点） |
| Transaction Pictures | 2 | `/transaction/pictures/upload.json`、`/transaction/pictures/remove_unused.json` |
| Transaction Categories | 8 | `/transaction/categories/add_batch.json`、`/transaction/categories/move.json` |
| Transaction Tag Groups | 6 | `/transaction/tags/groups/add.json`、`/transaction/tags/groups/move.json` |
| Transaction Tags | 8 | `/transaction/tags/add_batch.json`、`/transaction/tags/hide.json` |
| Transaction Templates | 8 | `/transaction/templates/schedules/by_month.json`、`/transaction/templates/move.json` |
| Insights Explorers | 7 | `/insights/explorers/list.json`、`/insights/explorers/modify.json` |
| Large Language Models | 3 | `/llm/transactions/recognize_text.json`、`/llm/code/generate.json` |
| User Custom Icons | 4 | `/custom_icons/upload.json`、`/custom_icons/move.json` |
| Import Presets | 6 | `/import_presets/add.json`、`/import_presets/delete.json` |
| Exchange Rates | 3 | `/exchange_rates/latest.json`、`/exchange_rates/user_custom/update.json` |
| System | 1 | `/systems/version.json` |

## 2. 功能模块全景图

```mermaid
flowchart TB
    ROOT["ezBookkeeping<br/>Go + Vue 自托管记账服务"]

    ROOT --> M1["1 交易记账核心<br/>收入/支出/转账/余额调整"]
    ROOT --> M2["2 账户管理<br/>两级账户 + 多币种"]
    ROOT --> M3["3 交易分类<br/>两级 + 类型约束"]
    ROOT --> M4["4 标签系统<br/>标签组 + 多标签过滤"]
    ROOT --> M5["5 模板与计划交易<br/>5 种频率 + cron"]
    ROOT --> M6["6 统计分析与报表<br/>图表 + Insights Explorer"]
    ROOT --> M7["7 多币种与汇率<br/>20 个官方汇率源"]
    ROOT --> M8["8 导入<br/>25 种预置格式 + 列映射脚本"]
    ROOT --> M9["9 导出<br/>CSV / TSV"]
    ROOT --> M10["10 用户与认证<br/>2FA / OIDC / 应用锁"]
    ROOT --> M11["11 数据管理<br/>清空 / 备份 / 统计"]
    ROOT --> M12["12 AI 能力<br/>识别 / AI 图表 / MCP / Skill"]
    ROOT --> M13["13 多端体验<br/>桌面 + 移动 + PWA"]
    ROOT --> M14["14 国际化与本地化<br/>25 语言 / 139 时区"]
    ROOT --> M15["15 运维与部署<br/>Docker / CLI / cron / 邮件"]
    ROOT --> M16["16 安全与隐私<br/>自托管 / 加密 / 限流"]

    M12 --> M12A["文本识别"]
    M12 --> M12B["票据图像识别"]
    M12 --> M12C["AI 自定义图表"]
    M12 --> M12D["MCP Server（8 工具）"]
    M12 --> M12E["Agent Skill + API 脚本"]
```

---

## 3. 功能矩阵总表

> 完备度判定口径：路由已注册 + 服务层有真实实现 + 前端有可进入的页面/交互，三者齐全记 ✅；缺任一环节降级并说明。

| # | 模块 | 功能点 | 说明 | 实现位置 | 完备度 |
| --- | --- | --- | --- | --- | --- |
| 1.1 | 交易记账核心 | 支出记账 | 源账户 + 分类必填，双入口（桌面对话框 / 移动全屏页） | `pkg/api/transactions.go:1260`、`src/views/desktop/transactions/list/dialogs/EditDialog.vue`、`src/views/mobile/transactions/EditPage.vue` | ✅ |
| 1.2 | 交易记账核心 | 收入记账 | 与支出共用模型，`TRANSACTION_TYPE_INCOME` 区分 | `pkg/models/transaction.go:25`、`pkg/api/transactions.go:1260` | ✅ |
| 1.3 | 交易记账核心 | 转账（跨币种） | 源/目标账户双金额，汇率由前端自动带入 | `pkg/models/transaction.go:27`、`pkg/services/transactions.go:842` | ✅ |
| 1.4 | 交易记账核心 | 余额调整 | `TRANSACTION_TYPE_MODIFY_BALANCE`，禁设分类 | `pkg/models/transaction.go:24`、`pkg/api/transactions.go:2992` | ✅ |
| 1.5 | 交易记账核心 | 两级分类归属 | 交易可挂一级或二级分类 | `pkg/services/transactions.go:3468`（`isCategoryValid`） | ✅ |
| 1.6 | 交易记账核心 | 多标签 | 单笔交易最多 10 个标签，写时维护倒排索引 | `pkg/models/transaction.go`、`pkg/services/transactions.go:3514` | ✅ |
| 1.7 | 交易记账核心 | 交易图片附件 | 上传/删除/清理未使用图片，图片走后端对象存储 | `pkg/api/transaction_pictures.go`、`pkg/services/transaction_pictures.go` | ✅ |
| 1.8 | 交易记账核心 | 地理位置 | 经纬度 + 地图选点 + 地图展示，支持多地图商 | `src/views/mobile/transactions/EditPage.vue:345`、`src/components/common/MapView.vue` | ✅ |
| 1.9 | 交易记账核心 | 交易级时区 | 每笔交易记录 UTC 偏移，统计可按时区切换 | `pkg/models/transaction.go`、`src/core/transaction.ts` | ✅ |
| 1.10 | 交易记账核心 | 备注 / 描述 | 关键字检索覆盖备注 | `pkg/services/transactions.go:2986`（查询条件构造） | ✅ |
| 1.11 | 交易记账核心 | 批量改分类 | 勾选多笔一次性改分类 | `pkg/api/transactions.go:1771` | ✅ |
| 1.12 | 交易记账核心 | 批量改账户 | 勾选多笔一次性改源账户 | `pkg/api/transactions.go:1877` | ✅ |
| 1.13 | 交易记账核心 | 批量加/删/清标签 | 三个独立端点，避免全量覆盖 | `pkg/api/transactions.go:2038`、`:2163`、`:2264` | ✅ |
| 1.14 | 交易记账核心 | 批量删除 / 批量创建 | `add_batch.json` + `batch_delete.json` | `pkg/api/transactions.go:1657`、`:2513` | ✅ |
| 1.15 | 交易记账核心 | 对账（Reconciliation） | 账户对账日 + 未对账笔数，桌面为对话框、移动为独立页 | `pkg/api/transactions.go:415`、`src/views/desktop/accounts/list/dialogs/ReconciliationStatementDialog.vue`、`src/views/mobile/accounts/ReconciliationStatementPage.vue` | ✅ |
| 1.16 | 交易记账核心 | 交易草稿自动保存 | 前端本地草稿，按设置开关 | `src/core/setting.ts:72`（`autoSaveTransactionDraft`） | ✅ |
| 2.1 | 账户管理 | 两级账户 | `parent_id=0` 为一级，支持多子账户 | `pkg/models/account.go:11`、`pkg/models/account.go:64` | ✅ |
| 2.2 | 账户管理 | 9 类账户类型 | 现金/储蓄卡/信用卡/虚拟/债务/应收/投资/储蓄/存单，自动划分资产与负债 | `pkg/models/account.go:18`、`pkg/models/account.go:29` | ✅ |
| 2.3 | 账户管理 | 多币种账户 | 每账户独立币种，余额按最小货币单位整数存储 | `pkg/models/account.go`（`Currency` 字段）、`pkg/core/currency.go` | ✅ |
| 2.4 | 账户管理 | 初始余额 / 初始信用卡额度 | 建账户即写一笔余额调整流水 | `pkg/api/accounts.go:148`、`:903` | ✅ |
| 2.5 | 账户管理 | 隐藏账户 | 软隐藏，不删除数据 | `pkg/api/accounts.go:803` | ✅ |
| 2.6 | 账户管理 | 排序（上移/下移） | `move.json` 交换显示顺序 | `pkg/api/accounts.go:825` | ✅ |
| 2.7 | 账户管理 | 系统图标库 | 账户与分类合计 287 个系统图标 ID | `src/consts/icon.ts:5`、`src/consts/icon.ts:172` | ✅ |
| 2.8 | 账户管理 | 自定义图标上传 | 用户上传 SVG/PNG 作为图标，受 `enable_custom_icon` 控制 | `pkg/api/user_custom_icons.go`、`conf/ezbookkeeping.ini:626` | ✅ |
| 2.9 | 账户管理 | 信用卡账单日 | 信用卡专属字段，移动端金额展示方式可配 | `pkg/models/account.go`（`CreditCardStatementDate`）、`src/core/setting.ts:90` | ✅ |
| 2.10 | 账户管理 | 对账时间更新 | `last_reconciled_time` 单独端点 | `pkg/api/accounts.go:740` | ✅ |
| 2.11 | 账户管理 | 删除账户（含级联） | 一级账户删除可连带子账户，需确认策略 | `pkg/api/accounts.go:860`、`:882` | ✅ |
| 2.12 | 账户管理 | 账户间整批迁移流水 | `move/all.json` 把 A 账户流水整体挪到 B | `pkg/api/transactions.go:2344`、`pkg/services/transactions.go:1649` | ✅ |
| 2.13 | 账户管理 | 账户显示顺序与分类排序 | 前端可调账户类别排序，云端可同步 | `src/core/setting.ts:45`、`src/views/mobile/settings/AccountCategoryDisplayOrderSettingsPage.vue` | ✅ |
| 3.1 | 交易分类 | 两级分类 | `parent_id` 语义同账户 | `pkg/models/transaction_category.go`、`pkg/api/transaction_categories.go:44` | ✅ |
| 3.2 | 交易分类 | 类型约束 | 收入/支出/转账三类，交易类型与分类类型强校验 | `pkg/models/transaction_category.go:13`、`pkg/services/transactions.go:3468` | ✅ |
| 3.3 | 交易分类 | 图标 + 颜色 | 每分类独立图标 ID 与十六进制色 | `src/consts/icon.ts:172`、`src/core/category.ts` | ✅ |
| 3.4 | 交易分类 | 预设分类一键导入 | 内置 80 条预设（收入/支出/转账三组，含二级） | `src/consts/category.ts:3`、`src/consts/category.ts:293`、`src/consts/category.ts:372` | ✅ |
| 3.5 | 交易分类 | 批量创建 | `add_batch.json` 一次落多级分类 | `pkg/api/transaction_categories.go:182` | ✅ |
| 3.6 | 交易分类 | 隐藏分类 | 隐藏后不在选择器出现，历史数据仍可见 | `pkg/api/transaction_categories.go:307` | ✅ |
| 3.7 | 交易分类 | 排序 | `move.json` | `pkg/api/transaction_categories.go:329` | ✅ |
| 3.8 | 交易分类 | 删除分类 | 需先处理引用该分类的交易 | `pkg/api/transaction_categories.go:364` | ✅ |
| 3.9 | 交易分类 | 分类图标支持自定义图标 | 图标类型区分系统/自定义 | `pkg/api/transaction_categories.go:514`（`isTransactionCategoryIconTypeValid`） | ✅ |
| 4.1 | 标签系统 | 标签组 CRUD | 标签必须归属某组 | `pkg/api/transaction_tag_groups.go:26`、`pkg/models/transaction_tag_group.go:4` | ✅ |
| 4.2 | 标签系统 | 标签 CRUD | 增删改查 + 隐藏 + 排序 | `pkg/api/transaction_tags.go:28`–`:314` | ✅ |
| 4.3 | 标签系统 | 批量创建标签 | `add_batch.json` | `pkg/api/transaction_tags.go:121` | ✅ |
| 4.4 | 标签系统 | 标签组排序 | 独立 move 端点 | `pkg/api/transaction_tag_groups.go:148` | ✅ |
| 4.5 | 标签系统 | 多标签过滤（AND/OR/排除） | 过滤条件支持全部包含/任一包含/均不含 | `pkg/models/transaction.go`（`TransactionTagFilter`）、`pkg/services/transactions.go:3146` | ✅ |
| 4.6 | 标签系统 | 标签维度统计 | 统计与 Insights 均支持标签过滤 | `pkg/api/transactions.go:616`、`src/core/explorer.ts:64` | ✅ |
| 4.7 | 标签系统 | 标签倒排索引 | 单独索引表加速过滤，CLI 可修复索引 | `pkg/models/transaction_tag_index.go`、`cmd/user_data.go:336`（`transaction-tag-index-fix-transaction-time`） | ✅ |
| 5.1 | 模板与计划 | 普通模板 | `TRANSACTION_TEMPLATE_TYPE_NORMAL`，用于快速记账 | `pkg/models/transaction_template.go`、`pkg/api/transaction_templates.go:44` | ✅ |
| 5.2 | 模板与计划 | 计划交易模板 | `TRANSACTION_TEMPLATE_TYPE_SCHEDULE` | `pkg/models/transaction_template.go`（`TemplateType`） | ✅ |
| 5.3 | 模板与计划 | 5 种频率 | 每日/每周/每月/每年/每 N 天 | `pkg/models/transaction_template.go:24`–`:29` | ✅ |
| 5.4 | 模板与计划 | 定时自动生成 | cron 每 15 分钟扫描到期模板建流水 | `pkg/cron/cron_jobs.go:27`、`pkg/services/transactions.go:765` | ✅ |
| 5.5 | 模板与计划 | 计划日历 | 按月拉取计划，前端渲染日历 | `pkg/api/transaction_templates.go:90`、`src/components/common/ScheduledTransactionCalendar.vue` | ✅ |
| 5.6 | 模板与计划 | 模板排序 / 隐藏 / 删除 | 三个端点 | `pkg/api/transaction_templates.go:449`、`:483`、`:532` | ✅ |
| 5.7 | 模板与计划 | 模板建单（双端） | 桌面用 `EditDialog(type=Template)`，移动端 `/template/add`、`/template/edit` 复用 `TransactionEditPage` | `src/views/desktop/templates/ListPage.vue:142`、`src/router/mobile.ts:363-371` | ✅ |
| 5.8 | 模板与计划 | 计划交易开关 | `enable_scheduled_transaction` 全局关闭 | `conf/ezbookkeeping.ini:638` | 🧪 |
| 6.1 | 统计分析 | 分类维度分析 | 一级/二级分类饼图、柱图、雷达图 | `pkg/api/transactions.go:616`、`src/core/statistics.ts:20` | ✅ |
| 6.2 | 统计分析 | 趋势分析 | 按日/周/月/季/年聚合，面积/柱/气泡 | `pkg/api/transactions.go:677`、`src/core/statistics.ts:60` | ✅ |
| 6.3 | 统计分析 | 资产趋势 | 净资产、总资产、总负债走势，含箱线/蜡烛图 | `pkg/api/transactions.go:752`、`src/core/statistics.ts:86` | ✅ |
| 6.4 | 统计分析 | 现金流与净收入 | 收入-支出-净现金流多指标 | `src/core/statistics.ts:134`（`NetCashFlow`） | ✅ |
| 6.5 | 统计分析 | 桑基图（账户-分类流向） | 账户与分类双向流向图 | `src/components/desktop/AccountAndCategorySankeyChart.vue` | ✅ |
| 6.6 | 统计分析 | 按账户/标签筛选统计 | 统计页统一过滤器 | `pkg/api/transactions.go:616`、`src/views/desktop/statistics/TransactionPage.vue` | ✅ |
| 6.7 | 统计分析 | 按币种统计总资产/负债 | 分币种汇总，不做跨币种混合 | `src/core/statistics.ts:128`（`TotalAssetsByCurrency`） | ✅ |
| 6.8 | 统计分析 | Insights Explorer 自定义查询 | 17 个条件字段 × 14 个操作符自由组合 | `pkg/api/explorers.go:41`、`src/core/explorer.ts:52`、`src/core/explorer.ts:125` | ✅ |
| 6.9 | 统计分析 | Explorer 多维透视 | 35 个数据维度（时间粒度/账户/分类/金额分箱） | `src/core/explorer.ts:212` | ✅ |
| 6.10 | 统计分析 | Explorer 统计指标 | 38 个指标（分位数/基尼/偏度/峰度/异常值） | `src/core/explorer.ts:320` | ✅ |
| 6.11 | 统计分析 | Explorer 19 种图表类型 | 饼/环/玫瑰/雷达/堆叠柱/热力/树图/桑基等 | `src/core/explorer.ts:411` | ✅ |
| 6.12 | 统计分析 | 自定义图表脚本 | 用户写 JS，沙箱 iframe 内由 ECharts 渲染 | `src/components/desktop/CustomChart.vue`、`src/views/desktop/insights/tabs/ExplorerChartTab.vue:271` | 🖥 |
| 6.13 | 统计分析 | 自定义概览仪表盘 | 14 种可拖拽组件，桌面与移动各自布局 | `src/core/overview_layout.ts:3`、`src/views/desktop/overview/LayoutEditorPage.vue`、`src/views/mobile/overview/LayoutEditorPage.vue` | ✅ |
| 7.1 | 多币种汇率 | 20 个官方汇率源（含 ECB） | 阿根廷/白俄/加拿大/捷克/丹麦/ECB/格鲁吉亚/匈牙利/以色列/意大利/哈萨克/马来/缅甸/挪威/波兰/罗马尼亚/俄/瑞士/乌克兰/乌兹别克 | `conf/ezbookkeeping.ini:779`、`pkg/exchangerates/exchange_rates_data_provider_container.go:26` | ✅ |
| 7.2 | 多币种汇率 | 用户自定义汇率 | 用户覆盖单币种汇率（相对默认币种） | `pkg/api/exchange_rates.go:47`、`pkg/services/user_custom_exchange_rates.go` | ✅ |
| 7.3 | 多币种汇率 | 自定义汇率删除 | 删除后回落到官方汇率 | `pkg/api/exchange_rates.go:84` | ✅ |
| 7.4 | 多币种汇率 | 汇率即时拉取 | 每次请求实时向上游银行接口取数；**无服务端缓存、无 cron 预取** | `pkg/exchangerates/common_http_exchange_rates_data_provider.go:32` | 🚧 |
| 7.5 | 多币种汇率 | 前端自动刷新汇率 | 打开应用时按设置自动请求 | `src/core/setting.ts:43`（`autoUpdateExchangeRatesData`） | ✅ |
| 7.6 | 多币种汇率 | 160 种 ISO 4217 货币 | 含符号单复数、小数位、单位名 | `src/consts/currency.ts:6` | ✅ |
| 7.7 | 多币种汇率 | 汇率页面（桌面） | 列表 + 手动更新对话框 | `src/views/desktop/exchangerates/ListPage.vue`、`src/views/desktop/exchangerates/list/dialogs/UpdateDialog.vue` | ✅ |
| 7.8 | 多币种汇率 | 汇率页面（移动） | 列表 + 单独更新页 | `src/views/mobile/exchangerates/ListPage.vue`、`src/views/mobile/exchangerates/UpdatePage.vue` | ✅ |
| 7.9 | 多币种汇率 | 汇率源可切 owner | `data_source` 单值切换，`user_custom` 为纯手工模式 | `conf/ezbookkeeping.ini:802` | 🧪 |
| 8.1 | 导入 | ezBookkeeping 自有 CSV/TSV | 导出文件可原样回灌 | `pkg/converters/transaction_data_converters.go:33` | ✅ |
| 8.2 | 导入 | 自定义分隔符文本 | CSV / TSV / SSV（分号） | `src/consts/import_transaction.ts:43`、`pkg/converters/custom/` | ✅ |
| 8.3 | 导入 | 自定义 Excel | XLS（老格式，走 extrame/xls）+ XLSX（excelize） | `pkg/converters/custom/`、`go.mod:15`、`go.mod:37` | ✅ |
| 8.4 | 导入 | 列映射 | 手工把文件列映射到 14 个交易字段 | `src/views/desktop/transactions/import/tabs/ImportTransactionDefineColumnTab.vue`、`pkg/api/transactions.go:2594` | ✅ |
| 8.5 | 导入 | 交易类型名映射 | 文件里的「支出/收入」文本映射到枚举 | `pkg/converters/transaction_data_converters.go:109` | ✅ |
| 8.6 | 导入 | 时间/金额格式解析 | 时间格式、时区、小数分隔符、千分位、地理坐标顺序、标签分隔符全部可配 | 同上（`CreateNewCustomTransactionDataImporter` 参数表） | ✅ |
| 8.7 | 导入 | 替换规则引擎 | 条件 + 动作的批量文本替换，可限定范围/预览 | `src/lib/rule.ts:26`、`src/views/desktop/transactions/import/dialogs/BatchApplyRulesDialog.vue` | ✅ |
| 8.8 | 导入 | 自定义 JS 脚本 | 沙箱 iframe 内执行，可改任意字段 | `src/views/desktop/transactions/import/tabs/ImportTransactionExecuteCustomScriptTab.vue:32` | ✅ |
| 8.9 | 导入 | 导入预设 | 保存整套映射+脚本+规则复用 | `pkg/api/import_presets.go`、`src/views/desktop/presets/ImportPresetsListPage.vue`、`pkg/models/import_preset.go:21` | ✅ |
| 8.10 | 导入 | 数据校验与勾选 | 逐笔预览，可勾选/取消，可改类型 | `src/views/desktop/transactions/import/tabs/ImportTransactionCheckDataTab.vue` | ✅ |
| 8.11 | 导入 | 批量改分类/账户/标签 | 导入结果二次批处理 | `src/views/desktop/transactions/import/dialogs/BatchUpdate*Dialog.vue` | ✅ |
| 8.12 | 导入 | 异步导入 + 进度轮询 | 服务端落库任务，前端轮询 `import/process.json` | `pkg/api/transactions.go:2945`、`:3109` | ✅ |
| 8.13 | 导入 | 重复提交防护 | 以 `clientSessionId` 去重，防同页重复导入 | `pkg/api/transactions.go:2966`、`pkg/services/base.go`（`GetSubmissionRemark`） | ✅ |
| 8.14 | 导入 | OFX / QFX | 通用银行交换格式 | `pkg/converters/ofx/`、`go.mod` | ✅ |
| 8.15 | 导入 | QIF（3 种日期序） | ymd / mdy / dmy | `pkg/converters/qif/`、`src/consts/import_transaction.ts:154` | ✅ |
| 8.16 | 导入 | IIF | Intuit 交换格式 | `pkg/converters/iif/` | ✅ |
| 8.17 | 导入 | Camt.052 / Camt.053 | ISO 20022 银行对账单 XML | `pkg/converters/camt/` | ✅ |
| 8.18 | 导入 | MT940 | SWIFT 客户对账单 | `pkg/converters/mt/` | ✅ |
| 8.19 | 导入 | GnuCash XML | 开源记账软件数据库 | `pkg/converters/gnucash/` | ✅ |
| 8.20 | 导入 | Firefly III CSV | 另一开源记账系统 | `pkg/converters/fireflyIII/` | ✅ |
| 8.21 | 导入 | Beancount | 纯文本复式记账 | `pkg/converters/beancount/` | ✅ |
| 8.22 | 导入 | 随手记（3 种） | 随手记 App CSV / Web XLS / 随想电子云 XLSX | `pkg/converters/feidee/` | ✅ |
| 8.23 | 导入 | 支付宝（App / Web） | 中文账单专项解析器 | `pkg/converters/alipay/` | ✅ |
| 8.24 | 导入 | 微信支付（XLSX / CSV） | 两种导出格式 | `pkg/converters/wechat/` | ✅ |
| 8.25 | 导入 | 京东金融 CSV | 中文账单专项解析器 | `pkg/converters/jdcom/` | ✅ |
| 8.26 | 导入 | AI 识别结果导入 | `ai_txt` / `ai_image` 两种内部导入类型 | `pkg/converters/ai/`、`pkg/converters/transaction_data_converters.go:41` | ✅ |
| 9.1 | 导出 | CSV 导出 | 全量交易导出，服务端流式生成 | `pkg/api/data_managements.go:63`、`pkg/converters/transaction_data_converters.go:22` | ✅ |
| 9.2 | 导出 | TSV 导出 | 同上，制表符分隔 | `pkg/api/data_managements.go:68` | ✅ |
| 9.3 | 导出 | 导出开关 | `enable_export` 全局关 | `conf/ezbookkeeping.ini:675` | 🧪 |
| 9.4 | 导出 | JSON 结果面板 | 查询/预览结果复制或另存 | `src/components/desktop/JsonExportDialog.vue` | ✅ |
| 9.5 | 导出 | 导出文件名含时区 | 按客户端时区生成文件名 | `pkg/api/data_managements.go:481` | ✅ |
| 9.6 | 导出 | Excel / QIF 等其它格式导出 | 未实现，仅有 CSV/TSV 两个 exporter | `pkg/converters/transaction_data_converters.go:22` | 💤 |
| 10.1 | 用户与认证 | 注册 | 可开关；含默认币种、昵称、邮箱 | `pkg/api/users.go:51`、`conf/ezbookkeeping.ini:617` | ✅ |
| 10.2 | 用户与认证 | 登录（用户名或邮箱） | 单一端点兼两种登录名 | `pkg/api/authorizations.go:61` | ✅ |
| 10.3 | 用户与认证 | 密码哈希 | PBKDF2-HMAC-SHA256，10000 轮，48 字节，Base64 去填充 | `pkg/utils/strings.go:240` | ✅ |
| 10.4 | 用户与认证 | TOTP 两步验证 | 6 位 / SHA1 / 30 秒窗口，标准 otpauth 二维码 | `pkg/services/twofactor_authorizations.go:22`、`pkg/api/twofactor_authorizations.go:64` | ✅ |
| 10.5 | 用户与认证 | 恢复码 | 10 个 10 字符恢复码，一次性使用 | `pkg/services/twofactor_authorizations.go:187`、`pkg/api/twofactor_authorizations.go:290` | ✅ |
| 10.6 | 用户与认证 | 2FA 登录二次校验 | 登录先发 require2FA 令牌，再换正式令牌 | `pkg/api/authorizations.go:179`、`pkg/core/token_claims.go:29` | ✅ |
| 10.7 | 用户与认证 | OIDC / OAuth2 登录 | 支持 oidc / nextcloud / gitea / github 四种 provider | `conf/ezbookkeeping.ini:565`、`pkg/auth/oauth2/oauth2_authentication.go:34` | ✅ |
| 10.8 | 用户与认证 | OAuth2 自动注册 | 外部账号不存在时按配置建号 | `conf/ezbookkeeping.ini:580` | 🧪 |
| 10.9 | 用户与认证 | 第三方账号绑定/解绑 | 独立端点，可查已绑定列表 | `pkg/api/user_external_auths.go`、`pkg/api/oauth2_authentications.go` | ✅ |
| 10.10 | 用户与认证 | 忘记密码（邮件重置） | 邮件链接固定指向 `/desktop#/resetpassword` | `pkg/api/forget_passwords.go`、`pkg/services/forget_passwords.go:17`、`templates/email/password_reset.tmpl` | ✅ |
| 10.11 | 用户与认证 | 邮箱验证 | 链接固定指向 `/desktop#/verify_email` | `pkg/api/users.go:170`、`pkg/services/users.go:25`、`templates/email/verify_email.tmpl` | ✅ |
| 10.12 | 用户与认证 | 登录失败限流 | 按 IP 与按用户双维度，默认 5 次/分钟 | `conf/ezbookkeeping.ini:543`、`pkg/api/authorizations.go:75` | ✅ |
| 10.13 | 用户与认证 | 会话管理 | 令牌列表含设备/UA/最后活跃，可单撤或全撤 | `pkg/api/tokens.go:49`、`src/views/desktop/users/UserSecuritySettingPage.vue:133`、`src/views/mobile/users/SessionListPage.vue` | ✅ |
| 10.14 | 用户与认证 | 令牌加密与派生作用域 | 8 种令牌类型 + 4 种派生令牌（地图代理/头像/图标/图片） | `pkg/core/token_claims.go:28`、`pkg/core/token_claims.go:66`、`pkg/services/tokens.go:777` | ✅ |
| 10.15 | 用户与认证 | API Token | 可生成/吊销，受 `enable_api_token` 与 IP 白名单约束 | `pkg/api/tokens.go:89`、`conf/ezbookkeeping.ini:537` | 🧪 |
| 10.16 | 用户与认证 | 应用锁（6 位 PIN） | PIN 加密本地数据，每次打开需解锁 | `src/views/desktop/settings/ApplicationLockPage.vue:16`、`src/lib/webauthn.ts` | ✅ |
| 10.17 | 用户与认证 | 应用锁（WebAuthn） | 生物识别/PIN 平台认证器 | `src/views/desktop/settings/ApplicationLockPage.vue:18`、`src/lib/webauthn.ts` | ✅ |
| 10.18 | 用户与认证 | 用户禁用/启用 | 需停用后保留会话可选 | `cmd/user_data.go:92`、`cmd/user_data.go:105` | ✅ |
| 11.1 | 数据管理 | 数据统计面板 | 账户数/交易数/图片数/标签数等 | `pkg/api/data_managements.go:73`、`src/views/desktop/users/DataManagementPage.vue` | ✅ |
| 11.2 | 数据管理 | 清空全部数据 | 二次确认，保留账号 | `pkg/api/data_managements.go:162` | ✅ |
| 11.3 | 数据管理 | 清空全部交易 | 保留账户/分类/标签定义 | `pkg/api/data_managements.go:258` | ✅ |
| 11.4 | 数据管理 | 按账户清空交易 | 单账户清零 | `pkg/api/data_managements.go:298` | ✅ |
| 11.5 | 数据管理 | 导出备份 | CSV/TSV 全量导出即备份 | `pkg/api/data_managements.go:63` | ✅ |
| 11.6 | 数据管理 | 应用设置云同步 | 设置可跨设备同步到服务端 | `pkg/api/user_app_cloud_settings.go:30`、`src/views/desktop/settings/ApplicationCloudSyncSettingsPage.vue` | ✅ |
| 11.7 | 数据管理 | 数据保留策略 | 无任何 TTL/归档实现，仅 cron 清过期令牌 | `pkg/cron/cron_jobs.go:11` | 💤 |
| 11.8 | 数据管理 | 浏览器缓存管理 | 前端缓存过期时间与清理 | `src/views/desktop/settings/BrowserCacheSettingPage.vue`、`src/lib/cache.ts` | ✅ |
| 11.9 | 数据管理 | 用户特性限制（20 项） | 位图限制导入/导出/MCP/AI 等敏感能力 | `conf/ezbookkeeping.ini:671`、`pkg/core/user_feature_restriction.go` | ✅ |
| 12.1 | AI 能力 | 文本记账识别 | 自然语言→结构化交易草稿 | `pkg/api/large_language_models.go:46`、`templates/prompt/transaction_text_recognition.tmpl` | 🔒 |
| 12.2 | AI 能力 | 票据图像识别 | 收据照片→交易草稿 | `pkg/api/large_language_models.go:152`、`templates/prompt/receipt_image_recognition.tmpl` | 🔒 |
| 12.3 | AI 能力 | 批量识别提示词 | 多笔文本/多图批量 | `templates/prompt/batch_transaction_text_recognition.tmpl`、`templates/prompt/batch_receipt_image_recognition.tmpl` | 🔒 |
| 12.4 | AI 能力 | 9 类 LLM 供应商 | openai / openai_compatible / openai_responses_compatible / anthropic / anthropic_compatible / openrouter / ollama / lm_studio / google_ai | `conf/ezbookkeeping.ini:199`、`pkg/llm/provider/` | 🔒 |
| 12.5 | AI 能力 | 思考等级控制 | off/low/medium/high/xhigh/on 六档 | `conf/ezbookkeeping.ini:206` | 🧪 |
| 12.6 | AI 能力 | AI 生成自定义图表脚本 | 自然语言→ECharts JS，含强约束系统提示词 | `pkg/api/large_language_models.go:288`、`templates/prompt/insights_explorer_custom_chart.tmpl:1` | 🔒 |
| 12.7 | AI 能力 | 识别结果字段归一 | LLM 返回的账户/分类/标签名映射回真实 ID | `pkg/api/large_language_models.go:470` | 🔒 |
| 12.8 | AI 能力 | MCP Server（8 工具） | JSON-RPC 端点，工具：查询账户/余额/分类/标签/汇率/流水、新增/删除交易 | `cmd/webserver.go:244`、`pkg/mcp/mcp_container.go:76`、`pkg/mcp/query_transactions_tool_handler.go:67` | 🔒 |
| 12.9 | AI 能力 | MCP 工具级授权 | 令牌绑定启用工具位图 | `pkg/models/token_record.go:23`、`pkg/api/tokens.go:512` | ✅ |
| 12.10 | AI 能力 | Agent Skill + Shell 脚本 | 提供 SKILL.md 与 ebktools.sh/.ps1 供 Agent 调 API | `skills/ezbookkeeping/SKILL.md:1`、`skills/ezbookkeeping/scripts/ebktools.sh` | ✅ |
| 13.1 | 多端体验 | 桌面端（Vuetify） | 侧边导航 + 表格 + 对话框 | `src/DesktopApp.vue:1`、`src/router/desktop.ts:104` | ✅ |
| 13.2 | 多端体验 | 移动端（Framework7） | 页面栈 + Sheet + 数字键盘 | `src/MobileApp.vue:1`、`src/router/mobile.ts:129` | ✅ |
| 13.3 | 多端体验 | 路由清单 | 桌面 30 条、移动 47 条（含重启栈的 `(.*)` 兜底） | `src/router/desktop.ts`、`src/router/mobile.ts:373` | ✅ |
| 13.4 | 多端体验 | 端间互跳 | 移动端设置页可切到桌面版 | `src/views/mobile/SettingsPage.vue:94`、`src/components/desktop/SwitchToMobileDialog.vue` | ✅ |
| 13.5 | 多端体验 | PWA 安装 | manifest + 独立 SW 缓存策略（区分静态/图片/地图） | `vite.config.ts:153`、`src/sw.ts:1`、`cmd/webserver.go:146` | ✅ |
| 13.6 | 多端体验 | 暗黑模式 | Light/Dark/Auto 三态 | `src/core/theme.ts:1`、`src/core/setting.ts:40` | ✅ |
| 13.7 | 多端体验 | 自定义概览布局 | 共 14 种组件，桌面 13 种、移动 14 种（多一个「记一笔」按钮） | `src/core/overview_layout.ts:3`、`src/views/desktop/overview/widgets/`、`src/views/mobile/overview/widgets/` | ✅ |
| 13.8 | 多端体验 | 图表配色方案 | 用户自定义图表色板 | `src/views/desktop/settings/dialogs/ChartColorSchemeDialog.vue`、`src/core/setting.ts:46` | ✅ |
| 13.9 | 多端体验 | 字号 / 文本大小 | 设置页可调全局字号 | `src/core/setting.ts:41`、`src/views/mobile/settings/TextSizeSettingsPage.vue` | ✅ |
| 13.10 | 多端体验 | Insights Explorer 仅桌面 | 移动端无路由与视图 | `src/router/mobile.ts:129`–`:378`（无 insights） | 🖥 |
| 13.11 | 多端体验 | 导入向导仅桌面 | 移动端无 ImportDialog，无导入入口 | `src/views/desktop/transactions/import/ImportDialog.vue` | 🖥 |
| 14.1 | 国际化 | 25 种界面语言 | 含简繁中文，翻译进度由外部 badge 跟踪 | `src/locales/*.json`（25 个）、`README.md:141` | ✅ |
| 14.2 | 国际化 | 服务端本地化 | 邮件与提示词模板按语言取文案 | `pkg/locales/en.go:19`、`pkg/locales/all_locales.go` | ✅ |
| 14.3 | 国际化 | 139 个时区 | 含 UTC 与全部主要城市 | `src/consts/timezone.ts:10` | ✅ |
| 14.4 | 国际化 | 用户级时区 | 设置全局时区，交易可独立时区 | `src/core/setting.ts:42` | ✅ |
| 14.5 | 国际化 | 日期格式本地化 | 多套已知格式 + 自定义格式串 | `src/core/datetime.ts`、`src/lib/datetime.ts` | ✅ |
| 14.6 | 国际化 | 数字/金额格式本地化 | 小数点、千分位、本地数字字符 | `src/lib/numeral.ts`、`src/core/numeral.ts` | ✅ |
| 14.7 | 国际化 | 货币格式 | 160 种货币符号与小数位 | `src/consts/currency.ts:6` | ✅ |
| 14.8 | 国际化 | 财政年度起始 | 统计可按自定义财年 | `src/core/fiscalyear.ts`、`src/consts/category.ts`（财年选择组件） | ✅ |
| 15.1 | 运维部署 | Docker 多阶段构建 | 前端与后端分阶段，产物合并到 alpine 镜像 | `Dockerfile:1`–`Dockerfile:52` | ✅ |
| 15.2 | 运维部署 | Docker 入口脚本 | 首次启动生成 secret_key、校验配置 | `docker/docker-entrypoint.sh` | ✅ |
| 15.3 | 运维部署 | 三种数据库 | SQLite / MySQL / PostgreSQL | `conf/ezbookkeeping.ini:49`、`pkg/settings/setting.go:774` | ✅ |
| 15.4 | 运维部署 | CLI：server run | 启动 Web 服务 | `cmd/webserver.go:33` | ✅ |
| 15.5 | 运维部署 | CLI：database update | 手动迁移表结构 | `cmd/database.go:14` | ✅ |
| 15.6 | 运维部署 | CLI：userdata 22 子命令 | 建号/改密/禁用/2FA 关闭/会话管理/导入/导出/校验 | `cmd/user_data.go:19`、`cmd/user_data.go:233`–`:420` | ✅ |
| 15.7 | 运维部署 | CLI：cron list / run | 手动触发定时任务 | `cmd/cron_jobs.go:15` | ✅ |
| 15.8 | 运维部署 | CLI：security gen-secret-key | 生成签名密钥 | `cmd/security.go:14` | ✅ |
| 15.9 | 运维部署 | CLI：utility | 解析 request id、发测试邮件 | `cmd/utility.go:19` | ✅ |
| 15.10 | 运维部署 | 两个 cron 任务 | 清过期令牌（每日 0 点）、生成计划交易（每 15 分钟） | `pkg/cron/cron_jobs.go:11`、`pkg/cron/cron_jobs.go:27` | ✅ |
| 15.11 | 运维部署 | 邮件（SMTP） | 仅用于邮箱验证与密码重置，**无账单/记账提醒邮件** | `pkg/mail/mailer_container.go:19`、`pkg/services/users.go:738`、`pkg/services/forget_passwords.go:86` | 🚧 |
| 15.12 | 运维部署 | 存储后端 | 本地 / S3 / Minio / WebDAV | `conf/ezbookkeeping.ini:119`、`pkg/storage/storage_container.go:169` | ✅ |
| 15.13 | 运维部署 | 图片大小与类型限制 | 交易图片 10MB、头像 1MB、自定义图标 1MB、导入 10MB | `conf/ezbookkeeping.ini:629`、`:635`、`:681` | ✅ |
| 15.14 | 运维部署 | 反向代理与信任 IP | 可信 CIDR 才解析 X-Forwarded-For | `conf/ezbookkeeping.ini:506`、`cmd/webserver.go:108` | ✅ |
| 16.1 | 安全隐私 | 自托管、无外部依赖 | 除可选 LLM / 汇率 / 地图外，数据不出内网 | `README.md:12`、`conf/ezbookkeeping.ini:186` | ✅ |
| 16.2 | 安全隐私 | 敏感字段 AES-GCM 加密 | 2FA secret、OAuth2 上下文等用 AES-GCM + MD5 派生密钥 | `pkg/utils/strings.go:244`（`EncryptSecretToBase64`） | ✅ |
| 16.3 | 安全隐私 | 令牌不落明文 | 令牌记录仅存哈希/签名与元数据 | `pkg/models/token_record.go:9`、`pkg/services/tokens.go:541` | ✅ |
| 16.4 | 安全隐私 | 请求日志 + Request ID | 每条请求可追踪，错误可回查 | `src/lib/logger.ts`、`pkg/middlewares/request_log.go`、`pkg/middlewares/request_id.go` | ✅ |
| 16.5 | 安全隐私 | 审计日志 | 无独立审计表/审计页，仅运行日志 | 全仓无 `audit` 相关实现 | 💤 |
| 16.6 | 安全隐私 | 用户数据隔离 | 所有查询强制带 `uid`，服务层按 uid 选库 | `pkg/services/base.go:49`、`pkg/datastore/datastore_container.go:22` | ✅ |
| 16.7 | 安全隐私 | 特性限制（管理员粒度） | 20 类能力可按用户禁用，注册时可设默认限制 | `conf/ezbookkeeping.ini:671`、`cmd/user_data.go:124` | ✅ |
| 16.8 | 安全隐私 | 地图代理令牌 | 地图瓦片请求使用短时效派生令牌，不暴露主令牌 | `pkg/api/users.go:885`、`pkg/middlewares/authorization.go:28` | ✅ |

---

## 4. 分模块功能明细

### 4.1 交易记账核心

| 功能点 | 行为描述 | 入口（路由/页面/API） | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 支出/收入记账 | 选源账户、金额、时间、分类、备注、标签、图片、位置后落库 | 桌面 `/transaction/list` → 编辑对话框；移动 `/transaction/add`；`POST /api/v1/transactions/add.json` | `pkg/api/transactions.go:1260`、`pkg/services/transactions.go:565` | `transaction`、`account`、`transaction_tag_index`、`transaction_picture_info` | 写流水时同事务更新账户余额 |
| 转账 | 源/目标账户双金额，跨币种可不同金额 | `POST /api/v1/transactions/add.json`（type=4） | `pkg/services/transactions.go:842`（`ModifyTransaction` 内 transfer 分支） | `transaction`（两条：transfer_out + transfer_in） | 一对二写入，删除时需成对处理 |
| 余额调整 | 校准账户余额，不写分类 | `POST /api/v1/transactions/add.json`（type=1） | `pkg/api/transactions.go:2992` | `transaction`、`account` | 分类字段强制为 0 |
| 两级分类 | 交易可挂一级或二级分类 | 编辑表单分类选择器 | `pkg/services/transactions.go:3468` | `transaction_category` | 二级分类必须与一级同 type |
| 多标签 | 最多 10 个标签 | 编辑器标签自动补全 | `pkg/services/transactions.go:3514` | `transaction_tag`、`transaction_tag_index` | 标签索引单表冗余 transaction_time |
| 图片附件 | 上传/换绑/清理未使用 | `POST /api/v1/transaction/pictures/upload.json` | `pkg/api/transaction_pictures.go`、`pkg/services/transaction_pictures.go:50` | `transaction_picture_info` + 对象存储 | 文件走 storage 抽象，DB 只存元数据 |
| 地理位置 | 定位或地图选点 | 移动编辑页「地理位置」动作单 | `src/views/mobile/transactions/EditPage.vue:345`、`src/components/common/MapView.vue` | `transaction`（经纬度两列） | 地图瓦片可经服务端代理 |
| 交易时区 | 记录 UTC 偏移，展示按交易时区 | 编辑页时区选择 | `src/core/transaction.ts` | `transaction`（utc_offset） | 统计可切「交易时区/客户端时区」 |
| 批量操作 | 改分类/改账户/加删清标签/删除 | 列表页多选后工具栏 | `pkg/api/transactions.go:1771`–`:2264` | `transaction`、`transaction_tag_index` | 每个动作独立端点，避免全量覆盖 |
| 对账 | 设定对账日，展示未对账流水 | 桌面账户页对账对话框；移动 `/account/reconciliation_statements` | `pkg/api/transactions.go:415`、`:540` | `transaction`、`account.last_reconciled_time` | 返回期初/期末余额与逐笔余额 |

**平台差异/限制**
- 桌面端支持横向表格 + 行内快速编辑；移动端为全屏表单 + 数字键盘，字段顺序更紧凑（`src/views/mobile/transactions/EditPage.vue`）。
- 单笔交易标签上限 10（`pkg/models/transaction.go` 常量），超限返回 `ErrTransactionHasTooManyTags`。
- 交易图片功能受 `enable_transaction_picture` 开关控制（`conf/ezbookkeeping.ini:632`），关闭后上传端点不注册。
- 对账只做「状态标记」，不做会计分录级别的核销。

### 4.2 账户管理

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 账户树 | 一级账户下挂多个子账户（仅两级） | 桌面 `/account/list`；移动 `/account/list` | `pkg/models/account.go:11`、`pkg/api/accounts.go:45` | `account` | `parent_account_id=0` 表示一级 |
| 账户类型 | 9 类，自动分资产/负债 | 新建账户表单 | `pkg/models/account.go:18`、`:32` | `account.category` | 类型决定图标默认值与统计归属 |
| 多币种 | 每账户独立币种 | 新建账户表单币种选择 | `src/components/desktop/CurrencySelect.vue` | `account.currency` | 余额为该币种最小单位整数 |
| 初始余额 | 建账户时写一笔余额调整 | 新建账户表单 | `pkg/api/accounts.go:148` | `transaction`、`account` | 允许为 0 |
| 隐藏 | 软隐藏，不出现在记账选择器 | 账户列表开关 | `pkg/api/accounts.go:803` | `account.hidden` | 历史数据仍参与统计 |
| 排序 | 上移/下移修改显示顺序 | 账户列表拖拽/按钮 | `pkg/api/accounts.go:825` | `account.display_order` | 子账户独立排序 |
| 图标 | 287 个系统图标（账户+分类）+ 用户上传 | 账户编辑图标选择器 | `src/consts/icon.ts:5`、`pkg/api/user_custom_icons.go` | `account.icon`、`user_custom_icon` | 自定义图标需 `enable_custom_icon` |
| 信用卡属性 | 额度、账单日、移动端展示方式 | 账户编辑（选信用卡类型后展开） | `src/core/setting.ts:90` | `account.credit_card_limit`、`credit_card_statement_date` | 额度计入负债统计 |
| 对账时间 | 单独端点更新 | 对账对话框提交 | `pkg/api/accounts.go:740` | `account.last_reconciled_time` | 与交易对账联动 |
| 删除 | 删一级账户可级联删子账户 | 账户列表删除 | `pkg/api/accounts.go:860`、`:882` | `account`（软删） | 有流水时需先迁移或清空 |
| 流水整体迁移 | A 账户全部流水挪到 B | 桌面账户页「迁移全部交易」 | `pkg/api/transactions.go:2344` | `transaction`、`account` | 迁移后重算两边余额 |

**平台差异/限制**
- 桌面端提供「账户余额趋势图」与「账户类别排序」设置对话框；移动端把排序做成独立设置页（`src/views/mobile/settings/AccountCategoryDisplayOrderSettingsPage.vue`）。
- 层级固定两级，不支持三级及以上（`LevelOneAccountParentId` 与 `parent_account_id` 语义锁定）。
- 账户删除是软删除（`deleted=true`），不做物理清理，长期使用会产生孤儿行。

### 4.3 交易分类

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 分类树 | 两级，按收入/支出/转账分区 | 桌面 `/category/list`；移动 `/category/all` | `pkg/api/transaction_categories.go:44` | `transaction_category` | 列表接口按 type 分组返回 |
| 类型约束 | 分类类型必须与交易类型匹配 | 交易保存时校验 | `pkg/services/transactions.go:3468` | `transaction_category.type` | 转账分类不可用于收支 |
| 图标与颜色 | 每分类独立图标 + 十六进制色 | 分类编辑对话框 | `src/consts/icon.ts:172`、`src/components/desktop/ColorSelect.vue` | `transaction_category.icon`、`color` | — |
| 预设模板 | 80 条内置预设，一键批量落库 | 移动 `/category/preset`；桌面预设对话框 | `src/consts/category.ts:3`、`pkg/api/transaction_categories.go:182` | `transaction_category` | 预设含一级 + 二级 |
| 隐藏 | 隐藏后不进选择器 | 分类列表开关 | `pkg/api/transaction_categories.go:307` | `transaction_category.hidden` | 统计仍含隐藏分类数据 |
| 排序 | 上移/下移 | 分类列表 | `pkg/api/transaction_categories.go:329` | `display_order` | — |
| 删除 | 有引用时需先处理 | 分类列表删除 | `pkg/api/transaction_categories.go:364` | `transaction_category` | 有子分类时要求先删子级 |
| 自定义图标 | 图标类型区分系统/自定义 | 分类编辑图标选择器 | `pkg/api/transaction_categories.go:514` | `transaction_category.icon_type` | 与账户共用自定义图标库 |

**平台差异/限制**
- 桌面端为单页表格 + 行内操作；移动端拆成「全部 / 列表 / 新增 / 编辑 / 预设」5 个路由（`src/router/mobile.ts:318`–`:341`）。
- 分类隐藏与账户隐藏语义不同：隐藏分类仍显示在历史交易的只读视图中，但不可再被选中。

### 4.4 标签系统

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 标签组 | 标签的一级分组，可增删改排序 | 桌面 `/tag/list`；移动 `/tag/group/list` | `pkg/api/transaction_tag_groups.go:26` | `transaction_tag_group` | 组不参与交易关联 |
| 标签 | 归属某组，可隐藏/排序/批量建 | 标签列表 | `pkg/api/transaction_tags.go:28`、`:121` | `transaction_tag` | 名称有唯一性校验 |
| 多标签过滤 | 任一/全部/排除三种语义 | 交易列表标签过滤器 | `pkg/services/transactions.go:3146` | `transaction_tag_index` | 过滤走索引表而非主表 |
| 标签维度统计 | 统计与 Insights 支持按标签 | 统计页过滤器 | `pkg/api/transactions.go:616` | `transaction_tag_index` | — |
| 索引修复 | CLI 修复缺 transaction_time 的索引行 | `ezbookkeeping userdata transaction-tag-index-fix-transaction-time` | `cmd/user_data.go:336` | `transaction_tag_index` | 说明索引曾做过结构演进 |

**平台差异/限制**
- 移动端把「标签组列表」与「标签列表」拆成两个页面，桌面端合并为一页（`src/views/desktop/tags/ListPage.vue`）。
- 标签总数无硬上限，但单笔交易最多 10 个；标签索引表随交易量线性增长，是本项目数据量最大的从表之一。

### 4.5 交易模板与计划交易

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 普通模板 | 保存一套常用字段，一键建单 | 桌面 `/template/list`；移动 `/template/list` | `pkg/api/transaction_templates.go:44` | `transaction_template` | 与计划模板同表 |
| 计划模板 | 带频率与起始时间的模板 | 模板编辑「计划」区块 | `pkg/models/transaction_template.go:24` | `transaction_template.scheduled_frequency_type` | — |
| 5 种频率 | 每日 / 每周 / 每月 / 每年 / 每 N 天 | 频率选择组件 | `src/components/desktop/ScheduleFrequencySelect.vue` | — | 每 N 天用独立 int 值 |
| 自动生成 | cron 每 15 分钟扫描到期模板建流水 | `ezbookkeeping server run` 内置 cron | `pkg/cron/cron_jobs.go:27`、`pkg/services/transactions.go:765` | `transaction`、`transaction_template` | 幂等靠 `scheduled_frequency` 游标 |
| 计划日历 | 按月查询未来计划并渲染日历 | `GET /api/v1/transaction/templates/schedules/by_month.json` | `pkg/api/transaction_templates.go:90`、`src/components/common/ScheduledTransactionCalendar.vue` | `transaction_template` | 桌面与移动共用组件 |
| 排序/隐藏/删除 | 三个端点 | 模板列表 | `pkg/api/transaction_templates.go:449`、`:483`、`:532` | `transaction_template` | — |
| 全局开关 | `enable_scheduled_transaction` | `conf/ezbookkeeping.ini` | `conf/ezbookkeeping.ini:638` | — | 关闭后模板仍可作普通模板 |

**平台差异/限制**
- 移动端可直接从模板页进入「新增/编辑模板」（`/template/add`、`/template/edit`）；桌面端为对话框。
- 计划交易只在服务端 cron 触发时生成，**不发送任何邮件或推送提醒**（`pkg/mail` 仅被用户服务与找回密码服务引用）。
- 生成逻辑按「模板频率 + 上次游标」补算，服务器停机跨过多个周期会一次性补齐多笔。

### 4.6 统计分析与报表

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 分类分析 | 一级/二级分类金额分布 | 桌面 `/statistics/transaction`；移动 `/statistic/transaction` | `pkg/api/transactions.go:616`、`src/views/desktop/statistics/TransactionPage.vue` | `transaction` | 支持饼/柱/雷达 |
| 趋势分析 | 时间序列聚合 | 同上「趋势」标签 | `pkg/api/transactions.go:677` | `transaction` | 日/周/月/季/年粒度 |
| 资产趋势 | 净资产/资产/负债走势 | 同上「资产趋势」 | `pkg/api/transactions.go:752` | `transaction`、`account` | 面积/柱/箱线/蜡烛 |
| 桑基图 | 账户→分类流向 | 统计页特殊图表 | `src/components/desktop/AccountAndCategorySankeyChart.vue` | `transaction` | 仅桌面 |
| Insights Explorer | 自定义条件组合 + 维度/指标透视 | 桌面 `/insights/explorer` | `pkg/api/explorers.go:41`、`src/views/desktop/insights/ExplorerPage.vue` | `insights_explorer`、`transaction` | 查询配置持久化 |
| 自定义图表脚本 | 用户 JS 生成 ECharts option | Explorer「图表」标签 | `src/components/desktop/CustomChart.vue` | `insights_explorer.custom_chart_script` | 沙箱 iframe 执行 |
| AI 生成图表 | 自然语言→脚本 | Explorer 图表标签 AI 模式 | `pkg/api/large_language_models.go:288` | — | 需配置 coding assistant LLM |
| 可编辑数据表 | 查询结果直接改分类/账户/标签 | Explorer「数据表」标签 | `src/views/desktop/insights/tabs/ExplorerEditableDataTableTab.vue` | `transaction` | 复用批量更新端点 |
| 概览仪表盘 | 14 种组件自由布局 | 桌面 `/`；移动 `/` | `src/core/overview_layout.ts:3`、`src/views/desktop/overview/OverviewDashboard.vue` | 多表聚合 | 布局 JSON 存本地/云端 |
| 日历与热力图 | 交易日历、日历热力图组件 | 概览组件 / 统计 | `src/components/common/TransactionCalendar.vue`、`src/components/desktop/CalendarHeatMapChart.vue` | `transaction` | — |

**平台差异/限制**
- Insights Explorer 与「桑基图」「自定义图表脚本」为桌面端独有（移动路由表无对应条目）。
- 统计接口按 `clientTimezone` 与 `useTransactionTimezone` 两个开关决定分组边界，跨时区用户结果会不同。
- 统计全部实时聚合，无物化视图或预聚合表；百万级流水下有性能风险。

### 4.7 多币种与汇率

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 数据源选择 | 20 个官方源（含 ECB）+ user_custom，单值配置 | `conf/ezbookkeeping.ini` `data_source` | `pkg/exchangerates/exchange_rates_data_provider_container.go:26` | — | 一次只能选一家 |
| 实时取数 | 请求时向上游拉取，无缓存 | `GET /api/v1/exchange_rates/latest.json` | `pkg/api/exchange_rates.go:35`、`pkg/exchangerates/common_http_exchange_rates_data_provider.go:32` | — | **每次请求都会打上游接口** |
| 自定义汇率 | 用户覆盖某币种相对默认币种的汇率 | `POST /api/v1/exchange_rates/user_custom/update.json` | `pkg/api/exchange_rates.go:47`、`pkg/services/user_custom_exchange_rates.go` | `user_custom_exchange_rate` | 默认币种不可覆盖 |
| 删除自定义汇率 | 回落官方汇率 | `POST /api/v1/exchange_rates/user_custom/delete.json` | `pkg/api/exchange_rates.go:84` | `user_custom_exchange_rate` | — |
| 前端自动刷新 | 打开应用按设置请求一次 | 设置项 | `src/core/setting.ts:43`、`src/stores/exchangeRates.ts` | — | 非后台轮询 |
| 汇率页 | 列表 + 手动更新 | 桌面 `/exchange_rate`；移动 `/exchange_rates` | `src/views/desktop/exchangerates/ListPage.vue`、`src/views/mobile/exchangerates/ListPage.vue` | — | 移动另设 `/exchange_rates/update` |
| 货币格式 | 160 种货币符号/小数位/单位 | 全局格式化 | `src/consts/currency.ts:6`、`src/lib/numeral.ts` | — | — |

**平台差异/限制**
- `user_custom` 作为 `data_source` 时完全离线，只用手工汇率；这是纯内网部署的推荐配置。
- 没有服务端汇率缓存表，也没有「历史汇率」快照表：交易保存时的汇率由前端计算并写入交易金额字段，事后不可追溯原始汇率。

### 4.8 导入

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 导入向导 | 5 步：选文件→定列→规则/脚本→校验→执行 | 桌面交易列表「导入」 | `src/views/desktop/transactions/import/ImportDialog.vue` | — | 移动端无入口 |
| 格式识别 | 前端 6 个分类、23 个可选项；后端 25 个预置 fileType 分支 | 向导第一步 | `src/consts/import_transaction.ts:15`、`pkg/converters/transaction_data_converters.go:33` | — | 另支持自定义 DSV/Excel |
| 列映射 | 手工映射到 14 个标准交易字段 | 向导第二步 | `src/views/desktop/transactions/import/tabs/ImportTransactionDefineColumnTab.vue` | — | 支持表头行开关 |
| 解析参数 | 时间格式/时区/小数符/千分位/坐标序/标签分隔符 | 第二步下方选项 | `pkg/converters/transaction_data_converters.go:109` | — | 全部透传到后端解析器 |
| 替换规则 | 条件+动作，可预览命中数 | 向导「规则」 | `src/lib/rule.ts:26`、`src/models/rule.ts` | — | 纯前端计算 |
| 自定义脚本 | JS 在 `sandbox="allow-scripts"` iframe 中跑 | 向导「脚本」标签 | `src/views/desktop/transactions/import/tabs/ImportTransactionExecuteCustomScriptTab.vue:32` | — | 可自动执行 |
| 导入预设 | 保存整套配置复用 | 桌面 `/presets/import/list` | `pkg/api/import_presets.go`、`src/views/desktop/presets/ImportPresetsListPage.vue` | `import_preset` | 数据以 MEDIUMBLOB 存 JSON |
| 预览与勾选 | 逐笔展示，可取消勾选、改类型 | 向导「校验数据」 | `src/views/desktop/transactions/import/tabs/ImportTransactionCheckDataTab.vue` | — | 2323 行，是导入最重的组件 |
| 异步执行 | 服务端分批落库，前端轮询进度 | `POST import.json` + `GET import/process.json` | `pkg/api/transactions.go:2945`、`:3109` | 全部交易相关表 | 进度按批返回 |
| 重复提交防护 | 同 `clientSessionId` 只处理一次 | 导入提交时 | `pkg/api/transactions.go:2966` | 内存 memo | 非内容级去重 |

**平台差异/限制**
- 只有桌面端有导入入口；移动端无 `ImportDialog` 引用（全仓 grep 无命中）。
- 去重是「防重复点击」而非「防重复数据」：**没有基于金额+时间+账户的内容级查重**，重复导入同一文件会产生重复流水。
- 自定义脚本与替换规则都在浏览器执行，服务端不感知，因此无法在 CLI 批量导入时复用。

### 4.9 导出

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 全量 CSV | 导全部交易为 CSV | `GET /api/v1/data/export.csv` | `pkg/api/data_managements.go:63` | `transaction` 等 | 分批 1000 条 |
| 全量 TSV | 同上，制表符 | `GET /api/v1/data/export.tsv` | `pkg/api/data_managements.go:68` | 同上 | — |
| 导出开关 | `enable_export` | 配置 | `conf/ezbookkeeping.ini:675` | — | 关闭后端点不注册 |
| 文件名 | 含客户端时区日期 | 导出响应头 | `pkg/api/data_managements.go:481` | — | — |
| 页面入口 | 数据管理页导出按钮 | 桌面 `/settings/user/data_management`；移动 `/user/data/management` | `src/views/desktop/users/DataManagementPage.vue:102` | — | 下拉选 csv/tsv |

**平台差异/限制**
- 仅两种导出格式；Excel、JSON、PDF 报表均无实现（`GetTransactionDataExporter` 只识别 `csv`/`tsv`）。
- 导出为单请求全量生成，无异步任务与断点续传；百万级数据需长时间占用连接。

### 4.10 用户与认证

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 注册 | 建号并签发令牌 | `/signup`；`POST /api/register.json` | `pkg/api/users.go:51` | `user` | 受 `enable_register` |
| 登录 | 用户名或邮箱 + 密码 | `/login`；`POST /api/authorize.json` | `pkg/api/authorizations.go:61` | `user`、`token_record` | 失败计数按 IP + 用户 |
| 2FA 启用 | 生成 secret + otpauth 二维码，确认 6 位码 | `/settings/user/two_factor`；移动 `/user/2fa` | `pkg/api/twofactor_authorizations.go:64`、`src/views/desktop/users/TwoFactorAuthPage.vue` | `two_factor` | secret 加密存储 |
| 2FA 登录 | 先发 require2FA 令牌，再验码换正式令牌 | `POST /api/2fa/authorize.json` | `pkg/api/authorizations.go:179` | `two_factor`、`token_record` | 同一 passcode 不可复用 |
| 恢复码 | 10 个一次性码，验证时标记 used | `POST /api/2fa/recovery.json` | `pkg/api/authorizations.go:291`、`pkg/services/twofactor_authorizations.go:166` | `two_factor_recovery_code` | 可重新生成 |
| OIDC 登录 | 跳转 provider，回调换令牌 | `/oauth2/login`、`/oauth2/callback` | `pkg/api/oauth2_authentications.go`、`pkg/auth/oauth2/provider/oidc/oidc_provider.go` | `user_external_auth` | 支持 PKCE |
| 第三方绑定 | 列表/绑定/解绑 | 用户安全设置页 | `pkg/api/user_external_auths.go`、`src/views/desktop/users/settings/dialogs/UnlinkThirdPartyLoginDialog.vue` | `user_external_auth` | — |
| 找回密码 | 邮件发重置链接（指向桌面路由） | `/forgetpassword`、`/resetpassword` | `pkg/api/forget_passwords.go`、`src/views/desktop/ForgetPasswordPage.vue` | `token_record`（reset 类型） | 可要求邮箱已验证 |
| 邮箱验证 | 邮件发验证链接 | `/verify_email` | `pkg/api/users.go:170`、`templates/email/verify_email.tmpl` | `user.email_verified` | 可强制登录前验证 |
| 会话管理 | 列表 + 单撤 + 全撤 | 桌面 `/settings/user/security`；移动 `/user/sessions` | `pkg/api/tokens.go:49`、`:301` | `token_record` | 显示设备与最后活跃 |
| API Token | 生成/吊销，含 IP 白名单 | 用户安全设置「API Token」 | `pkg/api/tokens.go:89`、`pkg/middlewares/api_token_ip_limit.go` | `token_record`（type=8） | 受 `enable_api_token` |
| 应用锁 | 6 位 PIN 加密本地数据；WebAuthn 解锁 | `/settings/application_lock`；移动 `/app_lock` | `src/views/desktop/settings/ApplicationLockPage.vue`、`src/lib/webauthn.ts` | 浏览器本地 | 与账号密码体系独立 |

**平台差异/限制**
- 移动端登录页有「忘记密码」Sheet，但重置链接仍指向 `/desktop#/resetpassword`；重置流程本质是桌面页面。
- 移动端无独立「注册验证邮箱」页，验证链接同样指向桌面路由（`pkg/services/users.go:25`）。
- 应用锁只保护本地已缓存的登录态，不是服务端能力；清浏览器数据即失效。

### 4.11 数据管理

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 数据统计 | 账户/交易/图片/标签等计数 | 数据管理页 | `pkg/api/data_managements.go:73` | 多表 count | 供清空前确认 |
| 清空全部 | 清所有业务数据，保留账号与设置 | 数据管理页「清空数据」 | `pkg/api/data_managements.go:162` | 全部业务表 | 事务性删除 |
| 清空交易 | 保留账户/分类/标签定义 | 数据管理页 | `pkg/api/data_managements.go:258` | `transaction` 系 | — |
| 按账户清空 | 单账户流水清零 | 账户页「清空交易」对话框 | `pkg/api/data_managements.go:298`、`src/views/desktop/accounts/list/dialogs/ClearAllTransactionsDialog.vue` | `transaction` | 同步重算余额 |
| 导出一致性备份 | 全量 CSV 导出作为备份载体 | 数据管理页 | `pkg/api/data_managements.go:63` | `transaction` | 无自动备份 |
| 设置云同步 | 应用设置存服务端并跨端拉取 | `/settings/cloud_sync` | `pkg/api/user_app_cloud_settings.go:30`、`pkg/models/user_app_cloud_setting.go` | `user_app_cloud_setting` | 可选字段白名单 |
| 浏览器缓存 | 缓存过期时间与一键清理 | `/settings/browser_cache` | `src/views/desktop/settings/BrowserCacheSettingPage.vue`、`src/lib/cache.ts` | IndexedDB/CacheStorage | 仅前端 |

**平台差异/限制**
- 移动端数据管理页提供清空与统计，导出按钮同样存在（`src/views/mobile/users/DataManagementPage.vue`）。
- **没有数据保留（retention）策略**、没有自动归档、没有定时备份任务；备份完全依赖用户手动导出。

### 4.12 AI 能力

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 文本识别 | 自然语言→交易草稿（账户/分类/标签按名匹配） | 桌面交易列表「AI 识别」；移动识别 Sheet | `pkg/api/large_language_models.go:46`、`src/components/mobile/AITextRecognitionSheet.vue` | `account`、`transaction_category`、`transaction_tag` | 需 `transaction_from_ai_text_recognition` |
| 图像识别 | 收据照片→交易草稿 | `POST /llm/transactions/recognize_receipt_image.json` | `pkg/api/large_language_models.go:152`、`src/components/mobile/AIImageRecognitionSheet.vue` | 同上 + 对象存储 | 需 `transaction_from_ai_image_recognition` |
| 提示词工程 | 三套独立提示词（文本/图像/图表），含字段级约束 | 模板目录 | `templates/prompt/transaction_text_recognition.tmpl`、`templates/prompt/receipt_image_recognition.tmpl`、`templates/prompt/insights_explorer_custom_chart.tmpl:1` | — | 提示词随代码发布 |
| 供应商适配 | 9 类 provider 统一接口 | 配置三处 LLM 段 | `pkg/llm/provider/large_language_model_provider.go`、`pkg/llm/provider/openai/`、`anthropic/`、`googleai/`、`ollama/`、`lmstudio/` | — | 三处可分别配不同模型 |
| 代码生成 | 自然语言→ECharts 脚本，返回 `{code, failureReason}` | Explorer 图表标签「AI 模式」 | `pkg/api/large_language_models.go:288`、`src/components/desktop/CustomChart.vue` | `insights_explorer.custom_chart_script` | 需 `insights_explorer_coding_assistant` |
| MCP Server | JSON-RPC 2.0，6 个方法 / 8 个工具 | `POST /mcp` | `cmd/webserver.go:244`、`pkg/mcp/mcp_container.go:66` | 交易相关表 | 需 `enable_mcp` |
| MCP 工具 | 查询账户/余额/分类/标签/汇率/流水 + 新增/删除交易 | MCP `tools/call` | `pkg/mcp/*_tool_handler.go` | 同上 | 工具级授权位图 |
| Agent Skill | SKILL.md 描述 + shell/powershell 脚本封装 REST | 仓库 `skills/` | `skills/ezbookkeeping/SKILL.md:1`、`skills/ezbookkeeping/scripts/ebktools.sh` | — | 供通用 Agent 直接调用 |
| 特性限制 | 4 类 AI 能力可被管理员禁用 | 用户特性限制位图 | `pkg/core/user_feature_restriction.go`、`conf/ezbookkeeping.ini:671` | — | 第 13/14/18/20 位 |

**平台差异/限制**
- AI 识别入口在移动端体验最完整（Sheet 式相机/相册），桌面端为对话框。
- AI 图表生成只在桌面 Explorer 出现。
- 所有 AI 能力默认关闭且需要外部 API Key，属于「🔒 需特定部署条件」；离线部署只能选 ollama / lm_studio。

### 4.13 多端体验

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 桌面壳 | Vuetify 应用 + 侧边导航 | `/desktop` | `src/DesktopApp.vue:1`、`src/desktop-main.ts` | — | 静态资源独立根目录 |
| 移动壳 | Framework7 应用 + 页面栈 | `/mobile` | `src/MobileApp.vue:1`、`src/mobile-main.ts` | — | 手势返回、Sheet |
| 路由 | 桌面 30 条 / 移动 47 条 | — | `src/router/desktop.ts:104`、`src/router/mobile.ts:129` | — | 桌面用 hash 路由 |
| 端切换 | 移动→桌面、桌面→移动 | 设置页 / 提示对话框 | `src/views/mobile/SettingsPage.vue:94`、`src/components/desktop/SwitchToMobileDialog.vue` | — | 记 localStorage 偏好 |
| PWA | manifest + SW 预缓存 + 三类运行时缓存 | 浏览器安装 | `vite.config.ts:153`、`src/sw.ts:1` | — | 缓存上限/时长可配 |
| 离线可读 | SW 缓存静态资源与图片，接口不缓存 | — | `src/sw.ts:1` | — | 断网不能记账 |
| 暗黑模式 | Light/Dark/Auto | 设置页 | `src/core/theme.ts:1`、`src/core/setting.ts:40` | — | 跟随系统 |
| 概览自定义 | 组件增删、排序、尺寸、参数 | `/overview/edit`、`/settings/overview_layout` | `src/lib/overview_layout.ts`、`src/stores/overview.ts` | 本地/云端设置 | 桌面移动两套布局 |
| 图表配色 | 自定义色板 | `/settings/chart_color_scheme` | `src/views/desktop/settings/dialogs/ChartColorSchemeDialog.vue` | 本地设置 | — |
| 字号 | 全局字体缩放 | `/settings/textsize`（移动） | `src/lib/ui/mobile.ts`（`setAppFontSize`） | 本地设置 | 桌面为浏览器缩放 |

**平台差异/限制**
- 桌面端独有页面：`/insights/explorer`、`/custom_icon/list`、`/presets/import/list`、`/settings/developer_tools`、`/exchange_rate`（合并页）、`/settings/user/*` 全部子页。
- 移动端独有页面：`/statistic/settings`、`/settings/textsize`、`/settings/filter/*`、`/user/sessions`、`/about`。
- 两套前端共享 `src/lib`、`src/stores`、`src/core`，但组件层完全不共享（`components/desktop` vs `components/mobile`），改一处 UI 通常要写两遍。

### 4.14 国际化与本地化

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 界面语言 | 25 个 json，运行时切换 | 语言选择按钮 | `src/locales/*.json`、`src/locales/helpers.ts` | 本地设置 | — |
| 语言检测 | 按浏览器语言自动选 | 启动时 | `src/lib/settings.ts`、`src/core/language.ts` | — | 可手动覆盖 |
| 服务端文案 | 邮件正文与标题本地化 | 发信时按用户语言 | `pkg/locales/en.go:19`、`pkg/locales/zh_hans.go` | `user.language` | 29 个 Go 文件（25 个语种文案） |
| 时区 | 139 个时区可选 | 设置页 | `src/consts/timezone.ts:10` | 本地设置 | 含 `Etc/GMT±N` |
| 日期格式 | 多套已知格式 + 自定义串 | 设置页 | `src/core/datetime.ts`、`src/lib/datetime.ts` | 本地设置 | 导入解析复用同一套 |
| 数字格式 | 小数点/千分位/本地数字字符 | 设置页 | `src/lib/numeral.ts`、`src/core/numeral.ts` | — | 影响金额展示与输入 |
| 货币格式 | 160 种货币符号与小数位 | 全局 | `src/consts/currency.ts:6` | — | — |
| 财政年度 | 自定义财年起止月 | 统计设置 | `src/core/fiscalyear.ts`、`src/components/desktop/FiscalYearStartSelect.vue` | 本地设置 | 影响年度维度聚合 |

**平台差异/限制**
- 翻译进度不均衡，README 的 badge 显示多数语种存在未翻译条目；`zh-Hans`/`en` 为完整基准。
- 服务端语言包与前端语言包是两套独立文件，新增语种需要同时改 `src/locales` 与 `pkg/locales`。

### 4.15 运维与部署

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 单二进制 | Go 编译产物 + 静态资源目录 | `ezbookkeeping server run` | `cmd/webserver.go:33`、`ezbookkeeping.go:34` | — | 前端产物在 `public/` |
| Docker | 多阶段构建，非 root 运行，暴露 8080 | `docker run -p8080:8080` | `Dockerfile:1`、`Dockerfile:53` | — | 挂载 `/ezbookkeeping` |
| 入口脚本 | 首次启动生成密钥/初始化目录 | 容器启动 | `docker/docker-entrypoint.sh` | — | — |
| 数据库迁移 | 启动时自动或 CLI 手动 | `database update` | `cmd/database.go:14`、`conf/ezbookkeeping.ini:76` | 全部表 | `auto_update_database` |
| 用户运维 | 22 个子命令（建号/改密/禁用/2FA/会话/导入/导出/校验） | `ezbookkeeping userdata <subcommand>` | `cmd/user_data.go:19` | `user`、`token_record` 等 | 无 Web 管理后台 |
| 定时任务 | 2 个 job，可 CLI 手动触发 | 内嵌 cron / `cron run --name` | `pkg/cron/cron_jobs.go:11`、`pkg/cron/cron_jobs.go:27`、`cmd/cron_jobs.go:15` | — | 多实例需去重 |
| 邮件 | SMTP 发验证/重置邮件；可发测试信 | 配置 `[mail]` + `utility send-test-mail` | `pkg/mail/mailer_container.go:19`、`cmd/utility.go:35` | — | 仅两封模板 |
| 存储后端 | 本地/S3/Minio/WebDAV | 配置 `[storage]` | `pkg/storage/storage_container.go:169` | — | 图片、头像、图标均走它 |
| 日志 | 控制台/文件，可切分与保留天数 | 配置 `[log]` | `conf/ezbookkeeping.ini:91`、`pkg/log/` | — | 请求日志与 SQL 日志可分开 |
| 反向代理 | 可信 CIDR 解析真实 IP | 配置 `trusted_proxy_ips` | `conf/ezbookkeeping.ini:506`、`cmd/webserver.go:108` | — | 影响限流准确性 |
| Unix Socket | 支持 socket 协议部署 | 配置 `protocol=socket` | `cmd/webserver.go:528` | — | 适合反代同机 |
| 健康检查 | `/healthz.json` | 探针 | `cmd/webserver.go:213`、`pkg/api/healths.go` | — | 无依赖检查 |

**平台差异/限制**
- 没有 Web 管理后台：用户管理只能走 CLI，多租户运营需自行封装。
- cron 为进程内调度，多副本部署时两个 job 都会被执行（`gocron` + in-memory 去重表不跨进程），需靠单副本或外部锁规避。
- 无 Prometheus/OpenTelemetry 指标暴露，可观测性依赖日志。

### 4.16 安全与隐私

| 功能点 | 行为描述 | 入口 | 实现文件 | 依赖数据表 | 备注 |
| --- | --- | --- | --- | --- | --- |
| 密码存储 | PBKDF2-HMAC-SHA256，10000 轮 | 注册/改密 | `pkg/utils/strings.go:240` | `user.password`、`user.salt` | 常数偏保守 |
| 敏感字段加密 | AES-GCM，密钥由 `secret_key` 派生 | 2FA secret、OAuth2 上下文 | `pkg/utils/strings.go:244` | `two_factor.secret` | 换 key 会解不开旧数据 |
| 令牌设计 | 加密令牌 + 服务端记录，非纯 JWT | 全站鉴权 | `pkg/services/tokens.go:720`、`pkg/models/token_record.go:9` | `token_record` | 支持按设备撤销 |
| 令牌作用域 | 8 种类型 + 4 种派生作用域 | 中间件 | `pkg/core/token_claims.go:28`、`:66` | — | 图片/图标用短时派生令牌 |
| 登录限流 | IP 与用户双维度失败计数 | 登录接口 | `pkg/api/authorizations.go:75`、`pkg/duplicatechecker/in_memory_duplicate_checker.go:106` | 内存 | 重启即清零 |
| 用户数据隔离 | 服务层按 uid 选库，查询强制带 uid | 全部业务服务 | `pkg/services/base.go:49`、`pkg/datastore/datastore_container.go:22` | — | 逻辑隔离，非物理分库 |
| 特性限制 | 20 类能力位图限制 | 注册默认 + CLI 调整 | `pkg/core/user_feature_restriction.go`、`cmd/user_data.go:124` | `user.feature_restriction` | 可做「只读成员」 |
| 请求可追踪 | 每请求 X-Request-Id | 全局中间件 | `pkg/middlewares/request_id.go`、`conf/ezbookkeeping.ini:38` | 日志 | 错误页展示 ID |

**平台差异/限制**
- 没有审计日志（谁在何时改了哪笔账），只有技术性请求日志；多用户场景下无法追责。
- `secret_key` 为空时仍可启动，但令牌与加密字段的安全性完全依赖该值，属于部署期必须人工干预的点。
- 登录失败计数存内存，多副本/重启后限流失效。

---

## 5. 端与平台能力差异矩阵

图例：✅ 支持｜❌ 不支持｜➖ 不适用

| 关键能力 | Web 桌面 | PWA（移动主屏） | 移动浏览器 | 桌面浏览器 | CLI | API |
| --- | --- | --- | --- | --- | --- | --- |
| 邮箱密码登录 | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| OIDC / OAuth2 登录 | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| 2FA 验证 | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| 应用锁（PIN/WebAuthn） | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| 记一笔（收入/支出/转账/余额调整） | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 交易批量操作 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 交易图片上传 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 地理位置 / 地图 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 导入向导（列映射/脚本/预设） | ✅ | ❌ | ❌ | ✅ | ✅（`userdata transaction-import`） | ✅ |
| 导出 CSV/TSV | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 统计图表（分类/趋势/资产） | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| Insights Explorer 自定义查询 | ✅ | ❌ | ❌ | ✅ | ➖ | ✅ |
| 自定义图表脚本 | ✅ | ❌ | ❌ | ✅ | ➖ | ➖ |
| AI 文本/图像识别 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| AI 生成图表脚本 | ✅ | ❌ | ❌ | ✅ | ➖ | ✅ |
| MCP Server | ➖ | ➖ | ➖ | ➖ | ➖ | ✅ |
| 自定义概览布局 | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| 暗黑模式 | ✅ | ✅ | ✅ | ✅ | ➖ | ➖ |
| 汇率查看/自定义 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 自定义图标上传 | ✅ | ❌ | ❌ | ✅ | ➖ | ✅ |
| 数据清空 | ✅ | ✅ | ✅ | ✅ | ➖ | ✅ |
| 用户管理（建号/禁用/2FA 重置） | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| 数据库迁移 | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |
| 定时任务手动触发 | ❌ | ❌ | ❌ | ❌ | ✅ | ❌ |

> 说明：ezBookkeeping 没有 App Store / Play Store 原生包，所谓「移动端」= 移动浏览器 + PWA 主屏安装；「桌面端」= 桌面浏览器访问 `/desktop`。因此 Web/PWA/移动浏览器/桌面浏览器四列共享同一后端，差异只来自两套前端代码。

---

## 6. 功能完备度统计

| 模块 | 功能点 | ✅ 完整 | 🚧 部分 | 🧪 实验/可选 | 🖥 仅特定端 | 💤 预留 | 🔒 需部署条件 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 交易记账核心 | 16 | 16 | 0 | 0 | 0 | 0 | 0 |
| 2 账户管理 | 13 | 13 | 0 | 0 | 0 | 0 | 0 |
| 3 交易分类 | 9 | 9 | 0 | 0 | 0 | 0 | 0 |
| 4 标签系统 | 7 | 7 | 0 | 0 | 0 | 0 | 0 |
| 5 模板与计划 | 8 | 7 | 0 | 1 | 0 | 0 | 0 |
| 6 统计分析与报表 | 13 | 12 | 0 | 0 | 1 | 0 | 0 |
| 7 多币种与汇率 | 9 | 7 | 1 | 1 | 0 | 0 | 0 |
| 8 导入 | 26 | 26 | 0 | 0 | 0 | 0 | 0 |
| 9 导出 | 6 | 4 | 0 | 1 | 0 | 1 | 0 |
| 10 用户与认证 | 18 | 16 | 0 | 2 | 0 | 0 | 0 |
| 11 数据管理 | 9 | 8 | 0 | 0 | 0 | 1 | 0 |
| 12 AI 能力 | 10 | 2 | 0 | 1 | 0 | 0 | 7 |
| 13 多端体验 | 11 | 9 | 0 | 0 | 2 | 0 | 0 |
| 14 国际化与本地化 | 8 | 8 | 0 | 0 | 0 | 0 | 0 |
| 15 运维与部署 | 14 | 13 | 1 | 0 | 0 | 0 | 0 |
| 16 安全与隐私 | 8 | 7 | 0 | 0 | 0 | 1 | 0 |
| **合计** | **185** | **164** | **2** | **6** | **3** | **3** | **7** |

> 口径说明：每行按「最主要限制」唯一归类，164+2+6+3+3+7 = 185，与第 3 节表格行数一致。
> 解读：整体落地度 88.6%（164/185）。🚧 只出现在两处——汇率无服务端缓存（7.4）、邮件无业务提醒（15.11）；🔒 全部集中在 AI 模块；🖥 集中在「只做了一端」的 3 项（自定义图表、Insights、导入）。

```mermaid
flowchart TB
    subgraph DONE["✅ 完整 164（16 模块合计）"]
        D1["1 交易记账 16"]
        D2["2 账户 13"]
        D3["3 分类 9"]
        D4["4 标签 7"]
        D5["5 模板计划 7"]
        D6["6 统计 12"]
        D7["7 汇率 7"]
        D8["8 导入 26"]
        D9["9 导出 4"]
        D10["10 认证 16"]
        D11["11 数据管理 8"]
        D12["12 AI 2"]
        D13["13 多端 9"]
        D14["14 国际化 8"]
        D15["15 运维 13"]
        D16["16 安全 7"]
    end
    subgraph PARTIAL["非完整项 21"]
        P1["🚧 汇率实时拉取 1"]
        P2["🚧 邮件提醒 1"]
        P3["🧪 配置开关控制 6"]
        P4["🖥 仅单端实现 3"]
        P5["💤 仅有字段 3"]
        P6["🔒 需 LLM Key 7"]
    end
    DONE --> SUM["185 项功能点"]
    PARTIAL --> SUM
```

> 图中 ✅ 分项之和 16+13+9+7+7+12+7+26+4+16+8+2+9+8+13+7 = 164；非完整项 1+1+6+3+3+7 = 21；合计 185。

## 7. 亮点功能拆解

### 7.1 多格式导入：25 种预置格式 + 列映射 + 规则 + 沙箱脚本

实现链路：

1. **格式注册**：格式清单在前端常量表里声明为 6 个分类、23 个可选项（`src/consts/import_transaction.ts:15`），每项带扩展名、子类型、是否支持多语言文档锚点。
2. **解析器分发**：前端把 `fileType` 传给 `POST /transactions/parse_import.json`，后端 `GetTransactionDataImporter` 用 25 个 `fileType` 分支分发到 17 个解析器包（`pkg/converters/transaction_data_converters.go:33`）。
3. **自定义格式**：非预置格式走 `custom` 包，由前端传入 12 项参数（文件类型/编码/列索引映射/类型名映射/表头行/时间格式/时区/小数分隔符/千分位/坐标分隔符与顺序/标签分隔符），后端 `CreateNewCustomTransactionDataImporter` 据此构造解析器（`pkg/converters/transaction_data_converters.go:109`）。
4. **规则引擎**：`applyImportTransactionReplaceRules` 在浏览器内存中按条件匹配并改写字段，支持仅对选中项生效（`src/lib/rule.ts:26`）。
5. **沙箱脚本**：用户在 CodeMirror 里写 JS，代码被 postMessage 到 `<iframe sandbox="allow-scripts">` 执行，结果回传主线程（`src/views/desktop/transactions/import/tabs/ImportTransactionExecuteCustomScriptTab.vue:32`）。这解决了「脚本要能跑但不能碰 DOM/cookie」的问题。
6. **预设复用**：整套配置（含脚本与规则文本）序列化为 JSON 存入 `import_preset.data`（MEDIUMBLOB），最多 16MB（`pkg/models/import_preset.go:5`、`:21`）。
7. **执行**：提交后服务端分批落库，前端轮询 `import/process.json` 拿进度，`clientSessionId` 防重复提交（`pkg/api/transactions.go:2945`、`:3109`）。

**对本项目的启示**：这套设计的核心价值不在「格式多」，而在「解析与映射解耦 + 脚本兜底」。Flutter 端 MVP 不必做 25 种格式，但应把「文件解析 → 字段映射 → 校验预览 → 提交」四段拆开，否则后期每加一种格式都要动主流程。

### 7.2 多源汇率：20 个官方源 + 用户覆盖，但无缓存

实现链路：

1. **数据源注册**：`InitializeExchangeRatesDataSource` 用 20 个 `else if` 把配置值映射到具体 datasource 实现（`pkg/exchangerates/exchange_rates_data_provider_container.go:26`）。
2. **统一抽象**：所有源实现 `ExchangeRatesDataProvider.GetLatestExchangeRates`，内部由 `CommonHttpExchangeRatesDataProvider` 负责 HTTP 请求、代理、TLS 跳过（`pkg/exchangerates/common_http_exchange_rates_data_provider.go:32`）。
3. **用户覆盖**：`user_custom_exchange_rate` 表存用户对某币种的自定义汇率，读取时与官方汇率合并；默认币种不可覆盖（`pkg/api/exchange_rates.go:47`）。
4. **前端展示**：汇率页列出全部币种，可逐条改；移动端单独一个更新页（`src/views/mobile/exchangerates/UpdatePage.vue`）。

**问题点（需注意的「宣传 vs 实现」差距）**：
- README 宣称 "automatic updates"，但**服务端没有汇率缓存表、没有 cron 预取**，`latest.json` 每次都实打实请求上游银行接口。断网或上游故障时汇率直接不可用。
- 没有历史汇率快照表：交易的折算金额在建单时由前端算好写入，事后无法回溯当时汇率。

### 7.3 AI 图表 + MCP：把 LLM 当「代码生成器」而非「黑盒计算器」

实现链路：

1. **生成**：`GenerateCodeHandler` 取用户的历史脚本 + 自然语言需求 + 一份 65 行的强约束系统提示词（限定只能用 ECharts 的 10 种 series、4 种 component，禁止函数与非序列化值），要求模型返回 `{code, failureReason}` 严格 JSON（`templates/prompt/insights_explorer_custom_chart.tmpl:1`、`pkg/api/large_language_models.go:288`）。
2. **落库**：脚本存 `insights_explorer.custom_chart_script`，随查询配置一起持久化。
3. **执行**：`CustomChart.vue` 把脚本与 `CustomChartTransaction[]`（已裁剪的交易数组）传入沙箱执行，拿回 ECharts option 交给 vue-echarts 渲染（`src/components/desktop/CustomChart.vue`）。
4. **MCP**：`/mcp` 用 JSON-RPC 暴露 6 个方法、8 个工具，工具集刻意区分「只读查询」与「写操作」两类，令牌可只授权部分工具（`pkg/mcp/mcp_container.go:66`、`pkg/api/tokens.go:512`）。
5. **Agent Skill**：`skills/ezbookkeeping/SKILL.md` + `ebktools.sh` 把 REST API 包装成 CLI 风格命令，让不支持 MCP 的 Agent 也能用（`skills/ezbookkeeping/scripts/ebktools.sh`）。

**关键洞察**：AI 不参与金额计算，只产出「可审查、可编辑、可回滚」的代码文本。这是把 LLM 引入财务软件的稳妥姿势——错误表现为图表不渲染，而不是账目算错。

### 7.4 两级账户与两级分类：用「层级」换「建模成本」

实现要点：

- 账户用 `parent_account_id` + `account_type`（单账户 / 多子账户）表达层级，`parent_account_id=0` 即一级（`pkg/models/account.go:11`、`:71`）。
- 分类同理用 `parent_id`，但额外用 `type`（收入/支出/转账）做正交约束（`pkg/models/transaction_category.go:13`）。
- 交易侧只有 `account_id` / `category_id` 两个外键，转账额外有 `related_account_id`，不引入闭包表或路径枚举（`pkg/models/transaction.go`）。
- 层级深度硬编码为 2：查询、余额汇总、统计分组的 SQL 都按「一级 + 二级」两段写死，代码简单但不可扩展。

**取舍**：两级足够覆盖「现金/银行卡 + 信用卡」和「餐饮 → 外卖」的常见粒度，避免了递归 CTE 与树形索引的复杂度。代价是用户想要三级分类时无解。

### 7.5 PWA + 自定义概览：把「首页」做成可组装的仪表盘

实现链路：

1. **布局模型**：`OverviewWidgetType` 定义 14 种组件（资产摘要、账户余额、月度进度、收支趋势、净资产趋势、分类排行、最近交易、交易日历、日历热力图等），每个组件声明自己需要的数据（`OverviewWidgetDataRequirement`），概览页据此批量预取（`src/core/overview_layout.ts:3`、`:20`）。
2. **编辑器**：桌面 `/overview/edit` 与移动 `/settings/overview_layout` 共用 `src/lib/overview_layout.ts` 的布局序列化逻辑，只是拖拽交互不同。
3. **持久化**：布局 JSON 存本地设置，并可通过应用设置云同步上传服务端（`src/stores/overview.ts`、`pkg/api/user_app_cloud_settings.go:30`）。
4. **PWA**：`src/sw.ts` 实现按 URL 前缀分流的缓存策略（静态资源 CacheFirst、图片 StaleWhileRevalidate、地图瓦片单独过期），并在 `vite.config.ts:153` 注册 manifest。

**注意**：Service Worker 只缓存静态资源与图片，**不缓存 API 响应**，所以离线可打开但不可记账。这不是「离线优先」架构。

---

## 8. 功能依赖与耦合分析

| 能力 | 强依赖 | 耦合强度 | 可剥离性 |
| --- | --- | --- | --- |
| 全部业务功能 | 关系型数据库（SQLite/MySQL/PG）、xorm schema | 极强 | 不可剥离；换存储需重写服务层 |
| 交易/账户/分类/标签/模板/统计 | 数据库 + 服务层单例（`pkg/services`） | 强 | 不可剥离，是本体 |
| 图片 / 头像 / 自定义图标 | 对象存储抽象（本地/S3/Minio/WebDAV） | 中 | 可退化为纯本地文件系统 |
| 汇率 | 外部银行 HTTP 接口 | 中 | 可剥离：切 `user_custom` 即纯手工；但交易折算会失去自动值 |
| 地图与地理位置 | 第三方瓦片服务（OSM/高德/百度/Google/天地图） | 中 | 可剥离：`map_provider` 留空即关闭，经纬度仍可存 |
| AI 文本/图像识别 | 外部 LLM API（OpenAI/Anthropic/Google/Ollama…） | 强（功能级） | 可完全剥离，不影响记账主流程 |
| AI 图表生成 | LLM API + 前端沙箱执行环境 | 强（功能级） | 可剥离，用户仍能手写脚本 |
| 自定义图表脚本 | 浏览器 iframe + ECharts | 中 | 可剥离（换原生图表组件） |
| MCP Server | 令牌体系 + 交易服务 + HTTP | 中 | 可剥离（`enable_mcp=false` 即不注册路由） |
| 邮件 | SMTP 服务器 | 中 | 可剥离，但会失去邮箱验证与找回密码 |
| OIDC/OAuth2 | 外部 IdP | 中 | 可剥离（默认关闭） |
| 定时任务 | 进程内 gocron + 数据库 | 中 | 可剥离为外部调度器 |
| PWA / 前端缓存 | 浏览器 Service Worker | 弱 | 可剥离 |
| 应用锁 | 浏览器 WebAuthn / IndexedDB | 弱 | 可剥离，纯前端特性 |
| 数据云同步 | 数据库 + 用户设置表 | 弱 | 可剥离 |

**MVP 可剥离清单（按剥离成本从低到高）**：
1. 应用锁、PWA、暗黑模式——纯前端，去掉不影响数据模型。
2. MCP、Agent Skill、API Token——独立路由分组，删掉不影响主流程。
3. AI 三件套——依赖外部 Key，且识别结果最终仍走「交易创建」这条主链路。
4. 自定义图表脚本——可先用固定图表类型替代。
5. 邮件（验证/找回密码）——单用户 MVP 可用 CLI 重置密码替代。
6. 多存储后端——只保留本地文件系统。
7. 多数据库——只保留 SQLite。
8. 多币种汇率——这是**最后**才该剥离的，因为它渗透进交易金额、账户余额、统计口径三处。

**不可剥离的核心耦合**：
- 「账户余额」是冗余字段，任何交易写操作都必须在同一事务里更新 `account.balance`（`pkg/services/transactions.go:2878`）。这意味着交易表与账户表永远绑死。
- 标签过滤依赖 `transaction_tag_index` 这张冗余表，删标签/删交易都要同步维护，漏一处就出现脏数据（因此才有 CLI 修复命令 `cmd/user_data.go:336`）。
- 统计接口实时聚合 `transaction` 大表，没有预聚合层，数据量一大就拖垮。

---

## 9. 对 where_my_money 的功能取舍建议

> 前提：where_my_money 是 Flutter 单机起步项目，`lib/` 目前只有 `main.dart`，无服务端。以下建议按「能否在纯本地 Flutter 内闭环」排序。

**P0（MVP 必须有，否则不成立为记账 App）**

1. **交易记账核心：收入 / 支出 / 转账 / 余额调整四类** — 这是记账的最小完备集。ezBookkeeping 用 `TransactionType` 枚举 + 单表表达，Flutter 端可用 sealed class + Drift 单表复刻。理由：少了转账，账户间挪钱就无法记账；少了余额调整，账户初始余额与对账差额无处安放。
   - 证据：`pkg/models/transaction.go:24`–`:27`。

2. **两级账户 + 9 类账户类型（至少保留现金/储蓄卡/信用卡/虚拟）** — 账户是交易的必要维度。两级层级用 `parentId` 字段即可，无需闭包表。
   - 证据：`pkg/models/account.go:11`、`:20`、`:71`。

3. **两级分类 + 预设分类导入** — 80 条内置预设能极大降低首次使用成本，比让用户从零建分类重要得多。类型约束（收入/支出/转账）必须在建模时就固定，后期改代价高。
   - 证据：`src/consts/category.ts:3`、`pkg/models/transaction_category.go:13`。

4. **账户余额的事务一致性** — 余额是冗余字段，必须在写交易时同事务更新，并提供「重算余额」的自愈入口。这是最容易埋雷的地方。
   - 证据：`pkg/services/transactions.go:2878`、`cmd/user_data.go:323`（`transaction-check`）。

5. **CSV 导出（全量）+ 手动备份** — 单机 App 没有服务端备份，导出是用户唯一的数据保险。优先于任何导入功能。
   - 证据：`pkg/api/data_managements.go:63`。

**P1（第二版，决定「好用」与否）**

6. **标签系统（标签组 + 标签 + 多标签过滤）** — 比自定义字段更轻，能覆盖「项目/场景/报销」等横切维度。注意标签过滤需要索引表，否则大列表会卡。
   - 证据：`pkg/services/transactions.go:3146`、`pkg/models/transaction_tag_index.go`。

7. **多格式导入（先做 3 种：自有 CSV、支付宝 CSV、微信 XLSX）** — 中文用户迁移成本主要在这两个支付平台。关键是把「解析 → 列映射 → 预览 → 提交」四段拆开，不要为每种格式写一条端到端流程。
   - 证据：`src/consts/import_transaction.ts:201`、`pkg/converters/alipay/`、`pkg/converters/wechat/`。

8. **统计：分类分布 + 收支趋势 + 净资产趋势** — 三种图表覆盖 80% 的查看诉求。ezBookkeeping 的 Insights Explorer 很强但属于「重度用户玩具」，MVP 不做。
   - 证据：`src/core/statistics.ts:20`、`:60`、`:86`。

9. **交易图片附件 + 地理位置** — 图片是「票据留存」刚需，地理位置的实用价值中等。二者都可后置到 P1 末。
   - 证据：`pkg/api/transaction_pictures.go`、`src/components/common/MapView.vue`。

10. **交易草稿自动保存** — 移动端输入长表单时极易中断，草稿能显著降低挫败感，实现成本低（本地表 + 定时写）。
    - 证据：`src/core/setting.ts:72`。

**P2（第三版及以后，或明确不做）**

11. **多币种 + 汇率** — 建议**推迟但不要砍**。一旦交易表落地时没有 `currency` 字段，后期加会污染所有历史数据的统计口径。做法：MVP 表结构预留 `currency` 与 `exchangeRate` 字段，UI 只显示默认币种；P2 再开多币种录入与汇率源。
    - 证据：`pkg/models/account.go`（`currency` 字段从第一版就存在）、`src/consts/currency.ts:6`。

12. **计划交易 / 模板** — 对「房租、订阅、工资」这类固定流水有价值，但纯本地 App 的计划生成需要处理「App 未启动时错过周期」的补算逻辑，复杂度不低。P2 再做，且只做「每月/每周」两种频率。
    - 证据：`pkg/models/transaction_template.go:24`、`pkg/services/transactions.go:765`。

**明确建议不做（至少 MVP 阶段）**：
- **AI 识别与 AI 图表**：依赖外部 Key、有隐私顾虑、错误率不可控，且对「记账效率」的提升不如「快速记一笔」的交互优化。
- **MCP / Agent Skill**：纯本地 App 无 HTTP 服务，除非未来做同步服务端。
- **自建服务端与多用户**：ezBookkeeping 的用户隔离、令牌体系、CLI 运维三件套是为「一个实例服务多人」设计的；where_my_money 若定位个人单机，这套成本完全不必付。
- **自定义图表脚本（沙箱 JS）**：Flutter 端执行用户 JS 的代价远高于 Web，收益却只服务极少数人。

---

## 附录 A 证据索引

### A.1 后端路由与入口

| 证据 | 说明 |
| --- | --- |
| `cmd/webserver.go:104` | `gin.New()` 创建路由 |
| `cmd/webserver.go:146` | `manifest.json` 静态文件（PWA） |
| `cmd/webserver.go:154` | `/mobile` 静态根 |
| `cmd/webserver.go:172` | `/desktop` 静态根 |
| `cmd/webserver.go:213` | `/healthz.json` 健康检查 |
| `cmd/webserver.go:244` | `/mcp` JSON-RPC 路由组 |
| `cmd/webserver.go:274` | `/api` 路由组（10 个非 v1 端点） |
| `cmd/webserver.go:326` | `/api/v1` 路由组（120 个端点） |
| `cmd/webserver.go:330` | tokens 端点（6 个） |
| `cmd/webserver.go:338` | users 端点（5 个） |
| `cmd/webserver.go:351` | 外部认证端点（3 个） |
| `cmd/webserver.go:358` | 应用设置云同步端点（3 个） |
| `cmd/webserver.go:363` | 2FA 端点（5 个） |
| `cmd/webserver.go:372` | data 端点（统计/清空/导出，6 个） |
| `cmd/webserver.go:383` | accounts 端点（9 个） |
| `cmd/webserver.go:394` | transactions 端点（27 个，含 4 个导入端点） |
| `cmd/webserver.go:419` | 导入端点分支（受 `EnableDataImport` 控制） |
| `cmd/webserver.go:426` | 交易图片端点（2 个） |
| `cmd/webserver.go:432` | 分类端点（8 个） |
| `cmd/webserver.go:442` | 标签组端点（6 个） |
| `cmd/webserver.go:450` | 标签端点（8 个） |
| `cmd/webserver.go:460` | 模板端点（8 个） |
| `cmd/webserver.go:470` | Insights Explorer 端点（7 个） |
| `cmd/webserver.go:479` | LLM 三端点（条件注册） |
| `cmd/webserver.go:498` | 自定义图标端点（4 个） |
| `cmd/webserver.go:506` | 导入预设端点（6 个） |
| `cmd/webserver.go:514` | 汇率端点（3 个） |
| `cmd/webserver.go:519` | 系统版本端点（1 个） |
| `cmd/webserver.go:528` | Unix Socket 监听分支 |
| `ezbookkeeping.go:34` | CLI 根命令与 6 个子命令 |

### A.2 数据模型

| 证据 | 说明 |
| --- | --- |
| `pkg/models/account.go:11` | `LevelOneAccountParentId = 0` |
| `pkg/models/account.go:18` | 9 类账户类型常量 |
| `pkg/models/account.go:29` | 资产类映射 |
| `pkg/models/account.go:64` | `AccountType`（单账户 / 多子账户） |
| `pkg/models/transaction.go:24` | 余额调整 |
| `pkg/models/transaction.go:25` | 收入 |
| `pkg/models/transaction.go:26` | 支出 |
| `pkg/models/transaction.go:27` | 转账 |
| `pkg/models/transaction.go:59` | 交易 DB 类型（5 种，转账拆两条） |
| `pkg/models/transaction_category.go:13` | 分类类型：收入/支出/转账 |
| `pkg/models/transaction_template.go:24` | 频率类型常量起点 |
| `pkg/models/token_record.go:9` | 令牌记录结构（不存明文） |
| `pkg/models/token_record.go:23` | MCP 令牌工具位图 |
| `pkg/models/import_preset.go:5` | 预设数据大小上限 |
| `pkg/models/import_preset.go:21` | 预设数据字段（含脚本与规则） |
| `pkg/models/two_factor.go:4` | 2FA secret 存储 |

### A.3 服务层

| 证据 | 说明 |
| --- | --- |
| `pkg/services/base.go:49` | `UserDataDB(uid)` —— 按 uid 选库 |
| `pkg/services/transactions.go:565` | 创建交易 |
| `pkg/services/transactions.go:637` | 批量创建交易 |
| `pkg/services/transactions.go:765` | 由计划模板生成交易 |
| `pkg/services/transactions.go:842` | 修改交易（含转转账分支） |
| `pkg/services/transactions.go:1649` | 账户间整批迁移 |
| `pkg/services/transactions.go:2878` | 更新账户余额（余额一致性核心） |
| `pkg/services/transactions.go:2986` | 查询条件构造 |
| `pkg/services/transactions.go:3146` | 标签过滤条件 |
| `pkg/services/transactions.go:3468` | 分类合法性校验 |
| `pkg/services/tokens.go:720` | 令牌创建 |
| `pkg/services/tokens.go:777` | 派生作用域令牌 |
| `pkg/services/twofactor_authorizations.go:22` | 恢复码数量 10 |
| `pkg/services/twofactor_authorizations.go:89` | TOTP 生成 |
| `pkg/services/twofactor_authorizations.go:187` | 恢复码生成 |
| `pkg/services/forget_passwords.go:17` | 重置链接固定指向 `/desktop#/resetpassword` |
| `pkg/services/users.go:25` | 验证链接固定指向 `/desktop#/verify_email` |
| `pkg/services/users.go:738` | 发送验证邮件 |
| `pkg/services/forget_passwords.go:86` | 发送重置邮件 |

### A.4 认证、安全与中间件

| 证据 | 说明 |
| --- | --- |
| `pkg/utils/strings.go:240` | PBKDF2 密码哈希（10000 轮 / 48 字节） |
| `pkg/utils/strings.go:244` | AES-GCM 加密敏感字段 |
| `pkg/core/token_claims.go:28` | 8 种令牌类型 |
| `pkg/core/token_claims.go:66` | 4 种派生令牌类型 |
| `pkg/core/user_feature_restriction.go:8` | 特性限制位图 |
| `pkg/middlewares/authorization.go:23` | 按 Header 鉴权 |
| `pkg/middlewares/authorization.go:28` | 按 Query 鉴权（图片/图标/地图） |
| `pkg/middlewares/authorization.go:104` | MCP 令牌鉴权 |
| `pkg/middlewares/api_token_ip_limit.go:11` | API Token IP 限流 |
| `pkg/duplicatechecker/in_memory_duplicate_checker.go:106` | 失败计数（登录限流底层） |
| `pkg/api/authorizations.go:75` | 登录前检查失败计数 |
| `pkg/auth/oauth2/oauth2_authentication.go:34` | OAuth2 provider 初始化 |
| `pkg/auth/oauth2/provider/oidc/oidc_provider.go` | OIDC provider 实现 |

### A.5 导入 / 导出 / 汇率

| 证据 | 说明 |
| --- | --- |
| `pkg/converters/transaction_data_converters.go:22` | 导出器（仅 csv/tsv） |
| `pkg/converters/transaction_data_converters.go:33` | 导入器分发（26 个分支） |
| `pkg/converters/transaction_data_converters.go:109` | 自定义格式导入器构造 |
| `src/consts/import_transaction.ts:15` | 导入格式清单起点 |
| `src/consts/import_transaction.ts:138` | 通用交换格式组 |
| `src/consts/import_transaction.ts:181` | 银行对账单格式组 |
| `src/consts/import_transaction.ts:201` | 支付 App 账单格式组 |
| `src/lib/rule.ts:26` | 替换规则引擎入口 |
| `src/views/desktop/transactions/import/tabs/ImportTransactionExecuteCustomScriptTab.vue:32` | 沙箱 iframe |
| `pkg/api/transactions.go:2594` | 自定义文件解析端点 |
| `pkg/api/transactions.go:2671` | 预置格式解析端点 |
| `pkg/api/transactions.go:2945` | 导入执行端点 |
| `pkg/api/transactions.go:3109` | 导入进度端点 |
| `pkg/api/data_managements.go:63` | CSV 导出 |
| `pkg/api/data_managements.go:481` | 导出文件名 |
| `pkg/exchangerates/exchange_rates_data_provider_container.go:26` | 汇率源初始化 |
| `pkg/exchangerates/common_http_exchange_rates_data_provider.go:32` | 实时拉取（无缓存） |
| `pkg/api/exchange_rates.go:35` | 最新汇率端点 |
| `pkg/api/exchange_rates.go:47` | 自定义汇率更新 |
| `pkg/api/exchange_rates.go:84` | 自定义汇率删除 |

### A.6 AI / MCP

| 证据 | 说明 |
| --- | --- |
| `pkg/api/large_language_models.go:46` | 文本识别 |
| `pkg/api/large_language_models.go:152` | 票据图像识别 |
| `pkg/api/large_language_models.go:288` | 代码生成 |
| `pkg/api/large_language_models.go:470` | 识别结果字段归一 |
| `pkg/llm/provider/large_language_model_provider.go` | 供应商统一接口 |
| `pkg/llm/provider/openai/openai_compatible_chat_completions_api_provider.go` | OpenAI 兼容实现 |
| `pkg/llm/provider/anthropic/anthropic_messages_api_provider.go` | Anthropic 实现 |
| `pkg/llm/provider/ollama/ollama_large_language_model_adapter.go` | 本地 Ollama 适配 |
| `templates/prompt/transaction_text_recognition.tmpl` | 文本识别提示词 |
| `templates/prompt/receipt_image_recognition.tmpl` | 图像识别提示词 |
| `templates/prompt/insights_explorer_custom_chart.tmpl:1` | 图表生成系统提示词（65 行强约束） |
| `pkg/mcp/mcp_container.go:66` | MCP 工具注册 |
| `pkg/mcp/mcp_container.go:76` | 8 个工具逐个注册 |
| `pkg/mcp/query_transactions_tool_handler.go:67` | 工具名 `query_transactions` |
| `pkg/mcp/add_transaction_tool_handler.go:55` | 工具名 `add_transaction` |
| `skills/ezbookkeeping/SKILL.md:1` | Agent Skill 定义 |
| `skills/ezbookkeeping/scripts/ebktools.sh` | API 命令行封装 |

### A.7 前端路由与视图

| 证据 | 说明 |
| --- | --- |
| `src/router/desktop.ts:104` | 桌面路由表起点 |
| `src/router/desktop.ts:113` | `/transaction/list` 含 12 个 query 参数 |
| `src/router/desktop.ts:131` | `/statistics/transaction` |
| `src/router/desktop.ts:152` | `/insights/explorer` |
| `src/router/desktop.ts:170` | `/` 子路由（设置页容器） |
| `src/router/desktop.ts:261` | `/overview/edit` |
| `src/router/mobile.ts:129` | 移动路由表起点 |
| `src/router/mobile.ts:173` | `/transaction/add` |
| `src/router/mobile.ts:318` | `/category/all`（移动分类 5 页起点） |
| `src/router/mobile.ts:373` | `(.*)` 兜底路由 |
| `src/core/statistics.ts:4` | 3 种分析类型 |
| `src/core/statistics.ts:20` | 分类图 3 种 |
| `src/core/statistics.ts:60` | 趋势图 3 种 |
| `src/core/statistics.ts:86` | 资产趋势图 5 种 |
| `src/core/statistics.ts:112` | 20 种图表数据 |
| `src/core/explorer.ts:52` | Explorer 条件字段（17 个） |
| `src/core/explorer.ts:125` | Explorer 操作符（14 个） |
| `src/core/explorer.ts:212` | Explorer 维度（35 个） |
| `src/core/explorer.ts:320` | Explorer 指标（38 个） |
| `src/core/explorer.ts:411` | Explorer 图表类型（19 种） |
| `src/core/overview_layout.ts:3` | 14 种概览组件 |
| `src/core/overview_layout.ts:20` | 组件数据需求枚举 |
| `src/core/setting.ts:38` | 应用设置结构（60+ 项） |
| `src/consts/currency.ts:6` | 160 种货币 |
| `src/consts/timezone.ts:10` | 139 个时区 |
| `src/consts/icon.ts:5` | 账户系统图标 |
| `src/consts/icon.ts:172` | 分类系统图标 |
| `src/consts/category.ts:3` | 支出预设分类 |
| `src/consts/category.ts:293` | 收入预设分类 |
| `src/consts/category.ts:372` | 转账预设分类 |
| `src/components/desktop/CustomChart.vue` | 自定义图表沙箱执行器 |
| `src/sw.ts:1` | PWA Service Worker |
| `vite.config.ts:153` | VitePWA 配置 |
| `src/core/theme.ts:1` | 主题枚举 |

### A.8 配置与部署

| 证据 | 说明 |
| --- | --- |
| `conf/ezbookkeeping.ini:5` | `[server]` |
| `conf/ezbookkeeping.ini:40` | `[mcp]` |
| `conf/ezbookkeeping.ini:42` | `enable_mcp = false` |
| `conf/ezbookkeeping.ini:47` | `[database]` |
| `conf/ezbookkeeping.ini:49` | `type = sqlite3` |
| `conf/ezbookkeeping.ini:78` | `[mail]` |
| `conf/ezbookkeeping.ini:91` | `[log]` |
| `conf/ezbookkeeping.ini:117` | `[storage]` |
| `conf/ezbookkeeping.ini:119` | `type = local_filesystem` |
| `conf/ezbookkeeping.ini:186` | `[ai]` |
| `conf/ezbookkeeping.ini:188` | `transaction_from_ai_text_recognition` |
| `conf/ezbookkeeping.ini:191` | `transaction_from_ai_image_recognition` |
| `conf/ezbookkeeping.ini:194` | `insights_explorer_coding_assistant` |
| `conf/ezbookkeeping.ini:199` | `[llm_text_recognition]` |
| `conf/ezbookkeeping.ini:292` | `[llm_image_recognition]` |
| `conf/ezbookkeeping.ini:385` | `[llm_coding_assistant]` |
| `conf/ezbookkeeping.ini:496` | `[cron]` |
| `conf/ezbookkeeping.ini:503` | `[security]` |
| `conf/ezbookkeeping.ini:506` | `trusted_proxy_ips` |
| `conf/ezbookkeeping.ini:537` | `enable_api_token` |
| `conf/ezbookkeeping.ini:543` | `max_failures_per_ip_per_minute = 5` |
| `conf/ezbookkeeping.ini:548` | `[auth]` |
| `conf/ezbookkeeping.ini:553` | `enable_oauth2_auth` |
| `conf/ezbookkeeping.ini:556` | `enable_two_factor` |
| `conf/ezbookkeeping.ini:565` | `oauth2_provider` |
| `conf/ezbookkeeping.ini:615` | `[user]` |
| `conf/ezbookkeeping.ini:617` | `enable_register` |
| `conf/ezbookkeeping.ini:626` | `enable_custom_icon` |
| `conf/ezbookkeeping.ini:632` | `enable_transaction_picture` |
| `conf/ezbookkeeping.ini:638` | `enable_scheduled_transaction` |
| `conf/ezbookkeeping.ini:671` | `default_feature_restrictions`（20 项说明） |
| `conf/ezbookkeeping.ini:673` | `[data]` |
| `conf/ezbookkeeping.ini:675` | `enable_export` |
| `conf/ezbookkeeping.ini:678` | `enable_import` |
| `conf/ezbookkeeping.ini:713` | `[map]` |
| `conf/ezbookkeeping.ini:779` | `[exchange_rates]`（20 家源说明） |
| `conf/ezbookkeeping.ini:802` | `data_source = euro_central_bank` |
| `conf/ezbookkeeping.ini:814` | `[developer]` |
| `Dockerfile:1` | 后端构建阶段 |
| `Dockerfile:21` | 前端构建阶段 |
| `Dockerfile:33` | 运行时镜像 |
| `docker/docker-entrypoint.sh` | 容器入口 |
| `cmd/database.go:14` | `database` 子命令 |
| `cmd/user_data.go:19` | `userdata` 子命令 |
| `cmd/cron_jobs.go:15` | `cron` 子命令 |
| `cmd/security.go:14` | `security` 子命令 |
| `cmd/utility.go:19` | `utility` 子命令 |
| `pkg/cron/cron_jobs.go:11` | 清理过期令牌任务（每日 0 点） |
| `pkg/cron/cron_jobs.go:27` | 生成计划交易任务（每 15 分钟） |
| `pkg/storage/storage_container.go:169` | 存储后端工厂 |
| `pkg/mail/mailer_container.go:19` | 邮件容器初始化 |
| `templates/email/verify_email.tmpl` | 邮箱验证邮件模板 |
| `templates/email/password_reset.tmpl` | 密码重置邮件模板 |
