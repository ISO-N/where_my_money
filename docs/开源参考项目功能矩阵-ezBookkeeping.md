# 开源参考项目功能矩阵文档：ezBookkeeping

> 阶段：第一轮架构与模块梳理 + 第二轮核心账务深挖 + 第三轮统计 / 多币种轻量深挖与 Android MVP 建议；尚未启动应用做实测。第二轮见第 3～5 节，第三轮见第 6～7 节。
> 分析日期：2026-12-16。资料范围仅为本地 `reference/ezbookkeeping/`，未使用外部官网、在线演示或其他版本补充结论。

**阅读口径**

- 文中源码路径均相对于 `reference/ezbookkeeping/`；例如 `cmd/webserver.go` 对应工作区中的 `reference/ezbookkeeping/cmd/webserver.go`。
- “源码体现”表示已核对相关声明、页面、路由或实现入口，不表示已完成端到端验收。具体计算口径、异常分支和兼容性在没有核实时均为「待源码/实测确认」。
- “配置条件”表示该能力受服务端开关、用户功能限制或外部服务配置影响。示例配置的默认值不代表任何已部署实例的实际状态。
- “桌面入口已见，移动端待源码/实测确认”只描述本轮证据覆盖范围，不据此断言移动端不支持。
- 本文按用户任务划分模块，不直接把后端包名当作产品菜单；同一页面可以承载多个二级模块。
- 第 1～2 节及其后的优先阅读清单保留第一轮记录；已解决的待确认问题，以第 3～6 节的具体源码证据为准。第 3～7 节中的“离线优先改造点”和 MVP 范围是面向新项目的设计建议，不表示参考项目已实现相应能力。

## 1. 项目基线与架构概览

### 1.1 项目基线

| 项目项 | 基于本地资料的结论 | 依据路径 / 证据 |
| --- | --- | --- |
| 项目名称与定位 | ezBookkeeping；README 将其定义为开源、可自行托管的个人财务应用，覆盖日常交易记录、数据导入、查询与分析。 | `README.md` 的 Introduction、Features。 |
| 本次参考快照 | 本地 Git HEAD：`80bd5626cbcb2e596504313fc00eae52e6f1d3ac`；提交日期为 2026-12-16；读取时参考仓库工作区无改动。本文结论绑定该本地快照。 | 在 `reference/ezbookkeeping/` 执行 `git log -1 --format='%H%n%cs%n%s'` 与 `git status --short`。 |
| 声明版本 | `package.json` 声明版本为 `2.3.0`。该值仅作为本地源码的版本标识，不能单独证明对应正式发布版或当前线上版本。 | `package.json` 的 `version`；`vite.config.ts` 从该文件注入前端版本。 |
| 应用形态 | 浏览器访问的 Web 应用，分别提供桌面和移动界面；具备 PWA 配置，可添加至主屏幕。服务端注册 `/desktop`、`/mobile` 和根入口。 | `README.md`；`src/desktop-main.ts`；`src/mobile-main.ts`；`src/router/`；`vite.config.ts`；`cmd/webserver.go`。 |
| 用户与业务数据归属 | 有用户注册、登录及个人资料能力；账户、交易、分类等模型包含 `Uid`，交易 API 从当前登录上下文取得用户标识。跨用户访问隔离的完整覆盖仍为「待源码/实测确认」。 | `pkg/models/user.go`；`pkg/models/account.go`；`pkg/models/transaction.go`；`pkg/api/transactions.go`。 |
| 开源协议 | 项目声明为 MIT，LICENSE 载明版权归属与许可文本；依赖许可证另有清单。 | `LICENSE`；`README.md` 的 License；`package.json` 的 `license`；`third-party-dependencies.json`。 |
| 平台与资源声明 | README 声明支持 Windows、macOS、Linux、FreeBSD，以及 x86、amd64、ARM，并提及家庭服务器、NAS、树莓派等场景。各组合的实际兼容性、性能与最低硬件要求为「待源码/实测确认」。 | `README.md` 的 Introduction、Features、Installation。 |

### 1.2 核心技术栈

下列版本均照录当前资料中的声明值，不代表已经安装、成功构建或经过兼容性测试。

| 层次 | 核心技术 / 声明版本 | 作用与证据路径 |
| --- | --- | --- |
| 服务端语言与 HTTP 层 | Go `1.27.4`；Gin `v1.12.0`；`urfave/cli/v3` | `go.mod` 声明工具链与依赖；`cmd/webserver.go` 创建 Gin 服务并注册 API；`ezbookkeeping.go`、`cmd/` 为进程与命令入口。 |
| 数据访问 | Xorm `v1.4.1`；SQLite、MySQL、PostgreSQL 驱动 | `pkg/datastore/datastore_container.go` 按配置建立数据库连接；`pkg/models/` 以 Xorm 标记描述持久化模型；`go.mod` 声明依赖。 |
| 前端基础 | Vue `3.5.44`、TypeScript `6.0.3`、Vite `8.3.5`、Pinia `4.1.0`、Axios `1.21.0` | `package.json`；`src/desktop-main.ts`、`src/mobile-main.ts` 初始化应用与状态；`src/lib/services.ts` 为前端请求层。 |
| 桌面界面 | Vuetify `4.3.1`、Vue Router `5.4.0` | `package.json`；`src/desktop-main.ts`；`src/router/desktop.ts`。桌面路由采用 Hash History。 |
| 移动界面 | Framework7 / Framework7 Vue `9.3.0` | `package.json`；`src/mobile-main.ts`；`src/router/mobile.ts`。移动端具有独立页面与路由定义。 |
| 图表、地图与脚本编辑 | ECharts `6.1.0` / vue-echarts；Leaflet `1.9.4`；Monaco Editor `0.57.0` | 依赖见 `package.json`；使用入口见 `src/desktop-main.ts`、`src/components/common/MapView.vue`、`src/views/desktop/insights/`、`src/views/desktop/transactions/import/`。 |
| 国际化与精确数值辅助 | vue-i18n、Moment / moment-timezone、decimal.js | 依赖见 `package.json`；语言资源见 `src/locales/`；日期、数字、货币类型见 `src/core/`。金额在后端交易模型中使用 `int64`；币种精度、舍入和跨币种换算口径为「待源码/实测确认」。 |
| PWA 与浏览器缓存 | vite-plugin-pwa、Service Worker、Workbox | `vite.config.ts` 配置 manifest 与 Service Worker 构建；`src/sw.ts` 定义缓存处理。现有证据不足以确认完整离线记账、离线写入队列和重连冲突处理，均为「待源码/实测确认」。 |
| 定时任务与日志 | gocron/v2、Logrus | `go.mod`；`pkg/cron/cron_container.go` 初始化进程内调度；`pkg/cron/cron_jobs.go` 定义令牌清理与计划交易生成；`pkg/log/` 实现日志。 |

### 1.3 主要外部依赖与中间件

这里区分运行时基础依赖、按配置选择的服务与代码库依赖；依赖清单中出现某个 SDK，不直接等同于需要部署相应中间件。

| 依赖项 | 使用边界与默认配置 | 依据路径 |
| --- | --- | --- |
| 关系型数据库 | 三选一：SQLite / MySQL / PostgreSQL；示例默认 `sqlite3`，文件为 `data/ezbookkeeping.db`。MySQL、PostgreSQL 方案需要相应数据库服务。 | `conf/ezbookkeeping.ini` 的 `[database]`；`pkg/datastore/datastore_container.go`。 |
| 图片与文件存储 | 支持本地文件系统、S3、MinIO、WebDAV；示例默认本地 `storage/`。头像、交易图片和自定义图标存在相应功能入口，具体对象组织方式为「待源码/实测确认」。 | `conf/ezbookkeeping.ini` 的 `[storage]`、`[user]`；`pkg/storage/`；`pkg/avatars/`；`pkg/api/transaction_pictures.go`；`pkg/api/user_custom_icons.go`。 |
| 邮件服务 | SMTP；示例默认关闭。邮件验证与密码重置有模板和处理入口，实际发送及送达情况为「待源码/实测确认」。 | `conf/ezbookkeeping.ini` 的 `[mail]`、`[auth]`、`[user]`；`pkg/mail/`；`templates/email/`。 |
| 第三方身份服务 | OAuth 2.0 可配置 OIDC、Nextcloud、Gitea、GitHub；示例默认关闭第三方认证，内部认证开启。实际绑定、自动注册和解绑限制为「待源码/实测确认」。 | `conf/ezbookkeeping.ini` 的 `[auth]`；`pkg/auth/oauth2/`；`pkg/api/oauth2_authentications.go`；`pkg/api/user_external_auths.go`。 |
| 汇率数据服务 | 提供多个央行数据源及用户自定义源；示例默认欧洲央行。前端有自动更新与缓存逻辑，不能据此承诺服务器持续定时同步、历史汇率存档或任意币种全覆盖。 | `conf/ezbookkeeping.ini` 的 `[exchange_rates]`；`pkg/exchangerates/`；`src/stores/exchangeRates.ts`。 |
| 地图服务 | 示例默认 OpenStreetMap；配置另列 Google、百度、高德、天地图和自定义瓦片等选项，部分方案需要凭据；有地图请求代理入口。 | `conf/ezbookkeeping.ini` 的 `[map]`；`src/components/common/MapView.vue`；`src/lib/map/`；`cmd/webserver.go`。 |
| 大语言模型服务 | 文本识别、票据图片识别、图表代码助手分别配置模型。工厂代码列出 OpenAI、兼容接口、Anthropic、OpenRouter、Ollama、LM Studio、Google AI 等适配；三项 AI 能力示例默认关闭。各模型实际可用性、准确率和调用成本为「待源码/实测确认」。 | `conf/ezbookkeeping.ini` 的 `[ai]`、`[llm_*]`；`pkg/llm/large_language_model_provider_container.go`；`pkg/llm/provider/`。 |
| MCP 客户端 / AI Agent | 服务端可对外提供 MCP HTTP 入口，示例默认关闭；仓库另提供 Agent Skill 与 Bash / PowerShell API 脚本。它们属于接入能力，不能据此推断存在独立聊天客户端。 | `conf/ezbookkeeping.ini` 的 `[mcp]`；`cmd/webserver.go`；`pkg/mcp/`；`skills/ezbookkeeping/`。 |
| 缓存、防重复提交与任务调度 | 本轮可见服务端设置缓存、二维码缓存与防重复提交使用内存方案，任务调度在应用进程内初始化。现有默认启动链未体现必须部署 Redis、消息队列或独立任务服务；多实例状态一致性为「待源码/实测确认」。 | `cmd/webserver.go`；`pkg/duplicatechecker/duplicate_checker_container.go`；`conf/ezbookkeeping.ini` 的 `[duplicate_checker]`、`[cron]`；`pkg/cron/cron_container.go`。 |

### 1.4 架构轮廓与主要目录职责

从已核对的服务入口和构建配置看，可将其概括为：**桌面 / 移动双前端，共用一个 Go 应用服务；该服务同时提供静态资源、业务 API、可选 MCP 和进程内定时任务。** 这是对当前源码组织的概括。

```mermaid
flowchart TD
    D[桌面 Web / Vue + Vuetify]
    M[移动 Web / Vue + Framework7 / PWA]
    A[Go / Gin：静态资源与业务 API]
    I[可选 MCP 接入]
    S[业务处理：API 与 Services]
    C[进程内定时任务]
    DB[数据库：SQLite / MySQL / PostgreSQL]
    FS[文件存储：本地 / S3 / MinIO / WebDAV]
    X[按配置使用：邮件 / 第三方认证 / 汇率 / LLM]
    D --> A
    M --> A
    I --> A
    A --> S
    C --> S
    S --> DB
    S --> FS
    S --> X
```

图中表示主要处理关系，不覆盖全部网络调用；地图组件还会依据配置访问地图服务或应用代理。依据：`cmd/webserver.go`、`cmd/initializer.go`、`pkg/cron/cron_jobs.go`、`pkg/datastore/`、`pkg/storage/`、`src/components/common/MapView.vue`。

| 目录 / 文件 | 已体现的架构职责 |
| --- | --- |
| `ezbookkeeping.go`、`cmd/` | 程序与 CLI 入口、系统初始化、Web 服务启动、路由注册、数据库和用户数据维护命令。 |
| `pkg/api/`、`pkg/middlewares/` | HTTP 请求处理、令牌认证和请求中间件；功能是否开放还受配置和用户功能限制影响。 |
| `pkg/services/` | 账户、交易、分类、标签、模板、用户设置等领域操作；具体业务约束需逐模块深入。 |
| `pkg/models/`、`pkg/datastore/` | 业务模型、请求 / 响应结构、Xorm 映射与数据库访问。当前初始化令 UserStore、TokenStore、UserDataStore 共用所配置数据库，不能仅凭命名认定它们是三个独立数据库。 |
| `src/router/`、`src/views/desktop/`、`src/views/mobile/` | 桌面和移动端的页面入口、导航和交互。两端入口存在差异。 |
| `src/views/base/`、`src/stores/`、`src/lib/services.ts` | 两端共享的页面逻辑、前端状态与服务端请求封装。 |
| `pkg/converters/`、`pkg/exchangerates/`、`pkg/llm/`、`pkg/mcp/` | 分别承载账单格式转换、汇率数据适配、模型服务适配和 AI 工具接入。 |

### 1.5 部署与配置方式

| 方式 | 资料体现的部署行为 | 依据路径 |
| --- | --- | --- |
| Docker 运行 | README 提供 `docker run -p8080:8080 mayswind/ezbookkeeping`。镜像多阶段构建 Go 二进制与前端资源，运行镜像包含配置、模板和 `public/`，默认以 UID/GID 1000 运行并启动 `server run`。README 明确生产使用需要持久化卷。 | `README.md`；`Dockerfile`；`docker/docker-entrypoint.sh`。 |
| 二进制运行 | 通过 `./ezbookkeeping server run` 或 Windows 对应命令启动，示例默认监听 8080。运行包的目录布局及各系统依赖需结合实际包验证。 | `README.md`；`cmd/webserver.go`；`conf/ezbookkeeping.ini`。 |
| 从源码构建 | README 要求 Go、GCC、Node.js、NPM；提供 Shell、Batch、PowerShell 打包脚本及 Docker 构建方式。本轮未执行构建。 | `README.md`；`build.sh`；`build.bat`；`build.ps1`；`Dockerfile`。 |
| Linux 服务 | 仓库提供 systemd 服务样例，以 `ezbookkeeping` 用户运行 `server run`，失败后重启。 | `etc/systemd/ezbookkeeping.service`。 |
| 服务与数据配置 | INI 配置包含 HTTP / HTTPS / Unix socket、根 URL、静态目录、数据库、文件存储等；有自定义配置文件路径入口。示例默认 HTTP、`0.0.0.0:8080`，数据库结构自动更新开启。 | `conf/ezbookkeeping.ini`；`cmd/initializer.go`；`cmd/webserver.go`；`docker/docker-entrypoint.sh`。 |

**当前不能据此确认的架构能力：** 原生 iOS / Android 安装包、完整离线写入及冲突合并、多副本高可用与分布式任务锁、跨节点缓存一致性、完整备份恢复流程及性能容量，均为「待源码/实测确认」。对应后续核查入口为 `README.md`、`src/sw.ts`、`src/lib/services.ts`、`pkg/cron/`、`pkg/duplicatechecker/`、`pkg/datastore/`、`cmd/user_data.go`。

## 2. 功能模块树：一级模块 → 二级模块

以下按用户视角列出源码已体现的功能入口与核心职责。“桌面 + 移动”仅指两端存在相应页面或组件，不表示所有选项完全一致；未逐项核实的两端差异仍为「待源码/实测确认」。

### 2.1 财务总览

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 01-01 总览指标与小组件 | 集中查看资产、账户余额、本月收支、阶段净收入与储蓄率、近期交易、分类支出排行及交易 / 计划交易日历等。 | 桌面 + 移动；可用组件分别定义。桌面还可见趋势、热力图等组件，完整对应关系及指标计算口径「待源码/实测确认」。 | `src/consts/overview_layout.ts`；`src/views/desktop/overview/widgets/`；`src/views/mobile/overview/widgets/`。 |
| 01-02 总览布局与组件设置 | 调整首页组件及布局，配置组件标题、显示账户、条目数等支持的选项。 | 桌面 + 移动；各组件可配置项由组件定义决定。 | `src/views/desktop/overview/LayoutEditorPage.vue`；`src/views/mobile/overview/LayoutEditorPage.vue`；`src/consts/overview_layout.ts`。 |

### 2.2 日常记账与账单查询

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 02-01 交易录入与维护 | 新增、查看、修改和删除交易；交易类型覆盖收入、支出、转账、余额调整，关联账户、金额、分类、标签、时间与备注。 | 桌面 + 移动；转账有来源与目标账户 / 金额字段。跨币种转账、余额更新和删除回退规则「待源码/实测确认」。 | `pkg/models/transaction.go`；`cmd/webserver.go` 的 transactions 路由；`src/views/base/transactions/TransactionEditPageBase.ts`；`src/views/desktop/transactions/list/dialogs/EditDialog.vue`；`src/views/mobile/transactions/EditPage.vue`。 |
| 02-02 账单列表、日历与图库 | 通过列表、日历和交易图库浏览账单，进入交易详情。 | 桌面 + 移动；各视图的分页、汇总与图库筛选细节「待源码/实测确认」。 | `src/views/base/transactions/TransactionListPageBase.ts` 的 `TransactionListPageType`；`src/views/desktop/transactions/ListPage.vue`；`src/views/mobile/transactions/ListPage.vue`。 |
| 02-03 搜索与组合筛选 | 按时间、交易类型、账户、分类、标签、金额与关键词缩小账单范围；请求模型还包含是否必须有图片的条件。 | 桌面 + 移动；标签包含 / 排除及关键词匹配有类型定义，条件组合的全部交互「待源码/实测确认」。 | `pkg/models/transaction.go`；`src/core/transaction.ts`；`src/views/base/transactions/TransactionListPageBase.ts`；`src/router/desktop.ts`。 |
| 02-04 批量录入与整理 | 批量新增、修改分类 / 账户 / 标签和批量删除，提高多笔账单整理效率。 | 批量新增对话框、分析页批量整理对话框及服务端接口已见；移动端同等入口「待源码/实测确认」。 | `src/views/desktop/transactions/list/dialogs/BatchAddDialog.vue`；`src/views/desktop/insights/dialogs/`；`cmd/webserver.go` 的 `add_batch`、`batch_update`、`batch_delete` 路由。 |
| 02-05 交易图片附件 | 上传、关联和查看交易凭证图片，处理未使用图片的清理请求。 | 桌面 + 移动；受 `enable_transaction_picture` 控制，示例开启；具体格式、压缩与生命周期「待源码/实测确认」。 | `pkg/api/transaction_pictures.go`；`pkg/models/transaction.go`；`src/views/base/transactions/TransactionEditPageBase.ts`；`conf/ezbookkeeping.ini` 的 `[user]`。 |
| 02-06 交易位置与地图 | 为交易附加地理位置，使用浏览器定位或地图交互辅助选点 / 查看。 | 桌面 + 移动共享位置逻辑；依赖浏览器权限与地图配置。定位精度及不同供应商兼容性「待源码/实测确认」。 | `src/views/base/transactions/TransactionEditPageBase.ts`；`src/components/common/MapView.vue`；`pkg/models/transaction.go`；`conf/ezbookkeeping.ini` 的 `[map]`。 |

### 2.3 财务账户与对账

这里的“账户”指现金、银行卡等资金载体，与登录用户账号区分。

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 03-01 账户与子账户管理 | 管理两级账户、账户类别、币种、图标、颜色、排序和显示 / 隐藏。 | 桌面 + 移动；模型列出现金、活期、信用卡、虚拟、负债、应收、投资、储蓄和定存等类别。类别存在不代表具有交易所接入或证券估值能力。 | `pkg/models/account.go`；`src/views/base/accounts/AccountListPageBase.ts`；`src/views/base/accounts/AccountEditPageBase.ts`；`src/views/desktop/accounts/`；`src/views/mobile/accounts/`。 |
| 03-02 余额、资产负债与信用卡信息 | 查看账户余额并管理初始 / 调整余额；按资产和负债类别汇总；记录信用卡账单日与额度。 | 桌面 + 移动；信用卡额度展示有组件设置，自动出账、还款提醒和利息计算「待源码/实测确认」。 | `pkg/models/account.go` 的资产负债分类与 `AccountExtend`；`src/views/base/accounts/AccountEditPageBase.ts`；`src/consts/overview_layout.ts`。 |
| 03-03 对账单与对账进度 | 查看账户交易对账单、未对账交易数量，并维护最近对账时间。 | 桌面 + 移动；当前证据指向对账单 / 时间进度能力。银行自动对账及逐笔勾销机制「待源码/实测确认」。 | `src/views/base/accounts/ReconciliationStatementPageBase.ts`；`src/views/desktop/accounts/list/dialogs/ReconciliationStatementDialog.vue`；`src/views/mobile/accounts/ReconciliationStatementPage.vue`；`cmd/webserver.go` 的 reconciliation 与 last_reconciled_time 路由。 |
| 03-04 账户交易迁移与清理 | 将某账户全部交易迁移至其他账户，或清空指定账户的交易。 | 桌面有迁移 / 清理对话框，移动有迁移页；具体币种约束、余额影响与清理后的恢复能力「待源码/实测确认」。 | `src/views/base/accounts/MoveAllTransactionsPageBase.ts`；`src/views/desktop/accounts/list/dialogs/MoveAllTransactionsDialog.vue`；`src/views/desktop/accounts/list/dialogs/ClearAllTransactionsDialog.vue`；`src/views/mobile/accounts/MoveAllTransactionsPage.vue`；`pkg/api/data_managements.go`。 |

### 2.4 分类、标签与自定义图标

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 04-01 两级交易分类与预设 | 管理收入 / 支出 / 转账分类及上下级结构，设置图标、颜色、排序和隐藏状态；通过预设辅助初始化分类。 | 桌面 + 移动；删除后已有交易的处理规则「待源码/实测确认」。 | `pkg/models/transaction_category.go`；`pkg/api/transaction_categories.go`；`src/views/desktop/categories/`；`src/views/mobile/categories/`。 |
| 04-02 标签与标签分组 | 维护标签及分组，用于给交易添加额外标记并支持检索和分析。 | 桌面 + 移动；标签、分组分别有接口，名称唯一性及分组约束「待源码/实测确认」。 | `pkg/models/transaction_tag.go`；`pkg/models/transaction_tag_group.go`；`pkg/api/transaction_tags.go`；`pkg/api/transaction_tag_groups.go`；`src/views/desktop/tags/`；`src/views/mobile/tags/`。 |
| 04-03 自定义图标管理 | 上传、排序和删除用户图标，为账户 / 分类提供个性化图标资源。 | 受 `enable_custom_icon` 控制，示例开启；管理入口见桌面，移动管理入口「待源码/实测确认」。 | `src/views/desktop/customicons/`；`pkg/api/user_custom_icons.go`；`pkg/models/account.go`、`pkg/models/transaction_category.go` 的 `IconType`；`conf/ezbookkeeping.ini` 的 `[user]`。 |

### 2.5 记账模板与计划交易

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 05-01 普通记账模板 | 保存常用交易字段，维护模板列表、排序和隐藏状态，并复用模板辅助录入。 | 桌面 + 移动；与计划模板共用交易模板模型，通过 `TemplateType` 区分。 | `pkg/models/transaction_template.go`；`pkg/api/transaction_templates.go`；`src/views/desktop/templates/`；`src/views/mobile/templates/`；`src/views/base/transactions/TransactionEditPageBase.ts`。 |
| 05-02 计划交易与周期生成 | 配置按日、周、月、年或每 N 天重复的交易模板，记录起止日期和时区，查看计划状态及日历，并由任务生成交易。 | 桌面 + 移动；用户创建开关与后台生成开关分别存在，示例均开启；任务定义每 15 分钟触发。停机补记、重复生成防护、时区边界和失败重试「待源码/实测确认」。 | `pkg/models/transaction_template.go`；`src/views/base/schedules/ScheduledTransactionListPageBase.ts`；`src/views/desktop/schedules/`；`src/views/mobile/schedules/`；`pkg/cron/cron_jobs.go`；`conf/ezbookkeeping.ini` 的 `[user]`、`[cron]`。 |

### 2.6 财务统计与自定义分析

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 06-01 分类与账户收支分析 | 按账户、一级 / 二级分类分析收入、支出与流入流出，提供图表、排序和筛选。 | 桌面 + 移动；分类图表定义包含饼图、条形图，雷达图标记为仅桌面。不同口径如何处理转账和余额调整「待源码/实测确认」。 | `src/core/statistics.ts`；`src/views/base/statistics/StatisticsTransactionPageBase.ts`；`src/views/desktop/statistics/TransactionPage.vue`；`src/views/mobile/statistics/TransactionPage.vue`。 |
| 06-02 收支与资产趋势 | 按支持的时间粒度查看收入、支出、净收入、净现金流、总资产、总负债和净资产的变化。 | 桌面 + 移动；统计类型与聚合类型有显式枚举，各组合受分析类型约束；跨币种折算及历史余额重建「待源码/实测确认」。 | `src/core/statistics.ts`；`pkg/api/transactions.go` 的统计处理入口；`cmd/webserver.go` 的 statistics、trends、asset_trends 路由。 |
| 06-03 自定义查询与数据表 | 在 Insights Explorer 中组合查询条件，保存探索配置，查看数据表并进行批量整理；支持查询配置导入 / 导出入口。 | 桌面入口已见，移动端「待源码/实测确认」；查询表达式的全部语义和数据规模限制「待源码/实测确认」。 | `src/views/desktop/insights/ExplorerPage.vue`；`src/views/desktop/insights/tabs/ExplorerQueryTab.vue`；`src/views/desktop/insights/tabs/ExplorerEditableDataTableTab.vue`；`pkg/models/explorer.go`；`pkg/api/explorers.go`。 |
| 06-04 自定义图表与脚本 | 为探索结果配置图表及自定义图表脚本，满足内置统计之外的展示需求。 | 桌面入口已见，移动端「待源码/实测确认」；脚本运行环境、可访问对象与资源限制「待源码/实测确认」。AI 生成脚本入口列于 09-03。 | `src/views/desktop/insights/tabs/ExplorerChartTab.vue`；`src/components/desktop/CustomChart.vue`；`src/models/explorer.ts`。 |

### 2.7 数据导入、导出与清理

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 07-01 多来源账单导入 | 解析并导入 ezBookkeeping 自有格式，以及 OFX、QFX、QIF、IIF、Camt.052 / .053、MT940、GnuCash、Firefly III、Beancount、随手记、支付宝、微信支付、京东金融等已注册来源。 | 受 `enable_import` 控制，示例开启；桌面导入流程已见，移动同等入口「待源码/实测确认」。导入的是文件数据，银行 / 支付平台实时直连同步「待源码/实测确认」。 | `pkg/converters/transaction_data_converters.go`；`pkg/converters/`；`src/views/desktop/transactions/import/ImportDialog.vue`；`conf/ezbookkeeping.ini` 的 `[data]`。 |
| 07-02 自定义 CSV / Excel 映射与处理 | 为自定义表格配置编码、字段映射、日期 / 金额等格式，通过规则或脚本处理导入数据，并在提交前检查和修正。 | 桌面入口已见，移动端「待源码/实测确认」；具体 Excel 格式、规则优先级、脚本执行边界「待源码/实测确认」。 | `pkg/converters/custom/`；`pkg/converters/transaction_data_converters.go`；`src/views/desktop/transactions/import/tabs/ImportTransactionDefineColumnTab.vue`；`src/views/desktop/transactions/import/tabs/ImportTransactionExecuteCustomScriptTab.vue`；`src/views/desktop/transactions/import/dialogs/BatchApplyRulesDialog.vue`。 |
| 07-03 导入预设管理 | 保存并复用文件类型、编码、数据映射、自定义脚本与替换规则等导入配置。 | 桌面管理入口已见，移动端「待源码/实测确认」；预设不等同于后台定时导入任务。 | `pkg/models/import_preset.go`；`pkg/api/import_presets.go`；`src/views/desktop/presets/ImportPresetsListPage.vue`。 |
| 07-04 导入进度与结果检查 | 在导入前检查记录、修正映射 / 数据，提交后查询已导入数量、总量和完成状态。 | 桌面流程和后台接口已见；部分失败回滚、重复文件检测、断点续传与取消语义「待源码/实测确认」。 | `src/views/desktop/transactions/import/tabs/ImportTransactionCheckDataTab.vue`；`src/views/desktop/transactions/import/ImportDialog.vue`；`pkg/models/transaction.go` 的 `TransactionImportResponse`；`cmd/webserver.go` 的 import / process 路由。 |
| 07-05 交易数据导出 | 将交易数据导出为 CSV 或 TSV 文件，便于后续处理或迁移。 | 桌面 + 移动；受 `enable_export` 控制，示例开启。当前导出不能直接认定为包含图片、配置及用户信息的完整备份，恢复完整性「待源码/实测确认」。 | `src/views/desktop/users/DataManagementPage.vue`；`src/views/mobile/users/DataManagementPage.vue`；`pkg/converters/transaction_data_converters.go`；`pkg/api/data_managements.go`；`conf/ezbookkeeping.ini` 的 `[data]`。 |
| 07-06 数据量查看与清空 | 查看个人数据统计，清空全部交易或全部用户业务数据，并提供密码确认交互。 | 桌面 + 移动；页面提示清空不可撤销。各类数据与文件的实际清理范围、保留期限及恢复路径「待源码/实测确认」。 | `src/views/base/users/DataManagementPageBase.ts`；`src/views/desktop/users/DataManagementPage.vue`；`src/views/mobile/users/DataManagementPage.vue`；`pkg/api/data_managements.go`。 |

### 2.8 多币种与汇率

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 08-01 多币种账户与金额展示 | 为财务账户设置币种、为用户设置默认币种，并在跨币种场景中提供金额与换算相关信息。 | 桌面 + 移动；支持转账来源 / 目标分别填写金额。币种覆盖、汇率采用时点、精度与舍入规则「待源码/实测确认」。 | `pkg/models/account.go`；`pkg/models/user.go`；`pkg/models/transaction.go`；`src/views/base/ExchangeRatesPageBase.ts`。 |
| 08-02 汇率查看、更新与自定义 | 查看最新汇率及更新时间，支持刷新、前端自动更新与缓存；使用自定义数据源时维护个人汇率。 | 桌面 + 移动；数据源由服务端配置选择，示例为欧洲央行。实时行情、历史汇率版本和自动后台定时抓取「待源码/实测确认」。 | `pkg/api/exchange_rates.go`；`pkg/exchangerates/`；`src/stores/exchangeRates.ts`；`src/views/desktop/exchangerates/`；`src/views/mobile/exchangerates/`；`conf/ezbookkeeping.ini` 的 `[exchange_rates]`。 |

### 2.9 AI 辅助与外部工具接入

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 09-01 文本识别记账 | 将文本提交给已配置模型，取得交易识别结果并辅助录入；提供剪贴板内容识别相关偏好。 | 桌面 + 移动；示例默认关闭，需配置文本模型。支持字段、批量识别细节、确认流程和准确率「待源码/实测确认」。 | `pkg/api/large_language_models.go`；`templates/prompt/transaction_text_recognition.tmpl`；`templates/prompt/batch_transaction_text_recognition.tmpl`；`src/components/mobile/AITextRecognitionSheet.vue`；`src/views/base/settings/AppCloudSyncPageBase.ts`；`cmd/webserver.go`。 |
| 09-02 票据图片识别记账 | 使用图片识别模型提取交易信息；桌面导入流程另有批量图片识别步骤。 | 桌面 + 移动；示例默认关闭，需配置图片模型。识别准确率、不同票据兼容性及多图重复处理「待源码/实测确认」。 | `pkg/api/large_language_models.go`；`templates/prompt/batch_receipt_image_recognition.tmpl`；`src/views/desktop/transactions/list/dialogs/AIImageRecognitionDialog.vue`；`src/views/desktop/transactions/import/tabs/ImportTransactionRecognizeImagesTab.vue`；`src/components/mobile/AIImageRecognitionSheet.vue`。 |
| 09-03 AI 图表代码助手 | 在自定义分析页面辅助生成图表脚本，减少用户手写代码的工作。 | 桌面入口已见，移动端「待源码/实测确认」；示例默认关闭，需配置代码助手模型。生成代码的校验与执行行为「待源码/实测确认」。 | `src/views/desktop/insights/ExplorerPage.vue`；`templates/prompt/insights_explorer_custom_chart.tmpl`；`pkg/api/large_language_models.go`；`conf/ezbookkeeping.ini` 的 `[ai]`、`[llm_coding_assistant]`。 |
| 09-04 MCP 工具访问 | 让外部 AI 客户端查询账户、余额、分类、标签、最新汇率和交易，并调用新增 / 删除交易工具。 | 当前容器注册 8 个工具；示例默认关闭。使用 MCP 令牌、IP 条件和工具启用范围；其他工具能力「待源码/实测确认」。 | `pkg/mcp/mcp_container.go`；`pkg/mcp/*_tool_handler.go`；`pkg/api/model_context_protocols.go`；`cmd/webserver.go` 的 `/mcp` 路由；`conf/ezbookkeeping.ini` 的 `[mcp]`。 |
| 09-05 API Token 与 Agent 脚本 | 生成 / 撤销 API Token，为外部脚本或 Agent 提供业务 API 接入；仓库附带 Bash、PowerShell API 工具脚本及 Agent Skill。 | API Token 生成示例默认关闭；它与普通登录令牌、MCP 令牌有区分。脚本完整命令、权限覆盖和 API 稳定性「待源码/实测确认」。 | `pkg/api/tokens.go`；`src/views/desktop/users/settings/dialogs/UserGenerateTokenDialog.vue`；`skills/ezbookkeeping/SKILL.md`；`skills/ezbookkeeping/scripts/ebktools.sh`；`skills/ezbookkeeping/scripts/ebktools.ps1`；`conf/ezbookkeeping.ini` 的 `[security]`。 |

### 2.10 用户账号与安全

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 10-01 注册、登录、邮箱验证与找回密码 | 建立用户账号，通过内部认证登录，完成邮箱验证和邮件密码重置，并支持退出登录。 | 两端有登录 / 注册页面；验证与重置页面见桌面路由，移动完整流程「待源码/实测确认」。受认证、注册、邮箱和 SMTP 配置影响；有按 IP / 用户计数的失败限流配置。 | `src/router/desktop.ts`；`src/router/mobile.ts`；`pkg/api/authorizations.go`；`pkg/api/users.go`；`pkg/api/forget_passwords.go`；`conf/ezbookkeeping.ini` 的 `[auth]`、`[user]`、`[security]`。 |
| 10-02 个人资料与密码维护 | 维护昵称、邮箱、头像、密码以及用户基础配置。 | 桌面 + 移动；头像依供应商配置使用内部存储或 Gravatar，相关操作还可能受用户功能限制。具体验证规则「待源码/实测确认」。 | `src/views/base/users/UserProfilePageBase.ts`；`src/views/desktop/users/UserBasicSettingPage.vue`；`src/views/desktop/users/UserSecuritySettingPage.vue`；`src/views/mobile/users/UserProfilePage.vue`；`pkg/api/users.go`；`conf/ezbookkeeping.ini` 的 `[user]`。 |
| 10-03 双因素认证与恢复码 | 启用 / 验证 / 关闭双因素认证，生成恢复码，并在登录时进行二次验证。 | 桌面 + 移动；服务实现使用 TOTP，配置默认允许该能力，不表示所有用户已启用。恢复码使用次数和异常流程「待源码/实测确认」。 | `pkg/services/twofactor_authorizations.go`；`pkg/api/twofactor_authorizations.go`；`pkg/models/two_factor_recovery_code.go`；`src/views/desktop/users/TwoFactorAuthPage.vue`；`src/views/mobile/users/TwoFactorAuthPage.vue`；`conf/ezbookkeeping.ini` 的 `[auth]`。 |
| 10-04 第三方登录与绑定管理 | 通过配置的 OAuth 2.0 / OIDC 等提供方登录，查询、绑定和解绑外部身份。 | 服务端路由和桌面安全设置入口已见；移动全部操作「待源码/实测确认」。示例默认关闭，实际跨账号冲突处理「待源码/实测确认」。 | `pkg/auth/oauth2/`；`pkg/api/oauth2_authentications.go`；`pkg/api/user_external_auths.go`；`src/views/desktop/users/UserSecuritySettingPage.vue`；`conf/ezbookkeeping.ini` 的 `[auth]`。 |
| 10-05 登录会话与令牌管理 | 查看登录会话、撤销指定会话 / 令牌、退出其他会话，并支持令牌刷新和过期清理。 | 桌面安全设置、移动会话页和后台接口已见；不同令牌类型的全部授权差异「待源码/实测确认」。 | `pkg/api/tokens.go`；`pkg/models/token_record.go`；`src/views/desktop/users/UserSecuritySettingPage.vue`；`src/views/mobile/users/SessionListPage.vue`；`pkg/cron/cron_jobs.go`。 |
| 10-06 应用锁与本机解锁 | 配置 PIN 应用锁，并在浏览器支持时启用 WebAuthn 解锁；路由检查登录与解锁状态。 | 桌面 + 移动；本轮证据体现前端本机状态和解锁控制。浏览器 / 设备兼容性、凭据迁移和丢失恢复「待源码/实测确认」。 | `src/views/base/settings/AppLockPageBase.ts`；`src/lib/userstate.ts`；`src/lib/webauthn.ts`；`src/router/desktop.ts`；`src/router/mobile.ts`。 |
| 10-07 交易可编辑范围 | 按用户设置限制可编辑交易的时间范围，包含全部、今日起、近期、当前周 / 月 / 年起及最近对账时间起等选项。 | 用户模型与资料设置逻辑已见；该限制对新增、修改、删除、批量操作和导入的实际覆盖「待源码/实测确认」。 | `pkg/models/user.go` 的 `TransactionEditScope`；`src/core/transaction.ts`；`src/views/base/users/UserProfilePageBase.ts`。 |

### 2.11 应用偏好、国际化与缓存

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 11-01 语言、时区与地区格式 | 设置界面语言、默认币种、日期 / 时间 / 数字格式、每周起始日及财年起始等地区偏好；为计划与统计提供时区相关配置。 | 桌面 + 移动；语言资源存在不代表每种语言全部翻译完成。时区与夏令时的全场景处理「待源码/实测确认」。 | `src/locales/`；`pkg/models/user.go`；`pkg/models/transaction_template.go`；`src/views/base/users/UserProfilePageBase.ts`；`src/views/base/settings/AppCloudSyncPageBase.ts`。 |
| 11-02 外观与记账偏好 | 设置深色模式、图表配色、金额显示、账户类别顺序、草稿自动保存、定位等选项；移动端另有文字大小设置。 | 桌面 + 移动，具体选项各有范围。草稿恢复和跨设备一致性「待源码/实测确认」。 | `src/views/base/settings/AppSettingsPageBase.ts`；`src/views/base/settings/AppCloudSyncPageBase.ts`；`src/views/desktop/settings/PreferencesSettingsPage.vue`；`src/views/mobile/settings/PreferencesSettingsPage.vue`；`src/views/mobile/settings/TextSizeSettingsPage.vue`。 |
| 11-03 应用设置云同步 | 选择可同步偏好项，在本机与服务端用户设置之间进行同步；设置项定义区分桌面和移动适用范围。 | 桌面 + 移动；这里明确指应用设置。同步方向、冲突处理、自动同步时机与版本兼容「待源码/实测确认」，不能推导出离线交易合并能力。 | `src/views/base/settings/AppCloudSyncPageBase.ts`；`pkg/models/user_app_cloud_setting.go`；`pkg/api/user_app_cloud_settings.go`；`src/views/desktop/settings/ApplicationCloudSyncSettingsPage.vue`；`src/views/mobile/settings/ApplicationCloudSyncSettingsPage.vue`。 |
| 11-04 浏览器缓存管理 | 管理图片、地图、汇率等本地缓存的保留策略与清理入口。 | 桌面 + 移动；Service Worker 与本地状态分别存在，缓存全量范围和离线数据可用性「待源码/实测确认」。 | `src/views/base/settings/AppBrowserCacheSettingPageBase.ts`；`src/views/desktop/settings/BrowserCacheSettingPage.vue`；`src/views/mobile/settings/BrowserCacheSettingPage.vue`；`src/sw.ts`；`src/stores/exchangeRates.ts`。 |

### 2.12 实例维护（部署维护者视角）

本一级模块补充自托管实例的维护职责；以下已确认入口为 CLI、配置或诊断页面，不能据此推断存在独立 Web 管理后台。

| 编号 / 二级模块 | 核心职责 | 入口与边界 | 依据路径 |
| --- | --- | --- | --- |
| 12-01 用户维护与功能限制 | 通过 CLI 创建、查询、启用 / 停用用户，维护密码、邮箱验证状态、会话和功能限制；配置可指定新注册用户的默认限制。 | `userdata` 命令与配置入口已见。角色管理、组织 / 家庭成员、共享账本与审批权限体系「待源码/实测确认」。 | `cmd/user_data.go`；`pkg/core/user_feature_restriction.go`；`pkg/models/user.go`；`conf/ezbookkeeping.ini` 的 `default_feature_restrictions`。 |
| 12-02 健康检查、日志与数据维护 | 提供健康检查接口、请求 / 查询 / 文件日志，以及数据库、定时任务和用户交易一致性检查等维护命令；桌面有开发工具页。 | 日志、CLI 和页面入口已见；健康检查覆盖范围、指标监控、审计追溯完整性与自动修复能力「待源码/实测确认」。 | `pkg/api/healths.go`；`cmd/database.go`；`cmd/cron_jobs.go`；`cmd/user_data.go`；`pkg/log/`；`src/views/desktop/settings/DeveloperToolsPage.vue`；`conf/ezbookkeeping.ini` 的 `[log]`。 |

**尚未列为已确认功能的常见能力**

本轮 README、路由和模型梳理尚未建立下列能力的完整证据链：预算编制 / 预警、多人共享账本 / 家庭协作、银行账户实时自动同步、投资行情与收益核算、企业级角色权限 / 审批，以及完整备份恢复。它们统一标记为「待源码/实测确认」，不据此判定“支持”或“不支持”。核查范围：`README.md`、`src/router/`、`pkg/models/`、`cmd/webserver.go`、`pkg/converters/`、`cmd/user_data.go`。

## 第一轮记录：后续最值得优先深入阅读的 5 个核心目录或文件

以下按下一轮细化功能矩阵的优先顺序排列。当前文件已可在参考目录访问；“深入阅读”指进一步追踪调用链和业务约束，而非再次仅检查目录名称。

| 优先级 | 核心目录 / 文件（工作区完整相对路径） | 优先理由与下一轮重点 |
| --- | --- | --- |
| 1 | `reference/ezbookkeeping/cmd/webserver.go` | 全部服务端路由与条件注册的主要入口。逐条建立“用户功能 → API → 认证方式 → 配置开关 → Handler”映射，核实普通登录、API、MCP 与图片访问的边界。 |
| 2 | `reference/ezbookkeeping/pkg/models/` | 明确领域实体和数据关系。优先阅读 `transaction.go`、`account.go`、`transaction_category.go`、`transaction_template.go`、`user.go`，核实金额精度、转账记录关联、两级结构、软删除、用户归属及计划规则。 |
| 3 | `reference/ezbookkeeping/pkg/services/` | 核实业务规则实际如何执行。优先阅读 `transactions.go`、`accounts.go`、`transaction_templates.go`，追踪余额变化、数据库事务、跨币种约束、计划交易生成、删除 / 迁移和批量操作的一致性。 |
| 4 | `reference/ezbookkeeping/src/router/` | 同时阅读 `desktop.ts` 与 `mobile.ts`，并沿页面引用深入；用于建立两端功能差异和登录 / 解锁导航矩阵，优先补齐导入、自定义分析、图标管理和用户安全流程的端侧证据。 |
| 5 | `reference/ezbookkeeping/pkg/middlewares/` | 优先阅读 `authorization.go` 并追踪令牌与限流检查。结合 `pkg/api/` 的用户功能限制判断、`pkg/core/user_feature_restriction.go`、`conf/ezbookkeeping.ini`，核实数据访问范围、不同令牌权限、IP 限制及功能禁用是否覆盖所有入口。 |

下一轮可在本矩阵上继续增加“具体操作 / 字段”“前置条件”“业务规则”“异常与限制”“两端差异”“实测结果”列；在证据补齐前，保留本文的「待源码/实测确认」标记。

## 3. 第二轮：核心数据模型与离线改造评估

### 3.1 范围、证据与结论边界

本轮沿用第一轮模块编号，覆盖 **02-01～02-04、03-01～03-04、04-01～04-02、05-01～05-02，共 12 个二级模块**。分析仍绑定第 1.1 节的本地快照。新项目目标为“离线优先，在线功能作为可选增强”；以下分别记录参考实现事实与改造建议。

直接核对的指定资料为 `pkg/models/transaction.go`、`account.go`、`transaction_category.go`、`transaction_tag.go`、`transaction_template.go`，以及 `pkg/services/transactions.go`、`accounts.go`、`transaction_categories.go`、`transaction_tags.go`、`transaction_templates.go`，并核对 `pkg/cron/cron_jobs.go` 和 `cmd/webserver.go`。服务文件实际采用复数命名。为确认校验分层与执行边界，补读对应 `pkg/api/` 文件、`pkg/models/transaction_tag_index.go`、标签分组模型与服务、`pkg/uuid/`、`pkg/datastore/database.go`、`pkg/utils/converter.go` / `datetimes.go`、`pkg/cron/cron_container.go` / `cron_job.go`、`pkg/duplicatechecker/` 和少量前端金额工具。

本轮未进行数据库故障注入、多实例并发或真实设备测试；“一个数据库事务”仅表示源码有相应事务边界，不等于已证实所有数据库隔离级别下的并发正确性。桌面 / 移动的完整交互一致性仍为「待源码/实测确认」。

**两个核心结论已由实现确认：**

- **账户余额是 `Account.Balance` 持久化字段，由记账操作在事务内执行增量更新。** `updateAccountBalance` 使用 SQL 表达式 `balance + delta`；普通账户读取并不每次聚合全部交易。对账单、历史资产余额另有按流水重建的查询，两者并存。依据：`pkg/models/account.go:76`；`pkg/services/transactions.go:2805`、`:2878`、`:106`、`:196`。
- **转账是关联双记录。** 对外交易类型为 Transfer=4；落库分别为 TransferOut=4、TransferIn=5，双方通过 `RelatedId` 互指，账户与金额在两条记录中交换。对外修改 / 删除以转出记录为入口。依据：`pkg/models/transaction.go:24`、`:59`；`pkg/services/transactions.go:565`、`:2148`；`pkg/api/transactions.go:1425`、`:2449`。

### 3.2 实体字段、主键与关联

下列五个主实体均有 `Uid`、`Deleted`、`CreatedUnixTime`、`UpdatedUnixTime`、`DeletedUnixTime`；时间戳为 Unix 秒。`Deleted=true` 与 `DeletedUnixTime` 是软删除标记，`Hidden` 是独立的显示 / 使用状态。多个删除分支仅更新删除标记和删除时间，**不能假设删除一定推进 `UpdatedUnixTime`**。依据：下表模型；`pkg/services/transactions.go:1898`；`pkg/services/accounts.go:673`；`pkg/services/transaction_categories.go:362`；`pkg/services/transaction_tags.go:378`；`pkg/services/transaction_templates.go:238`。

| 实体 / 主键 | 关键字段与业务含义 | 外键式关联、特殊约束与源码 | 离线建模判断（建议） |
| --- | --- | --- | --- |
| 交易 `Transaction` / `TransactionId int64` | `Type`；`CategoryId`；`AccountId`；`TransactionTime`；`TimezoneUtcOffset`（分钟）；`Amount int64`；`RelatedId`、`RelatedAccountId`、`RelatedAccountAmount int64`；`HideAmount`、`Comment`、经纬度、`CreatedIp`、`ScheduledCreated`。 | `AccountId → Account`；`CategoryId → TransactionCategory`，余额调整例外为 0；转账 `RelatedId → 配对 Transaction`，`RelatedAccountId → 对方 Account`。交易本身不存币种，币种由账户决定；没有持久化模板 ID / 计划发生键。模型声明 `(Uid, TransactionTime)` 唯一，包含已软删除行。`pkg/models/transaction.go:127`。 | 将一次业务交易作为原子变更单元；若保留双记录，必须成组同步。币种与金额应绑定，计划生成需补充来源与发生标识。 |
| 财务账户 `Account` / `AccountId int64` | `Category`（九类资金载体）；`Type`（Single=1、MultiSubAccounts=2）；`ParentAccountId`；`Name`、图标、颜色、排序；`Currency` 三字符；`Balance int64`；`Comment`；`Extend` BLOB；`Hidden`。 | `ParentAccountId → Account`，顶层为 0；组合父账户不直接记账。`Extend` 含 `LastReconciledTime`、`CreditCardStatementDate`、`CreditCardLimit int64`。`pkg/models/account.go:17`、`:68`、`:76`、`:99`。 | 余额可保留为本地可重建投影；同步交易 / 操作后计算余额，避免把不同设备的余额字段直接覆盖合并。Extend 中的进度与信用卡元数据应分字段处理冲突。 |
| 分类 `TransactionCategory` / `CategoryId int64` | `Type`：Income=1、Expense=2、Transfer=3；`ParentCategoryId`；名称、图标、颜色、排序、备注、`Hidden`。 | `ParentCategoryId → 同实体`，顶层为 0；交易使用二级分类，类型须匹配。`pkg/models/transaction_category.go:19`；`pkg/services/transactions.go:3468`。 | 本地维护两级树及引用索引；父子移动、删除、交易类型更改不能只做无条件字段覆盖。 |
| 标签 `TransactionTag` / `TagId int64` | `TagGroupId`（0 为未分组）、名称、排序、`Hidden`。 | `TagGroupId → TransactionTagGroup`；与交易为多对多，借助 `TransactionTagIndex`，不是交易行里的标签数组。名称在同一用户存活标签中检查重复，不按分组区分。`pkg/models/transaction_tag.go:4`；`pkg/services/transaction_tags.go:195`、`:295`；`pkg/api/transaction_tags.go:84`。 | 标签关联作为集合或独立关系同步，明确并发添加 / 移除规则；离线重名标签要有合并或冲突决策。 |
| 模板 `TransactionTemplate` / `TemplateId int64` | `TemplateType`（Normal=1、Schedule=2）；名称；交易 `Type`；分类、来源账户、`Amount`、目标账户、`RelatedAccountAmount`；`TagIds` CSV；备注、隐藏金额、排序、`Hidden`；`ScheduledFrequencyType`、`ScheduledFrequency` CSV、起止 Unix 时间指针、`ScheduledAt`、时区名与偏移。 | 与账户 / 分类 / 标签是逻辑引用；模板类型与交易类型是两个字段。没有“上次已生成时间”或 occurrence 游标。`ScheduledAt` 为 UTC 日内调度分钟槽，由时区计算，不是 API 让用户任填的时分。`pkg/models/transaction_template.go:42`；`pkg/api/transaction_templates.go:565`；`pkg/utils/datetimes.go:403`。 | 模板只存规则，不当作已入账交易。标签 CSV 可改为关系集合；计划规则版本、生成历史和发生键需要另建。 |

补充关联实体：`TransactionTagIndex` 有独立 `TagIndexId` 主键、`Uid`、`TransactionId`、`TagId`、冗余 `TransactionTime` 和同样的软删除 / 三时间字段；转账标签主要绑定转出记录，查询通过 `transaction_id` 或 `related_id` 找到。`TransactionTagGroup` 有 `TagGroupId`、名称、排序、用户归属与软删除字段；它没有 Hidden 字段。依据：`pkg/models/transaction_tag_index.go:4`；`pkg/models/transaction_tag_group.go:4`；`pkg/services/transactions.go:3146`。

以上“关联”是源码中的 ID 引用与服务校验。所列模型标签未声明数据库外键约束；实际建表 DDL、历史迁移后的外键及数据库端级联行为为「待源码/实测确认」，不能把逻辑关联当成已验证的数据库 FK。

| 主键生成对象 | 当前实现 | 对离线的影响 |
| --- | --- | --- |
| Account、Transaction、Category、Template；单个 Tag | 服务分别调用 `GenerateUuid` / `GenerateUuids`，类型码依次为 2、3、4、7、5；转账一次分配两个交易 ID，标签关联另分配类型 6。不是数据库自增主键。`pkg/uuid/uuid_type.go:8`；上述 `pkg/services/` 创建函数。 | 现有 ID 在服务端生成，客户端离线新增需改为可独立生成、可跨设备合并的全局标识；不能仅沿用单台服务器配置。 |
| 当前内置生成器 | 拼接 63 bit：Unix 秒 32 + 实体类型 4 + 配置 server ID 8 + 序列 19；使用进程内原子序列与服务器当前时间。服务发现分配数量不足时返回 `ErrSystemIsBusy` 等错误。`pkg/uuid/internal_generator.go:73`；`pkg/services/transactions.go:565`。 | 需要处理设备身份、重装与时钟变化；具体采用 UUID、其他全局 ID 或兼容映射属于新项目设计决策，待设计确认。 |
| 批量新增 Tag 的实际分支 | `CreateTags` 使用 `UUID_TYPE_TAG_INDEX`（6）为新增 TagId 分配值，与单个新增 Tag 使用的类型 5 不同。`pkg/services/transaction_tags.go:266`。 | 这是已见源码差异，不据此推断已有冲突；设计意图、历史兼容与影响「待源码/实测确认」。 |

### 3.3 金额精度、时间顺序与一致性

| 项目 | 已核实的约定 / 边界 | 依据 |
| --- | --- | --- |
| 金额统一尺度 | 存储整数按 **100 倍**解释：`12345 → 123.45`、`100 → 1.00`。前端 `AMOUNT_FACTOR=100`，后端文本转换按 `integer*100+decimals`。本轮证据是统一两位尺度，不能描述为按每个币种 ISO 小数位动态存储。 | `src/consts/numeral.ts:3`；`src/lib/numeral.ts:331`；`pkg/utils/converter.go:106`、`:116`。 |
| API 与舍入边界 | 交易请求 `sourceAmount` / `destinationAmount` 已是缩放后的整数；账户余额响应及部分金额返回原始整数的字符串。后端 `ParseAmount` 对超过两位小数报错；前端 `parseAmount` 对超过两位截取前两位。不能概括为全链路统一四舍五入。 | `pkg/models/transaction.go:165`；`pkg/models/account.go:248`；`pkg/utils/converter.go:116`；`src/lib/numeral.ts:379`。 |
| 金额范围 | 单笔验证范围为 `[-999999999999999, 999999999999999]`；允许 0，普通收支的验证器支持有符号整数。转账另要求双方金额非负；同币种必须相等，跨币种各填各的整数金额。账户累计余额按 int64 边界守卫，没有在余额更新函数中要求余额非负。 | `pkg/models/transaction.go:14`；`pkg/validators/transaction_amount.go`；`pkg/services/transactions.go:2634`、`:2878`。 |
| 聚合精度 | 对账单、部分收支 / 流入流出聚合用 `big.Int`；账户落库余额仍是 int64。大整数结果不宜在新项目中直接转换成 JavaScript Number。 | `pkg/services/transactions.go:106`、`:2188`、`:2303`；`pkg/models/account.go:76`。 |
| 交易时间不是普通毫秒值 | `TransactionTime = Unix秒*1000 + 秒内顺序`，秒内范围 0～999；解码除以 1000。依靠用户 + 时间唯一索引，在同秒冲突后查最新序号重新插入；新转账配对记录占相邻序号。已删除行仍参与占位。 | `pkg/utils/datetimes.go:520`；`pkg/models/transaction.go:127`；`pkg/services/transactions.go:2699`。 |
| 事务与并发边界 | `DoTransaction` Begin → 回调 → 出错 Rollback / 成功 Commit；转账两行、标签关系与余额变动放在同一事务。PostgreSQL 插入重试另外使用 savepoint。已检查的修改 WHERE 主要为主键 + uid + deleted，没有实体版本 CAS。实际隔离、并发修改时旧值重读与余额差值的正确性「待源码/实测确认」。 | `pkg/datastore/database.go:42`、`:72`；`pkg/services/transactions.go:631`、`:897`、`:1099`、`:1920`。 |

### 3.4 服务端强耦合点与改造优先级

下表为**基于已见依赖提出的新项目建议**，不是参考项目的现有同步方案。“纯本地可做”指业务能力可迁入本地实现，不代表原来的 Web 客户端已支持离线写入。同步不是完成本地记账的前置条件。

| 耦合点 / 优先级 | 参考实现依赖与证据 | 离线优先建议与保留边界 |
| --- | --- | --- |
| P0：身份与数据空间 | API 从 `GetCurrentUid()` 获取用户并读取服务端用户设置，服务通过 `UserDataDB(uid)` 定位数据；编辑时间范围在 API 层判断。`pkg/api/transactions.go:1260`、`:1425`；`pkg/services/base.go`。 | **纯本地可做 + 需改写同步模型**：先建立本地账本 / 所有者身份和本地领域校验，在线账号作为可选绑定；同步后仍保持数据隔离。编辑限制在本地的信任语义待产品设计确认。 |
| P0：主键与全局排序 | ID 依赖服务器时钟 / server ID；用户内 TransactionTime 唯一依赖数据库分配秒内槽。`pkg/uuid/internal_generator.go`；`pkg/services/transactions.go:2699`。 | **需改写同步模型**：离线全局 ID；把业务发生时间、稳定排序键、同步版本分开，不能把时间槽当作操作幂等键。 |
| P0：双流水与余额原子性 | 两行转账和双方余额在同一服务端数据库事务内写入。`pkg/services/transactions.go:565`、`:842`、`:1898`。 | **纯本地可做 + 需改写同步模型**：本地事务完成完整业务命令；同步同一逻辑交易的完整修订，余额由已接受流水重建 / 增量投影。避免分别同步并覆盖账户余额与两条流水。 |
| P0：重试、删除与冲突 | 新增交易 API 使用 ClientSessionId + 防重复缓存；已见内存实现；软删除不保证推进 UpdatedUnixTime，修改没有显式版本条件。`pkg/api/transactions.go:1365`；`pkg/duplicatechecker/in_memory_duplicate_checker.go`；`pkg/services/transactions.go:1099`、`:1898`。 | **需改写同步模型**：持久化 operation ID、待同步队列、删除墓碑及修订版本；重复投递只记账一次；明确修改 / 删除竞争和余额重放规则。仅比较客户端更新时间不足以承载这些规则。 |
| P0：引用检查与批量变更 | 账户 / 分类 / 标签删除在数据库事务内检查当前引用；迁移直接批量改 AccountId / RelatedAccountId。`pkg/services/accounts.go:673`；`pkg/services/transaction_categories.go:362`；`pkg/services/transaction_tags.go:378`；`pkg/services/transactions.go:1649`。 | **需改写同步模型**：明确“设备甲删对象、设备乙离线引用”的合并策略，采用墓碑保留、拒绝变更或显式修复之一；迁移同步成有范围 / 版本的业务操作，不能只靠若干行的最终覆盖值。 |
| P0：计划生成 | 由服务器常驻 cron、服务器当前时间与时区数据库触发；模型无发生键 / 已执行游标。`pkg/cron/cron_jobs.go:23`；`pkg/services/transactions.go:765`、`:3207`。 | **纯本地可做 + 需改写同步模型**：本地计算到期计划，持久化发生键、执行状态和补记区间；多设备 / 可选云任务共享同一发生键。应用关闭期间由谁执行、如何补记，待产品与平台验证。 |
| P1：查询与对账聚合 | 过滤、转账去重、对账流水重建在 SQL / Go 服务实现。`pkg/services/transactions.go:106`、`:2986`、`:3146`。 | **纯本地可做**：移植过滤、索引与汇总；同步后的投影应可校验 / 重建。离线数据尚未收齐时，界面区分本地可见数据与完整同步状态。 |
| P1：外部增强 | 本轮跨币种转账写账链只使用双方输入金额，未调用在线汇率；汇率服务是另一条能力链。`pkg/services/transactions.go:2618`；`pkg/api/exchange_rates.go`。 | 核心跨币种记账**纯本地可做**；自动报价可归为**依赖在线增强**，并允许手工输入 / 使用已存数据。可选云同步、远程常驻调度属于新项目增强方案，其协议与实现待设计确认。 |

## 4. 第二轮：功能矩阵明细（按二级模块）

以下每行保留“参考规则”和“改造建议”的界限。异常名按源码原名列举；所有运行时表现均未实测。路由见 `cmd/webserver.go:375`、`:382`、`:393`、`:432`、`:442`、`:450`、`:460`；账户 / 交易 / 分类 / 标签 / 模板分别对应各自 API 与 service。

### 4.1 02-01 交易录入与维护

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 新增收入 / 支出 | API 绑定时间、金额、ID，备注最多 255 字、提交标签最多 10 个；按用户设置判断交易时间能否编辑。服务校验账户属于用户、未删除、非组合父账户、账户及父账户未隐藏；分类须为类型匹配且自身 / 父级可用的二级分类，新增标签须可用。写流水 / 关联、余额变化在同一事务，校验或写入失败回滚；收入余额 +Amount，支出 -Amount，可记录负值收支。 | `pkg/api/transactions.go:1260`；`pkg/models/transaction.go:165`；`pkg/services/transactions.go:565`、`:2618`、`:3302`、`:3468`。 | **纯本地可做**：领域校验与本地事务；**需改写同步模型**：离线 ID、操作幂等、修订与余额投影，见 3.4。 | 负值收支在两端表单中的引导、并发新增与数据库异常实测「待源码/实测确认」。 |
| 新增同 / 跨币种转账 | 来源 / 目标不可相同，两个金额均不得为负；同币种金额必须相等，跨币种接收各自金额，不在此调用汇率。分配两个 ID，建立互指的 Out / In 两行并更新双方余额；秒内槽不够、缺少关联对象、余额溢出均可使整笔失败。 | `pkg/api/transactions.go:1260`；`pkg/services/transactions.go:565`、`:2618`、`:2699`、`:2878`、`:3443`。 | **纯本地可做**：双方金额手工输入；**需改写同步模型**：两行一个原子业务变更；自动报价属于**依赖在线增强**。 | 自动汇率输入体验、费用是否通过额外交易表达「待源码/实测确认」；本写账链未见独立手续费字段。 |
| 修改交易 / 类型转换 | API 拒绝以 TransferIn 为修改入口，余额调整与普通类型不能互转；校验原交易及修改后的可编辑范围。普通收支与转账间可转换：按需新增 / 软删配对行，重新计算旧 / 新账户贡献差额。服务同步更新新增 / 移除标签及图片关系；一个事务内提交，目标记录缺失、隐藏账户、同币种金额不等、溢出等报错。 | `pkg/api/transactions.go:1425`；`pkg/services/transactions.go:842`、`:1099`、`:1244`、`:1368`。 | **纯本地可做 + 需改写同步模型**：保存完整逻辑交易修订；同步冲突解决后按新旧已接受版本重算差额。 | 并发修改没有显式版本条件时的表现，以及转账辅助字段镜像差异，见 5.1，均「待源码/实测确认」。 |
| 删除交易 / 查询详情 | 删除 API 拒绝 TransferIn ID、检查可编辑范围；服务要求相关账户及父级可用，软删转账两行与标签 / 图片关系，反向更新双方余额，单笔事务回滚错误。详情与列表响应会把转入记录转换为转出视角。 | `pkg/api/transactions.go:1118`、`:2449`、`:3345`；`pkg/services/transactions.go:1898`、`:2148`。 | **纯本地可做 + 需改写同步模型**：持久化墓碑；删除与迟到修改的先后规则、操作重放均需明确。 | 用户级撤销 / 恢复入口及删除同步后的保留期「待源码/实测确认」；不能由软删除字段推定存在回收站。 |

### 4.2 02-02 账单列表、日历与图库

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 列表分页与数量 | `count` 必填 1～50，`page≥0`；按 TransactionTime 倒序，取额外一行判断后续，返回 NextTimeSequenceId；可选 WithCount。查询默认 uid + 未删除，并按查询账户范围去重转账。列表组装时缺少相关账户的记录会跳过。 | `pkg/models/transaction.go:243`；`pkg/api/transactions.go:120`、`:3145`；`pkg/services/transactions.go:396`、`:421`、`:540`、`:2986`。 | **纯本地可做**：本地索引 / 查询；**需改写同步模型**：稳定复合游标，处理同步插入 / 修订，替代服务端唯一时间槽假设。 | 数据缺失导致列表与 count 不一致的边界、大量数据滚动性能「待源码/实测确认」。 |
| 按月 / 日历数据 | 月接口先取宽时间范围，再按每笔保存的 TimezoneUtcOffset 判断年月，非简单按浏览器当前时区归月；服务读取该月完整结果，并非 50 条分页。计划月历另走模板预测接口。 | `pkg/api/transactions.go:231`；`pkg/services/transactions.go:450`；`pkg/api/transaction_templates.go` 的 `ScheduledTransactionMonthListHandler`。 | **纯本地可做**：保留交易发生时偏移与日历规则；已发生账单和计划预测分别查询。 | 两端日历单元格的汇总与展示取舍、本次未追踪的前端切换逻辑「待源码/实测确认」。 |
| 图库相关查询支持 | 列表可要求 `must_have_pictures` 并返回图片信息；通过图片关系表和 transaction_id / related_id 筛选。此次确认后端过滤入口，不等于完整核实图库交互。 | `pkg/models/transaction.go:243`；`pkg/services/transactions.go:3196`；`pkg/api/transactions.go:120`。 | **纯本地可做**：元数据和已保存图片；图片远端获取可为**依赖在线增强**。附件完整离线生命周期不在本轮范围。 | 缩略图缓存、离线图片缺失、两端图库聚合方式「待源码/实测确认」。 |

### 4.3 02-03 搜索与组合筛选

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 时间 / 类型 / 账户 / 分类组合 | 条件以 AND 组合；账户 / 分类输入可展开为一级下属 ID。转账去重依账户选择而变：不选账户仅 Out；一个账户可见该账户的 Out 或 In；多个账户避免两端都选中时重复显示。`max_time` / `min_time` 在分页接口是交易顺序值，list/all 的 start_time / end_time 则由 Unix 秒换算。 | `pkg/api/transactions.go:120`、`:315`；`pkg/services/accounts.go:922`；`pkg/services/transaction_categories.go:535`；`pkg/services/transactions.go:2986`。 | **纯本地可做**：复用查询语义，尤其保留转账单笔展示与账户流水两种口径。 | 隐藏父对象在全部查询组合中的端侧可选状态、混选父子 ID 的界面行为「待源码/实测确认」。 |
| 标签包含 / 排除 / 无标签 | 支持含任一、含全部、不含任一、不含全部和无标签；多个过滤组叠加。含全部用 COUNT(DISTINCT tag_id)，转账两行通过 related_id 关联同一标签集合。无标签按未删除关联索引判断。 | `pkg/models/transaction.go` 的 `ParseTransactionTagFilter`；`pkg/services/transactions.go:3146`。 | **纯本地可做**：本地关系索引；**需改写同步模型**：同步关联的添加 / 删除与交易修订后保持过滤一致。 | 标签数量与查询性能、孤立标签索引的用户可见表现「待源码/实测确认」。 |
| 金额与关键词 | 金额支持 gt / lt / eq / ne / bt / nb，区间 bt 含端点；比较所命中行的 Amount，单账户查询转入时比较目标币金额，不做跨币种归一化。关键词是备注 Comment 的 LIKE 子串匹配，可选 LOWER 忽略大小写；并非已核实的全字段搜索。 | `pkg/models/transaction.go:243`；`pkg/services/transactions.go:2986`。 | **纯本地可做**：金额按原币整数比较、备注搜索；跨币种统一金额搜索如新增应单独定义折算依据。 | LIKE 的 `%` / `_` 输入、数据库排序规则与大小写差异「待源码/实测确认」。 |

### 4.4 02-04 批量录入与整理

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 批量新增 | 对外 add_batch 每批 1～10 笔，只接受收入 / 支出，不能携带目标账户 / 目标金额；逐笔检查可编辑范围与标签上限。服务虽然也能处理转账，但不能据此放宽该 API 的边界。整批调用一个数据库事务，任一行失败回滚全批。 | `pkg/api/transactions.go:1657`；`pkg/services/transactions.go:637`。 | **纯本地可做**；**需改写同步模型**：明确定义整批 operation ID、离线批次与远端重试粒度。 | API 批量新增未见与单笔同样的 ClientSessionId 查询分支；请求重试及最大数据量实测「待源码/实测确认」。 |
| 批量改分类 | API 校验目标为二级分类、所选交易类型与分类一致、每笔可编辑；转账加入 RelatedId 一并修改。服务单事务更新全部指定行，行数不足报错回滚。该分支未复用单笔 isCategoryValid 的隐藏分类 / 隐藏父级校验。 | `pkg/api/transactions.go:1771`；`pkg/services/transactions.go:1460`。 | **纯本地可做 + 需改写同步模型**：批量修订、成组更新转账分类，统一新项目校验入口。 | 隐藏分类是否由前端彻底过滤、不同入口校验差异的实际影响「待源码/实测确认」。 |
| 批量改账户 | 目标须可用的叶子账户、与被替换原账户同币种；目标端仅限转账，不可改为来源 / 目标相同；检查原 / 新账户下可编辑范围。预检后逐笔 `ModifyTransaction`，每笔独立事务，中途错误会停止，已完成者不整体撤销。 | `pkg/api/transactions.go:1877`；`pkg/services/transactions.go:842`。 | **纯本地可做 + 需改写同步模型**：持久化每笔结果及可重试 ID；若新产品要求全批原子性，需要另行设计，不能照现状承诺。 | 失败后前端刷新 / 重试提示、重复 ID 与余额调整混入批次的表现「待源码/实测确认」。 |
| 批量添加 / 移除 / 清空标签 | API 检查交易可编辑，添加排除已有关系；服务新增关系一事务、移除 / 清空软删关系各一事务。移除或清空影响 0 行返回 `ErrTransactionTagNotFound`。批量添加的已读链未见单笔同样的“最终每笔不超过 10 标签”检查。 | `pkg/api/transactions.go:2038`、`:2163`、`:2264`；`pkg/services/transactions.go:1495`、`:1586`、`:1618`。 | **纯本地可做 + 需改写同步模型**：给关系集合操作提供持久化幂等性；是否保留“重复移除算错误”需产品决策。 | 超过 10 标签的批量请求与后续编辑兼容性、并发增删同一关系「待源码/实测确认」。 |
| 批量删除 | 要求密码验证、逐笔检查可编辑范围；随后循环 `DeleteTransaction`，单笔回滚，不提供全批事务。批次中传入 TransferIn 会在服务失败，不能把两条配对行分别当两笔待删交易。 | `pkg/api/transactions.go:2513`；`pkg/services/transactions.go:1898`。 | **纯本地可做 + 需改写同步模型**：本地破坏性操作确认方式待设计；按逻辑交易去重、持久化批次结果 / 墓碑。 | 中途失败的界面反馈、重复提交 / 双腿 ID 混入行为「待源码/实测确认」。 |

### 4.5 03-01 账户与子账户管理

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 新建账户结构 | Single 不带子账户；Multi 至少一个子账户，父余额为 0；子账户强制 Single、继承资金类别、使用自身币种。名字最多 64、颜色六位、币种校验；非零初始余额须有时间。服务一次事务插入父 / 子账户及必要的初始化流水。 | `pkg/models/account.go:106`；`pkg/api/accounts.go:148`；`pkg/services/accounts.go:220`。 | **纯本地可做 + 需改写同步模型**：账户树与初始流水作为同一创建操作；离线 ID。 | 同名账户是否允许、复杂信用卡组合账户的端侧向导「待源码/实测确认」。 |
| 修改元数据 / 隐藏 / 排序 | 更新名称、类别、图标、颜色、备注、排序 / Hidden 等；既有叶子账户禁止改币种，禁止通过账户修改接口直接传余额 / 余额时间，账户类型按旧值保留。组合信用卡父账户币种有专门分支；新加子账户可带初始余额。隐藏账户 / 隐藏父账户会限制普通记账服务写入。 | `pkg/api/accounts.go:365`、`:803`、`:825`；`pkg/services/accounts.go:370`；`pkg/services/transactions.go:3302`。 | **纯本地可做**；**需改写同步模型**：账户元数据冲突与树变更；不要把隐藏等同删除。 | 并发排序 / 改类别、隐藏已有账户后全部查询页面的展示「待源码/实测确认」。 |
| 删除账户 / 子账户 | 普通交易引用会阻止删除；仅每账户最多一条余额调整时可连同该记录删除并清零余额。独立删除入口还检查模板引用；子账户删除要求父账户至少留一个子账户。编辑组合账户时移除子账户的分支存在校验差异，详见 5.3。 | `pkg/services/accounts.go:673`、`:791`、`:527`；`pkg/api/accounts.go:860`、`:882`。 | **纯本地可做 + 需改写同步模型**：保留墓碑与历史引用、解决跨设备删除 / 新引用竞争；需统一各删除入口。 | 并发删除 / 记账、入口校验差异和初始化记录的附属索引清理「待源码/实测确认」。 |

### 4.6 03-02 余额、资产负债与信用卡信息

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 初始余额与当前余额 | 创建账户时直接存 Balance；非零时另插 Type=ModifyBalance 的流水，Amount 与 RelatedAccountAmount 均为初始额，RelatedAccountId 为自己，**不再加一次余额**。零余额不创建此初始化流水。后续交易通过增量更新 Balance。 | `pkg/services/accounts.go:220`；`pkg/models/account.go:76`；`pkg/services/transactions.go:2878`。 | **纯本地可做 + 需改写同步模型**：初始化操作幂等、余额可重建；避免同步时再叠加初始额。 | 数据损坏时余额 / 流水校验修复的具体流程「待源码/实测确认」。 |
| 余额调整 | 新增只允许当前没有存活流水的账户；Amount 是目标余额，RelatedAccountAmount 是差额；已有调整可改金额但不能改账户 / 所属秒，不能与普通类型互转。普通交易不得插入到该调整顺序值之前或同值；删除调整从当前余额扣回差额。 | `pkg/services/transactions.go:2666`、`:992`、`:1028`、`:1244`、`:1898`；`pkg/api/transactions.go:1425`。 | **纯本地可做 + 需改写同步模型**：保留初始基线语义；多设备同时初始化必须冲突处理。若想支持任意时点盘点调差，属于新功能设计。 | “任意时点余额矫正”未由本模型实现链证明；修改调整差额的极值运算与界面用语「待源码/实测确认」。 |
| 资产负债类别与信用卡字段 | Category 将信用卡 / 负债划为负债，其余七类为资产；Extend 存账单日、额度。API 账单日范围 0～28、指定额度须正；非信用卡不允许设置，子账户不独立设账单日 / 额度。字段维护本身不生成还款 / 利息交易。 | `pkg/models/account.go:17`、`:99`、`:106`；`pkg/api/accounts.go:148`、`:365`。 | **纯本地可做**：元数据与按币种汇总；多币种统一展示可使用本地已存 / 手工汇率，自动更新为**依赖在线增强**。 | 资产总额跨币种换算时点、额度与余额展示符号、自动出账 / 利息功能「待源码/实测确认」。 |

### 4.7 03-03 对账单与对账进度

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 账户对账单 | 仅叶子账户；读取截至终点的历史流水，从 0 正向累计，以查询起点以前的累计值作为期初；逐行返回期初 / 期末余额及期间流入 / 流出。收入 / 转入加、支出 / 转出减，调整用差额；并非直接取当前 Balance 回推。多次查询取数未见同一快照事务包裹。 | `pkg/api/transactions.go:415`；`pkg/services/transactions.go:106`。 | **纯本地可做**：本地重建、索引与必要快照；同步时投影要有一致视图。 | 大账本内存 / 性能、读取期间并发写入的一致性「待源码/实测确认」。 |
| 最近对账时间推进 | `UseLastReconciledTime` 必须启用，组合父账户不能设置；专门更新时间接口拒绝回退，等于旧值报 `ErrNothingWillBeUpdated`。将时间写进 Extend BLOB，不给每条交易写已对账标记。 | `pkg/api/accounts.go:740`；`pkg/services/accounts.go:600`；`pkg/models/account.go:99`。 | **纯本地可做 + 需改写同步模型**：进度按独立字段合并；若采用最大时间合并，必须处理迟到交易，不能直接等同“都已人工核对”。 | `accounts/modify` 也可携带 LastReconciledTime，完整入口等价性；是否允许未来时间及迟到历史交易处理「待源码/实测确认」。 |
| 未对账数量 / 编辑边界关联 | 要求启用对账功能；跳过 Hidden / Multi 账户，可选账户范围。数量按 `transaction_time > lastReconciledSeconds*1000+999` 的存活流水计数；未设置时按 0。API 另外使用用户编辑范围函数限制普通记账操作。 | `pkg/api/transactions.go:540`；`pkg/services/transactions.go:2429`；`pkg/api/transactions.go:1260`、`:2449`。 | **纯本地可做**；**需改写同步模型**：迟到流水与对账水位的关系、设备间进度冲突。 | 逐笔勾销 / 银行自动匹配不在本链体现，仍「待源码/实测确认」。 |

### 4.8 03-04 账户交易迁移与清理

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 账户全部交易迁移 | 不同、同币种、未隐藏的叶子账户；API 检查涉及交易在迁移前后均可编辑。服务一事务改 AccountId / RelatedAccountId，移除变成同账户的转账两行；目标 Balance 加来源 Balance，来源归零，来源账户本身保留。溢出 / 写入失败回滚。 | `pkg/api/transactions.go:2344`；`pkg/services/transactions.go:1649`。 | **纯本地可做 + 需改写同步模型**：迁移是跨大量对象的业务命令，需定义覆盖范围、与迟到新增的先后规则、成组同步。 | 并发迁移 / 记账以及批量变更的同步恢复「待源码/实测确认」。 |
| 迁移初始余额与引用边界 | 两边各有调整记录时合并到较早一条并软删另一条，合并额 / 差额有 int64 及单笔边界校验；仅一条且晚于另一账户最早流水时向前移。该方法不修改模板账户引用，也未见为被移除的内部转账同步软删标签 / 图片关系。 | `pkg/services/transactions.go:1694`、`:1813`、`:1851`。 | **需改写同步模型**：同时处理初始化基线、引用修复、派生关系清理；规则迁移不能等同账户 ID 字段替换。 | 遗留标签 / 图片索引的后续清理、模板是否需要用户另行修改、极端时间槽耗尽「待源码/实测确认」。 |
| 清空指定账户交易 | 专用路由仅正常用户令牌；API 验密码、清理功能限制、账户非隐藏非父账户。服务逐笔删除，命中转入则改用对应转出 ID，因而整对转账都会删，其他账户余额也会反向变动。中途错误会停止，已删笔不会整体恢复；此 Handler 未见逐笔调用用户编辑范围判断。 | `cmd/webserver.go:375`；`pkg/api/data_managements.go:298`；`pkg/services/transactions.go:2111`、`:1898`。 | **纯本地可做 + 需改写同步模型**：展示影响范围，记录批次与删除结果；迟到同步不能复活已清理交易。 | 进度 / 中断恢复、对侧账户隐藏导致中途失败、用户可恢复能力「待源码/实测确认」。 |

### 4.9 04-01 两级交易分类与预设

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 分类创建 / 批量初始化 | 三种分类 Type；指定父级时 API 检查存在且是一级，避免三级；服务单条 / 批量创建分配 ID，批量父子同一事务。已读创建分支未见与父级 Type 相等的检查，也未见分类名去重；不应套用标签重名规则。 | `pkg/api/transaction_categories.go:88`；`pkg/services/transaction_categories.go:201`、`:223`；`pkg/models/transaction_category.go:19`。 | **纯本地可做 + 需改写同步模型**：本地种子 / 预设与业务 ID 分离，批量初始化幂等，统一父子类型约束。 | 预设清单及前端导入映射、跨类型父子与同名实际交互「待源码/实测确认」。 |
| 修改、移动、隐藏与排序 | 修改不更新 Type；一级 / 二级不得互换；二级换父要求目标为一级且与原父同 Type，排序移至目标末尾。普通交易服务同时拒绝隐藏分类及隐藏父分类。 | `pkg/api/transaction_categories.go:203`；`pkg/services/transaction_categories.go:289`、`:336`；`pkg/services/transactions.go:3468`。 | **纯本地可做**；**需改写同步模型**：树移动、隐藏与交易迟到引用的冲突规则。 | 批量修改与模板校验对隐藏父级的差异，见 4.4 / 4.11，实测「待源码/实测确认」。 |
| 删除分类 | 删除一级时检查自身及全部直接子分类；任一存活交易或阻塞范围内模板引用即拒绝。允许时软删目标及子级，不自动给旧交易换分类。 | `pkg/services/transaction_categories.go:362`；`pkg/api/transaction_categories.go` 的 `CategoryDeleteHandler`。 | **纯本地可做 + 需改写同步模型**：墓碑与并发引用处理；迁移分类若要提供，应作为明确独立操作。 | 停用 / 过期计划被重新启用时的失效引用提示「待源码/实测确认」。 |

### 4.10 04-02 标签与标签分组

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 标签 CRUD / 分组 / 隐藏 | 单个创建和重命名检查同一用户下存活标签名称重复，跨组仍冲突；可归属分组 0 或已有组，移动组时重排。隐藏标签不能被普通交易新增关联；隐藏不是移除已有关系。服务写操作有事务，但名称检查与写入不构成已证实的数据库唯一约束。 | `pkg/api/transaction_tags.go:84`、`:200`；`pkg/services/transaction_tags.go:195`、`:295`；`pkg/services/transactions.go:3514`。 | **纯本地可做 + 需改写同步模型**：离线重名决策、集合关联合并、排序冲突。 | 名称大小写 / 数据库排序规则、并发创建同名标签「待源码/实测确认」。 |
| 批量创建标签 | 读取已有同名标签；`skipExists` 允许复用，否则已有名报错；新增者一事务插入。此分支的 ID 类型不同于单个新增，见 3.2。 | `pkg/services/transaction_tags.go:225`；`pkg/api/transaction_tags.go:120`。 | **纯本地可做 + 需改写同步模型**：批次幂等、同名复用的稳定映射，避免导入重复创建。 | 同一提交内部重复名称、跨设备已有同名映射「待源码/实测确认」。 |
| 删除标签 / 标签组 | 标签只要有存活 TagIndex 或阻塞范围模板中的精确 CSV ID 即拒绝，不自动解绑交易。标签组删除检查是否还有存活成员，有则拒绝；无成员才软删。组的增改排序是独立接口 / 事务。 | `pkg/services/transaction_tags.go:378`；`pkg/services/transaction_tag_groups.go:86`、`:129`、`:155`。 | **纯本地可做 + 需改写同步模型**：关联墓碑与引用修复；删除组 / 迁移成员应明确操作语义。 | 孤立 TagIndex 导致标签不可删、并发移动标签与删组「待源码/实测确认」。 |

### 4.11 05-01 普通记账模板

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 模板保存 / 修改 | 仅普通收入 / 支出 / 转账，排除余额调整；保存名称、账户、金额、分类、标签 CSV 等，API 最多 10 个标签。服务检查账户 / 分类 / 标签属于用户且未删除、不隐藏，账户不是组合父账户，分类为类型匹配二级；创建 / 修改在数据库事务内，但本身不写账或改余额。 | `pkg/api/transaction_templates.go:172`；`pkg/services/transaction_templates.go:131`、`:159`、`:287`。 | **纯本地可做 + 需改写同步模型**：模板本地持久化；引用与标签集合冲突合并。 | 模板校验未见父账户 / 父分类 Hidden 检查，也未覆盖普通转账的同账户、同币等额及非负检查；实际表单拦截与保存行为「待源码/实测确认」。 |
| 列表、复用、隐藏 / 排序 | Normal / Schedule 共表，通过 TemplateType 区分；有列表、获取、隐藏、排序路由。复用后真正入账应进入交易新增校验，不能把“模板保存成功”当作“入账必然成功”。 | `cmd/webserver.go:460`；`pkg/services/transaction_templates.go:54`、`:212`；第一轮入口 `src/views/base/transactions/TransactionEditPageBase.ts`。 | **纯本地可做**：保存与表单填充；同步为可选模板共享增强，不应阻塞本地使用。 | 模板应用时覆盖哪些现有表单字段、两端快捷入口行为「待源码/实测确认」。 |
| 删除模板 | 单事务软删模板，缺失报 `ErrTransactionTemplateNotFound`；不遍历删除已生成交易，不冲销余额。流水没有模板外键，因此不能从该字段实现已生成交易的反查。 | `pkg/services/transaction_templates.go:238`；`pkg/models/transaction.go:127`。 | **纯本地可做 + 需改写同步模型**：模板墓碑；计划来源如需追踪，新增稳定来源标识。 | 模板删除与其他设备基于旧模板记账的合并规则属于新设计，待设计确认。 |

### 4.12 05-02 计划交易与周期生成

| 子功能点 | 参考项目核心规则与边界（含校验/事务/异常） | 源码入口 | 离线优先改造点（纯本地可做 / 需改写同步模型 / 依赖在线增强） | 待确认项 |
| --- | --- | --- | --- | --- |
| 周期、起止与时区配置 | FrequencyType 为停用 / 周 / 月 / 日 / 年 / 每 N 天；每 N 天需 N>0 且有起始日期。计划要求频率字段、有效时区名及偏移；起始为当地日期首个有效时刻，结束为日期末，起始不得晚于结束。修改时以原创建时间计算 ScheduledAt 的参考偏移。 | `pkg/models/transaction_template.go:24`；`pkg/api/transaction_templates.go:172`、`:374`、`:565`；`pkg/utils/datetimes.go:403`。 | **纯本地可做**：本地规则与时区库；**需改写同步模型**：规则修订版本及对已发生 / 未发生日期的作用范围。 | 各频率值越界、非法 CSV 被过滤后的提示、未来时区规则更新的兼容性「待源码/实测确认」。 |
| 状态 / 计划月历 / 下一次 | 停用优先，结束时间 < now 为过期，否则 Active，未来起始也可能 Active。月历 / 下一次由模型推算，月历是计划预测，并非已生成流水证明。月负值日支持倒数第 N 天，年按 month*100+day；每 N 天以当地日历差判断。 | `pkg/models/transaction_template.go:195`、`:206`、`:245`、`:301`；`pkg/api/transaction_templates.go` 的 `ScheduledTransactionMonthListHandler`。 | **纯本地可做**：同一规则引擎驱动预览与生成，并区分预测 / 待补记 / 已入账状态。 | 闰日、无效月日、下一次查找上限及各端显示「待源码/实测确认」。 |
| 到期自动入账 | `EnableScheduledTransaction` 控制计划 API，`EnableCreateScheduledTransaction` 控制后台任务注册。cron 每 15 分钟扫描当前 UTC 槽内模板，再按模板当地日期确认，逐模板调用 CreateTransaction。每笔独立原子，不是整轮事务；一个模板失败记日志继续，扫描完成仍返回 nil。 | `pkg/cron/cron_jobs.go:23`；`pkg/cron/cron_container.go:79`；`pkg/services/transactions.go:765`、`:3207`。 | **纯本地可做**：打开应用时计算 / 补记；**需改写同步模型**：发生键、执行状态、重试与多端去重。常驻云执行为可选**依赖在线增强**。 | 浏览器 / 移动后台实际执行能力、失败提示和停机补记要求；参考实现的边界见 5.4，实测「待源码/实测确认」。 |
| 停用、隐藏与重复防护 | Frequency=Disabled 或删除后不进入扫描；查询没有 Hidden 条件，**隐藏不等于停用**。有 gocron 单例和内存 jobName 时间窗防重入，但无持久化模板发生键检查。账户 / 分类 / 标签后来不可用时，实际生成仍可能失败。 | `pkg/services/transactions.go:765`；`pkg/cron/cron_container.go:90`；`pkg/cron/cron_job.go:21`；`pkg/duplicatechecker/in_memory_duplicate_checker.go:72`。 | **需改写同步模型**：在本地与可选云任务之间共享业务发生键，删除 / 取消生成也保留发生状态，防止重新补记。 | 重启、多实例、同槽重跑的重复风险与隐藏计划的真实 UI 行为「待源码/实测确认」。 |

## 5. 第二轮：4 条关键机制追踪

### 5.1 跨币种转账的新增、修改、删除

**入口链：** `cmd/webserver.go:406` 的 add / modify / delete 路由 → `pkg/api/transactions.go` 的 `TransactionCreateHandler` / `TransactionModifyHandler` / `TransactionDeleteHandler` → `pkg/services/transactions.go` 的 `CreateTransaction:565` / `ModifyTransaction:842` / `DeleteTransaction:1898` → `updateAccountBalance:2878`。

**新增：** API 以转出模型传入来源账户 S、目标账户 D、来源金额 x、目标金额 y。来源 / 目标须不同、为该用户可用叶子账户，父账户不能隐藏；x、y 非负，同币种额外要求 x=y。跨币种不查报价，也未存单独汇率、汇差或手续费字段。API 检查时间可编辑，服务检查双方不存在晚于或等于本笔顺序值的余额调整。依据：`pkg/api/transactions.go:1260`；`pkg/services/transactions.go:2618`、`:3302`、`:3443`、`:3468`。

服务分配两个 ID，原行作为 Out，`GetRelatedTransferTransaction` 生成 In。假定最终分配的转出时间顺序为 T，记录如下：

| 字段 / 余额 | 转出行 O | 转入行 I |
| --- | --- | --- |
| TransactionId / Type | 新 ID O；TransferOut=4 | 新 ID I；TransferIn=5 |
| AccountId / Amount | S / x（来源币） | D / y（目标币） |
| RelatedId | I | O |
| RelatedAccountId / RelatedAccountAmount | D / y | S / x |
| TransactionTime | T | T+1，要求仍属于同一 Unix 秒 |
| 对持久化余额的贡献 | S：−x | D：+y |

交易标签和图片关联主要绑定 O；查看 D 的流水时通过关联取到同一业务交易。两行、关联数据、S / D 的余额更新处于同一数据库事务，任何一步报错均使本笔回滚。插入 O 冲突时会查该用户同秒最新顺序再插，I 随后用 T+1；不能跨秒则报 `ErrTooMuchTransactionInOneSecond`。余额更新带 int64 范围条件，未更新到行时可报 `ErrAccountBalanceOverflow`，没有“来源余额必须足够”的非负检查。依据：`pkg/services/transactions.go:565`、`:2148`、`:2699`、`:2805`、`:2878`。

**修改：** API 只接受 O 作为修改入口。转账保持为转账时复用两个 ID，先读取旧记录，再更新 O 与镜像 I；交易时间变化需要重新安排顺序。双方账户不变时，`S.balance += x_old − x_new`，`D.balance += y_new − y_old`。如果换账户，源码分别撤销旧来源 / 目标的贡献，再向新来源 / 目标应用新贡献，整个过程一个事务。可用下式描述，`[条件]` 为条件成立取 1，否则取 0，a 是任意受影响账户：

```text
ΔBalance(a) = [a=S_old]·x_old − [a=D_old]·y_old
            − [a=S_new]·x_new + [a=D_new]·y_new
```

若旧 / 新角色落在同一个账户，按该账户合并上述项；源码以若干次加法 SQL 执行。普通收支改转账会新增配对行，转账改普通收支会软删旧配对行并撤销对应余额贡献。校验、关联行缺失或余额溢出导致失败时，回滚本次修改。依据：`pkg/api/transactions.go:1425`；`pkg/services/transactions.go:897`、`:1114`、`:1123`、`:1152`、`:1368`。

**删除：** 通过 O 删除时，O 与 I 都写 `Deleted=true` / `DeletedUnixTime`，清理对应标签 / 图片关系，S 余额加回 x，D 余额扣回 y；单事务提交。直接提交 I ID 会被拒绝；账户清理入口例外是先把 I 映射到 O 再调用删除。重复删除原 ID 会因记录已删除而失败，不会再次冲销；这与“相同业务内容换新 ID 重建”是不同问题。依据：`pkg/services/transactions.go:1898`、`:2111`；`pkg/api/transactions.go:2449`。

以下仅用整数演算验证上述公式，不代表真实汇率或实测结果。初始 S 为 CNY `100000`（1000.00），D 为 USD `20000`（200.00）：

| 操作 | O 的 Amount / RelatedAccountAmount | I 的 Amount / RelatedAccountAmount | S.Balance（CNY 整数） | D.Balance（USD 整数） |
| --- | --- | --- | --- | --- |
| 新增转账 x=10000、y=1400 | 10000 / 1400 | 1400 / 10000 | 90000 | 21400 |
| 修改为 x=12000、y=1680 | 12000 / 1680 | 1680 / 12000 | 88000 | 21680 |
| 删除修改后的整笔转账 | 两行软删除 | 两行软删除 | 100000 | 20000 |

**需保留的源码差异与待确认项：** `GetRelatedTransferTransaction` 构造器未复制 `HideAmount`、`ScheduledCreated`，因此不能把两行全部元数据描述为完全相同；其对修改后显示 / 计划来源标志的实际影响「待源码/实测确认」。并发编辑同一转账时没有显式版本 CAS 条件，多实例下旧值差额与余额的一致性也为「待源码/实测确认」。依据：`pkg/services/transactions.go:2148`、`:1099`、`:1152`。

**离线改造建议：** 用一个逻辑交易 ID 统领双方金额 / 账户及修订，本地原子提交；保留双行时把它们视为同一组派生流水。同步基于幂等操作或已接受修订重建余额，避免独立合并两行、再独立合并两份余额而重复记账。

### 5.2 余额调整与普通收支的区分

**模型与写入：** 对外 ModifyBalance=1，数据库同为 Type=1；收入 / 支出分别为 Type=2 / 3。余额调整 `CategoryId=0`、`RelatedAccountId=自身账户`；Amount 表示想设定的余额，RelatedAccountAmount 表示真正加入账户余额的差额。通用创建函数先要求该账户没有任何未删除流水，再计算 `delta = Amount − Account.Balance` 并检查减法溢出，然后将 Balance 增加 delta。它属于初始余额基线能力，不能由“余额调整”名称推断可在任意时点追加盘点交易。依据：`pkg/models/transaction.go:24`、`:59`；`pkg/api/transactions.go:1260`；`pkg/services/transactions.go:2666`。

**账户初始化的专门路径：** `CreateAccounts` 先把初始余额写入账户字段；非零时插入 Amount=delta=初始余额的调整流水，不再通过 `updateAccountBalance` 加一次；零余额不插调整流水。两类路径最终都需要流水与当前余额保持一致，但执行方式不同。依据：`pkg/services/accounts.go:220`。

**修改 / 删除与时间边界：** 已有调整记录可在后续已有普通交易时修改金额；服务把 `newDelta = oldDelta + newAmount − oldAmount`，账户余额增加 `newDelta − oldDelta`，保留后续流水贡献。不能改调整记录账户，也不能改其所属 Unix 秒；API 禁止调整与普通收支 / 转账互转。删除调整则扣回原 delta。新增 / 修改普通交易时，若相关账户存在 `adjust.TransactionTime >= 本笔TransactionTime` 则拒绝，因此约束使用秒内顺序，而不是仅比较展示日期。依据：`pkg/services/transactions.go:992`、`:1028`、`:1244`、`:1898`、`:2684`；`pkg/api/transactions.go:1425`。

| 查询 / 统计链 | 调整记录的处理 | 普通收支 / 转账的处理 | 依据 |
| --- | --- | --- | --- |
| 收入 / 支出总额与日收支 | 排除 Type=1。 | 仅查询 Income / Expense，转账也不算普通收入 / 支出。 | `pkg/services/transactions.go:2188`、`:2241`、`:2902`。 |
| 分类 / 账户流入流出统计 | 排除 Type=1。 | 读取 Income、Expense、TransferOut、TransferIn 四类，按分类 / 账户 / 对方账户 / 类型聚合。不能与单纯收支统计混为一谈。 | `pkg/services/transactions.go:2303`。 |
| 历史余额 / 对账逐笔余额 | 将 RelatedAccountAmount 加入累计余额。 | 收入 / 转入加 Amount，支出 / 转出减 Amount。 | `pkg/services/transactions.go:106`、`:196`。 |
| 对账单期间流入 / 流出 | **并非一律排除**：资产类 totalInflows 加 delta；负债类 totalOutflows 减 delta，按源码保留符号。 | 收入 / 转入计流入，支出 / 转出计流出。 | `pkg/services/transactions.go:106`。 |
| 未对账数量 | 查询没有排除调整记录，符合时间条件即可计数。 | 以该账户实际流水行及时间水位计数。 | `pkg/services/transactions.go:2429`。 |

因此“调整不影响收支统计”只适用于具体选择 Income / Expense 的统计链；不能扩展成“所有报表均不包含调整”。完整资产负债页面的符号显示、跨币种折算以及修改调整差额的极端 int64 算术仍为「待源码/实测确认」。离线设计应保留“目标余额”与“实际差额”的区别，让重放只应用差额一次，并为并发初始基线冲突作明确决策。

### 5.3 删除已被交易引用的账户、分类、标签

共同的模板阻塞范围可以精确表达为：`同 uid、未删除 AND (普通模板 OR (计划模板 AND frequencyType≠Disabled AND (endTime为空 OR endTime≥服务器now)))`。**隐藏模板仍会阻塞，未来才开始的计划也会阻塞**；停用或已过期计划不在此范围，可能保留失效引用。本段描述常规单个删除入口，不代表所有清空数据入口都使用相同规则。依据：`pkg/services/accounts.go:731`；`pkg/services/transaction_categories.go:398`；`pkg/services/transaction_tags.go:400`。

| 删除对象 | 检查哪些已存在引用 | 允许 / 拒绝与实际变更 | 事务 / 异常及源码 |
| --- | --- | --- | --- |
| 一级账户（含子账户） | 查询该账户及子账户的存活交易 `AccountId`；正常转账因双行结构，两侧都有自己的 AccountId 引用。另查上述模板范围中的 AccountId / RelatedAccountId。 | 存在普通收入 / 支出 / 转账即拒绝；允许每个账户仅最多一条余额调整，或完全无交易。允许时整组账户 Balance=0 并软删，允许的调整流水也软删；不会自动迁移普通交易。 | 检查与变更在单事务；`ErrAccountInUseCannotBeDeleted` 等。`pkg/services/accounts.go:673`。 |
| 单独删除子账户 | 检查父级剩余子账户数量；查该子账户存活交易、模板双方账户引用。 | 至少保留一个其他子账户；交易例外同上。允许时子账户清零并软删其初始化调整。 | 单事务；无其他子账户 / 有普通引用时拒绝。`pkg/services/accounts.go:791`。 |
| 编辑组合账户时移除子账户 | `AccountModifyHandler → ModifyAccounts` 中检查剩余子账户数量、存活交易。 | 已读这条调用链**未见与独立删除子账户相同的模板引用检查**；存在入口校验差异，不能给所有账户删除方式写一个统一的“总会检查模板”。 | 与账户编辑同一事务。`pkg/api/accounts.go:365`、`:580`；`pkg/services/accounts.go:527`。 |
| 一级 / 二级分类 | 收集指定分类及直接子分类；查存活交易 CategoryId，另查上述模板范围。 | 任一引用存在即拒绝，没有“初始化流水特例”；允许时软删分类与子分类。没有自动改成未分类或替代分类的动作。 | 单事务；`ErrTransactionCategoryInUseCannotBeDeleted`。`pkg/services/transaction_categories.go:362`。 |
| 标签 | 查未删除 TransactionTagIndex 的 TagId；模板先 LIKE 筛候选，再解析 CSV 按完整 ID 比较。 | 有关联索引即拒绝；不自动从交易解绑。这里不 join 交易核实其是否还存活，所以孤立的未删除索引也可能阻止删除。允许时仅软删标签。 | 单事务；`ErrTransactionTagInUseCannotBeDeleted`。`pkg/services/transaction_tags.go:378`。 |

上述账户删除分支直接软删允许的余额调整记录，未见在该分支连带软删该记录的标签 / 图片索引；与普通 `DeleteTransaction` 的清理链不同。是否存在后续维护命令修复、孤立索引对界面的影响为「待源码/实测确认」。引用记录异常缺腿时账户删除是否仍安全，以及各数据库并发“先查引用再写删除”的隔离保证，也均为「待源码/实测确认」。依据：`pkg/services/accounts.go:673`、`:791`、`:527`；对照 `pkg/services/transactions.go:1898`。

**离线改造建议：** 本地可执行同样引用检查，但不能据此保证其他离线设备没有新引用。需预先定义删除墓碑与迟到交易冲突策略，保留可解释的对象信息，并把“改引用 / 迁移后删除”和“只隐藏”作为明确动作。标签关系的墓碑清理、模板失效引用与已删账户显示应有统一修复规则。

### 5.4 计划交易：到期、时区、防重复与漏跑

**入口与到期判定：**

1. `pkg/cron/cron_jobs.go:23` 定义每 15 分钟、秒数 0 的任务，传入服务器 `time.Now().Unix()` 与 15 分钟 interval。`pkg/cron/cron_container.go:31` 以 `time.Local` 初始化调度器，`:79` 根据 `EnableCreateScheduledTransaction` 注册；这与 API 是否允许计划功能的开关分离。
2. `pkg/services/transactions.go:765` 将服务器本地当前分钟向下取整到 interval，得到 bucketStart，再转 UTC。按 UTC 日内分钟计算 `[minScheduledAt, minScheduledAt+15)` 槽，逐个用户数据存储查询：未删除、Schedule 类型、五种已支持且启用的频率、起始不晚于 bucketStart、结束不早于 bucketStart、ScheduledAt 位于该槽。没有 Hidden 条件，没有逐模板上次执行游标，也没有已生成交易查询。
3. `createTransactionByScheduledTransactionTemplate:3207` 解析频率 CSV、恢复模板时区、计算当地交易发生时刻，再用 `IsScheduledOnDate` 判断周期，并再次按实际发生时刻检查起止范围。非适用日期 / 无效频率 / 不存在当地日期等返回 nil 跳过。
4. 周频率匹配 Go Weekday；月频率为指定日，负值折算 `当月最大日 + value + 1`（−1 为月底）；年频率按 `月*100+日` 匹配；日频率每日成立，但生成助手仍要求频率字符串可解析；每 N 天以起始日期在模板当地时区的日历天差取模，不是按固定 N×24 小时累计。依据：`pkg/models/transaction_template.go:206`；`pkg/utils/datetimes.go:357`。
5. 满足条件后构建普通收入 / 支出 / 转出模型，`ScheduledCreated=true`、时区偏移取该发生时刻的真实偏移，复制模板金额 / 标签并直接调用 `CreateTransaction`。每个模板各自记账事务；用户当前编辑时间范围的 API 校验不在这条直接服务调用链。某模板记账失败记录日志后继续，最后返回 nil；扫描数据库出错则直接返回错误。依据：`pkg/services/transactions.go:765`、`:3207`。

**时区不是只存一个固定 UTC 偏移：**

- 创建计划要求 `time.LoadLocation(timezoneName)` 成功；起始为当地首个有效时刻，结束为当地日期末。`ScheduledAt` 以“创建时间所在 UTC 年内该时区最小 offset”计算：`(1440 − referenceOffsetMinutes) mod 1440`，表示参考当地零点在 UTC 日中的分钟位置。修改计划也使用原 CreatedUnixTime 作为参考。依据：`pkg/api/transaction_templates.go:374`、`:565`；`pkg/utils/datetimes.go:372`、`:403`。
- 生成时先用模板保存的 offset 建固定区，再尝试加载时区名，失败则保留固定区作为降级。`GetScheduledTransactionFinalTime` 先在参考固定区确定目标日期；参考零点分支用真实时区求该日期首个有效时刻，若整日不存在则返回 nil。写入交易的偏移按实际发生时刻计算。依据：`pkg/services/transactions.go:3207`；`pkg/utils/datetimes.go:207`、`:410`。
- **调度扫描槽与最终流水时间是两个值。** 夏令时 / 时区规则变化时，最终当地日首时刻经校正，不能把“每 15 分钟扫描”和“准确在当地零点即时执行”画等号。模型的未来预测也调用这些日期工具，但预测列表本身不证明已成功落账。各种夏令时切换、跨日跳变、时区库版本变化的实测结果「待源码/实测确认」。依据：`pkg/utils/datetimes.go:410`；`pkg/models/transaction_template.go:245`；`pkg/services/transactions.go:765`。

**源码实际有哪几层防重复：**

| 层次 | 已有措施 | 能覆盖 / 不能覆盖的边界与证据 |
| --- | --- | --- |
| 调度器防重叠 | gocron `WithSingletonMode(LimitModeReschedule)`。 | 限制同一调度器中的任务重叠，不是数据库中的每次计划发生唯一约束。`pkg/cron/cron_container.go:90`。 |
| jobName 时间窗缓存 | `CronJob.doRun` 在 checker 可用时按 jobName 调用 GetOrSetCronJobRunningInfo；内存实现互斥检查并写 TTL，15 分钟任务 TTL 为 interval−1 秒。 | 同进程短时间内重复触发可被跳过；记录不区分模板 / 计划日期，不持久化，进程重启或不同实例各有缓存时不能保证同次发生去重。`pkg/cron/cron_job.go:21`；`pkg/duplicatechecker/in_memory_duplicate_checker.go:72`；`pkg/duplicatechecker/duplicate_checker_container.go:28`。 |
| 普通 API 新增去重 | 单笔交易 API 可用 ClientSessionId 查询 / 写防重复缓存。 | 计划生成绕过该 API 直接调用 CreateTransaction，没有传入等价的业务发生键；不能将 API 防重复缓存算作计划逐次入账保障。`pkg/api/transactions.go:1365`；`pkg/services/transactions.go:825`。 |
| 数据库唯一约束 | TransactionId 主键、Uid + TransactionTime 唯一。 | 每次生成会新分配 ID，时间冲突会尝试调整秒内序号。因此这些约束不等同于“模板某日只生成一次”。`pkg/models/transaction.go:127`；`pkg/services/transactions.go:565`、`:2699`。 |
| 持久化发生记录 | 已检查的模板 / 交易模型与生成链没有 occurrence ID、模板外键、已执行游标或逐次查重。 | **不能确认 exactly-once。依据源码可推导：重启 / 多实例 / 同槽再次进入服务时存在重复生成风险**，尤其时间冲突可能被当普通同秒交易重新排序；实际复现及其他外围运维措施「待源码/实测确认」。`pkg/models/transaction_template.go:42`；`pkg/models/transaction.go:127`；`pkg/services/transactions.go:765`。 |

**漏跑与失败边界：** 当前生成方法只扫本次 15 分钟槽，没有从上次成功水位补扫历史槽，也没有在本方法中持久化失败记录 / 安排同一次发生的重试。错过窗口后补记能力在这条调用链中未体现；不能把“下一轮 cron 继续跑”描述为已补齐上一窗口。完整运维手动补记方案、进程停机恢复与故障重试实测均为「待源码/实测确认」。依据：`pkg/services/transactions.go:765`；`pkg/cron/cron_job.go:21`；`pkg/cron/cron_container.go:58`。

**离线优先建议：** 将到期计算提取为本地领域规则；新增持久化的计划发生键（例如模板稳定 ID + 计划当地日期）、来源模板 ID、规则版本、执行结果与失败原因，并在同一事务中完成“占用发生键 + 写入逻辑交易 + 更新余额投影”。规则 / 时区修改如何影响同一天发生键，以及用户删除一次生成交易后是否允许再次补记，须先作产品决策。应用恢复时按明确水位枚举漏过日期；本地与可选云任务使用同一发生键，保证重复投递不增加第二次余额贡献。后台常驻能力、补记窗口与冲突策略是新项目待设计 / 平台验证事项，不能照搬服务端 cron 成为本地记账的必需依赖。

## 6. 第三轮：统计与多币种计算口径

### 6.1 本轮范围与计算分层

本轮轻量核对 **01 总览、06-01 分类与账户收支分析、06-02 收支与资产趋势、08 多币种与汇率**。沿用第 1.1 节本地快照，未运行应用。指定资料已阅读：`pkg/services/transactions.go` 的相关聚合函数、`src/views/base/statistics/` 的两个文件、`src/core/statistics.ts`、`src/stores/exchangeRates.ts`、`src/router/mobile.ts`。补读统计 API、`src/stores/statistics.ts` / `overview.ts` / `account.ts`、总览共享逻辑、金额工具及移动图表组件，以核对“后端返回什么、前端最终显示什么”；桌面仅对照路由、入口和组件声明，不深入自定义查询 / 脚本图表、MCP 或 CLI 实现。

参考项目的基础统计不是一个服务端函数直接返回所有最终指标，而是以下几条链：

| 使用场景 | 服务端原币数据 | 前端最终处理与入口 |
| --- | --- | --- |
| 首页期间收支（包括本月） | `/transactions/amounts.json` → `GetAccountsTotalIncomeAndExpense`，先按账户累加，再由 API 按 Currency 合并，返回整数金额字符串。 | `overview.transactionOverview` 按用户默认币种折算；期间组件再计算净收入 / 储蓄率。`pkg/api/transactions.go:817`；`pkg/services/transactions.go:2188`；`src/stores/overview.ts:176`；`src/views/base/overview/PeriodStatisticsWidgetBase.ts`。 |
| 分类 / 账户收支及流入流出 | `/transactions/statistics.json` → `GetAccountsAndCategoriesTotalInflowAndOutflow`；普通收支按分类 / 账户聚合，转账还分对方账户 / 方向。 | `assembleAccountAndCategoryInfo` 补账户 / 分类并折算；`getCategoryTotalAmountItems` 选指标、排除范围、归组和求总额。`pkg/services/transactions.go:2303`；`src/stores/statistics.ts:1133`、`:1195`。 |
| 收支 / 流量趋势 | `/transactions/statistics/trends.json` → `GetAccountsAndCategoriesMonthlyInflowAndOutflow`，返回逐月原币聚合。 | 复用分类统计规则，移动图表按月 / 季 / 年 / 财年求和。`pkg/services/transactions.go:2455`；`src/stores/statistics.ts:795`；`src/views/mobile/statistics/TransactionPage.vue:224`。 |
| 资产趋势 | `/transactions/statistics/asset_trends.json` → `GetAllAccountsDailyOpeningAndClosingBalance`，从历史流水重建每日账户期初 / 期末余额。 | 前端补中间缺失日期 / 账户、取日终余额、折算与分类，移动端聚合取期间最后值。`pkg/services/transactions.go:196`；`src/stores/statistics.ts:872`、`:968`；`src/views/mobile/statistics/TransactionPage.vue:256`。 |
| 当前资产 / 负债 | 账户接口返回持久化 `Account.Balance`，不走上述期间收支聚合。 | 首页 `AssetSummaryWidgetBase → account.getNetAssets / getTotalAssets / getTotalLiabilities` 汇总。`src/views/base/overview/AssetSummaryWidgetBase.ts`；`src/stores/account.ts:478`。 |

所有上述交易聚合以当前用户、未删除流水为基础；服务端查询不统一 join 账户 Hidden / 资产负债标志。账户与分类的显示、排除和符号处理还要看调用链，不能写成“所有统计自动排除隐藏账户”。依据：`pkg/services/transactions.go:196`、`:2303`、`:2455`、`:2902`。

### 6.2 指标包含范围、账户范围与符号

| 指标 | 收入 / 支出 / 转账 / 余额调整 | 账户、隐藏与负债口径 | 核心依据 |
| --- | --- | --- | --- |
| 首页总资产 | 汇总当前资产账户 Balance；因此余额上体现收支、转账双方贡献及初始 / 调整差额，**不是只加收入减支出**。 | 只取 isAsset 的叶子账户，排除隐藏父账户及隐藏子账户，再应用首页账户排除项；组合父账户本身不重复加余额。信用卡 / 负债类不进此值。 | `src/stores/account.ts:514`；`src/lib/account.ts:143`；`src/views/base/overview/AssetSummaryWidgetBase.ts`。 |
| 首页总负债 / 净资产 | 总负债为所选负债账户原始有符号余额求和后取反；净资产直接求所有所选账户的原始有符号余额和。 | 同样排除隐藏父 / 子账户。信用卡和负债类为 isLiability；其余七类为 isAsset。负债账户若是负余额，负债显示为正；并非取 abs，也未按 0 截断。统一币种后净资产相当于资产−负债。 | `pkg/models/account.go:17`；`src/stores/account.ts:478`、`:550`；`src/lib/account.ts:143`。 |
| 首页本月收入 / 支出 / 净收入 | 仅 Type=Income / Expense；**排除转账两腿和余额调整**。净收入=收入−支出。时间范围从应用时区的月初到月末，若已经记有未来日期的普通流水且落在本月范围，也会被查询，不等于截至当前时刻。 | 服务端及此 API 的币种合并环节不因 Hidden 或负债类别自动剔除；按首页显式账户 / 分类排除 ID 和标签过滤。信用卡消费按 Expense 正常进入，不能因负债账户而再反向记成收入。 | `pkg/services/transactions.go:2188`、`:2902`；`pkg/api/transactions.go:817`；`src/stores/overview.ts:271`、`:345`；`src/lib/datetime.ts:938`。 |
| 基础分类收入 / 支出占比、按账户收支 | 收入指标仅 Income，支出指标仅 Expense；余额调整不在后端集合，转账虽被后端加载但被前端对应指标排除。按一级分类归并其二级分类，或直接按二级分类 / 叶子账户归组。 | 应用统计账户 / 分类排除 ID；负债账户的普通收支仍纳入。分类维度不会自动排除隐藏账户；账户维度给隐藏父 / 子账户的条目标 hidden，分类维度按分类本身 / 父级打 hidden；金额累计未统一跳过这些 hidden 条目。 | `src/stores/statistics.ts:1195`；`src/stores/statistics.ts:709`；`pkg/services/transactions.go:2303`。 |
| 按账户流出 / 流入及总流量 | 流出=Expense+TransferOut，流入=Income+TransferIn；排除调整。**每账户条目可包含内部转账，但总流出 / 总流入会剔除双方都在未排除账户范围内的转账**，仅一侧在范围内时计为范围边界流量。净现金流同样剔除内部转账，流入取正、流出取负；净收入则排除全部转账。 | 内部 / 外部判断看对方账户是否被 `filterAccountIds` 排除，不是看其 Hidden；隐藏不自动把对方变为范围外。负债类别不改变这些收支 / 流量符号。 | `src/stores/statistics.ts:1195` 的类型分支、`includeInTotal` 与总额分支。 |
| 收支趋势 | 后端每月取 Income / Expense / Out / In，排除调整；前端按所选指标套用上述筛选。TotalIncome / TotalExpense 只有普通收支；NetIncome=收入−支出；TotalInflows / TotalOutflows / NetCashFlow 使用范围边界流量。 | 与分类统计使用同一排除逻辑。按账户 / 分类系列带 hidden，移动图表会隐藏该系列；总收入 / 总支出 / 净收入等 `total` 系列 hidden=false，未显式排除的隐藏账户金额仍可进入总系列。 | `pkg/services/transactions.go:2455`；`src/stores/statistics.ts:818`、`:1195`；`src/components/mobile/TrendsBarChart.vue:236`。 |
| 资产 / 负债 / 净资产趋势 | **包含五类数据库流水**：调整加 RelatedAccountAmount、收入 / 转入加 Amount、支出 / 转出减 Amount；从起点以前的历史累计得到期初，非只累计查询期间流量。前端绘制账户日终余额。 | 服务端不排 Hidden / 负债；前端按账户排除 ID，资产系列只取 isAsset、负债系列只取 isLiability 并反号，净资产取资产减负债。单账户系列标记父 / 子 hidden 后由图表隐藏；净资产总系列在求和前未检查 Hidden，故不能保证与首页排除隐藏账户后的净资产相同。 | `pkg/services/transactions.go:196`；`pkg/api/transactions.go:752`；`src/stores/statistics.ts:968`；`src/components/mobile/TrendsBarChart.vue:236`。 |

账户类型划分按**当前账户元数据**读取，本轮未见按历史日期恢复账户类别、隐藏状态或币种版本的统计逻辑；历史元数据修改对报表的完整影响「待源码/实测确认」。各过滤组件如何展开父子选择也不能仅由聚合函数推定：本月收支请求直接发送排除 ID 数组，分类排行则显式检查父 ID，两个入口应分别核对。依据：`src/stores/overview.ts:345`；`src/views/base/overview/ExpenseCategoryRankingWidgetBase.ts` 的 `isAccountExcluded` / `isCategoryExcluded`；`src/stores/statistics.ts:1133`。

**占比、隐藏与负数有几个不能省略的细节：**

- 基础分类统计的 `value` 为有符号金额和；`totalNonNegativeAmount` 在 `getCategoryTotalAmountItems` 中按**正的已折算响应项**累计。显示占比：归组金额>0 时为“归组金额 / 此正数分母 ×100”，否则为 0。负值收支会抵减组金额 / 总额，不会被当成正支出再取绝对值。因此存在负值时，显示占比不必合计 100%。依据：`src/stores/statistics.ts:1195`、`:709`。
- 饼图组件跳过 hidden 条目，绘制弧长另按“可见且为正的组金额和”计算；如果 store 已传 percent，文字百分比沿用传入值。**饼图弧长分母、文字占比分母和中心总金额可能不同**；移动条形列表也跳过 hidden，但不因此重算传入总额。是否应视为产品缺陷需实测，本轮只记录源码差异。依据：`src/components/base/PieChartBase.ts:52`；`src/views/mobile/statistics/TransactionPage.vue:96`、`:171`。
- 按账户流入 / 流出不是普通份额：store 的条目 percent 使用“条目值 / 最大账户值”，页面关闭该指标的百分比文字。因此不能把其进度条当成所有账户加起来 100% 的占比。依据：`src/stores/statistics.ts:709`；`src/views/base/statistics/StatisticsTransactionPageBase.ts:283`。
- 首页支出分类排行采用另一条轻量逻辑：只取 Expense，按首页账户 / 分类排除项（含父 ID）过滤，不因账户 / 分类 Hidden 自动跳过；按**有符号排行总额**求百分比，最后截取前 N 项，分母不是前 N 项合计。缺汇率则跳过并标 incomplete。它与 06-01 的正数分母不能混写成同一算法。依据：`src/views/base/overview/ExpenseCategoryRankingWidgetBase.ts:54`。
- 储蓄率为 `(收入−支出)/收入×100`；收入为 0 且支出为 0 显示 0，收入为 0 但有支出显示 `-`。移动“本月支出进度”的进度为“当前日 / 本月天数”，估计月末支出为“本月支出 / 该比例”，**不是预算额度消耗率**。依据：`src/views/base/overview/PeriodStatisticsWidgetBase.ts`；`src/views/mobile/overview/widgets/MonthlyExpenseProgressWidget.vue:67`。

**日期与趋势聚合口径：** 期间收支 / 分类 / 收支趋势可在 ApplicationTimezone 与交易固定 TimezoneUtcOffset 间选择；源码默认 ApplicationTimezone，后端根据该选项过滤当地日期时间 / 年月。资产趋势则按请求客户端时区归日，接口不带该切换参数；移动界面也不对资产趋势提供分类、标签、关键词过滤。服务端只返回已发生变动日及必要期初项，前端将中间空白日期与未变动账户以前次余额补齐；首尾空白区间和无数据状态的完整表现「待源码/实测确认」。移动收支趋势以月为基础，月 / 季 / 年 / 财年用 Sum；资产趋势支持日 / 月 / 季 / 年 / 财年，用 Last，不能把多天余额相加当成月资产。依据：`src/core/timezone.ts:90`；`pkg/services/transactions.go:2188`、`:2455`、`:196`；`src/stores/statistics.ts:872`；`src/core/statistics.ts` 的 `ChartDateAggregationType`；`src/views/base/statistics/StatisticsTransactionPageBase.ts:213`；`src/views/mobile/statistics/TransactionPage.vue:224`、`:256`。

### 6.3 多币种折算、汇率时间与缺失降级

**本轮已核实的总览和基础统计链，由前端折算到用户默认币种。历史统计使用的是 store 当前保存的最新 / 最近缓存快照，不是逐笔交易日或资产曲线日的历史汇率。** 这不等于每次打开页面都联网拿到最新报价，也不代表已具备历史汇率收益核算。依据：`src/stores/exchangeRates.ts`；`src/stores/overview.ts:176`；`src/stores/statistics.ts:1133`。

| 问题 | 源码体现的口径 | 证据与边界 |
| --- | --- | --- |
| 汇率由谁提供，谁折算 | 后端 LatestExchangeRateHandler 获取包含数据源、更新时间、BaseCurrency 和汇率列表的快照；上述金额 API 返回原币金额，不将其统一成用户默认币种。前端按账户币种及 `currentUserDefaultCurrency` 折算。 | `pkg/api/exchange_rates.go:32`；`pkg/models/exchange_rate.go:38`；`pkg/api/transactions.go:817`、`:616`、`:752`；`src/stores/account.ts:478`；`src/stores/statistics.ts:1133`。 |
| 折算公式与精度 | 同一基准快照下 `目标金额 = 原金额 × toRate / fromRate`，使用 BigDecimal。首页资产 / 期间收支、分类与趋势等调用方常在折算后 `truncate()` 到原存储整数尺度，再累加；不是统一“最后求和后四舍五入”。 | `src/lib/numeral.ts:579`；`src/stores/overview.ts:176`；`src/stores/account.ts:478`；`src/stores/statistics.ts:1133`。不同聚合粒度先截断可能产生尾差，跨页尾差实测「待源码/实测确认」。 |
| 最新与历史的区别 | 汇率 store 只有 `latestExchangeRates` 快照和缓存时间；换算函数只收 amount / fromCurrency / toCurrency，不收交易日期。所有历史月与历史日余额使用同一当前快照。 | `src/stores/exchangeRates.ts:53`、`:294`；`src/stores/statistics.ts:795`、`:872`、`:1133`。据此可推导：只刷新汇率、不改交易，也可能改变历史图的默认币种金额。 |
| 缓存 / 自动刷新 | 存 localStorage 的 `ebk_app_exchange_rates`；自动更新受设置开关控制。非 force 情况，报价更新时间与现在同日，或获取缓存时间与现在同小时，可直接复用。正保留期可按秒清理；0 不按期限清理，负值为禁用缓存。网络失败 reject，没有在 catch 中主动抹掉既有快照。 | `src/stores/exchangeRates.ts:26`、`:142`、`:173`、`:179`。可继续使用尚存快照，但不能承诺所有过期数据都保留：清理调用可选择同时重置 store。 |
| 没有可用汇率 | 非零金额若缺快照、来源币或目标币汇率则返回 null；0 金额直接返回 0；同币种在上述调用方直接使用原金额。不会自动按 1:1 折算，也不会从转账两端金额反推出全局报价。 | `src/stores/exchangeRates.ts:294`；`src/stores/overview.ts:176`；`src/stores/statistics.ts:1133`。非法 / 零汇率的完整数值校验与异常显示「待源码/实测确认」。 |
| 首页缺汇率降级 | 资产 / 负债 / 净资产只累加可计算部分，返回 `suffix='+'`；期间收支分别标 incompleteIncome / incompleteExpense，净收入合并标志。支出排行也保留 incomplete。 | `src/stores/account.ts:478`、`:514`、`:550`；`src/stores/overview.ts:176`；`src/views/base/overview/PeriodStatisticsWidgetBase.ts`；`src/consts/numeral.ts:9`。这里的 `+` 表示有金额未纳入，不是算术正号。 |
| 分类 / 趋势缺汇率降级 | 分类 / 收支趋势将无法折算的响应项留 null 并跳过；当前账户资产分布、按币种资产分布也跳过；资产趋势同样跳过未折算项。本轮这些计算数据中未见与首页一致的 incomplete 字段，不能描述为全站统一有醒目标识。 | `src/stores/statistics.ts:542`、`:618`、`:968`、`:1133`、`:1195`。整个图可能呈现部分金额或无数据，实际页面提醒覆盖「待源码/实测确认」。 |
| 自定义汇率 | 前端可查看是否为 user_custom 数据源，增删自定义汇率通过服务端 API，再更新快照；参考项目的“自定义”不是已实现本地离线维护。 | `src/stores/exchangeRates.ts:60`、`:234`、`:265`；`pkg/api/exchange_rates.go:43`、`:76`。新项目的本地手工汇率须另行实现。 |

已读 `getLatestExchangeRates` 的成功分支只有在缓存启用时更新 `latestExchangeRates` 并落 localStorage；禁用缓存时虽返回请求结果，却不在该分支更新 store。其他调用方是否接回结果及禁用缓存后的图表行为为「待源码/实测确认」。依据：`src/stores/exchangeRates.ts:179`。本轮没有扩展成汇率服务可用性 / 数据源覆盖审计。

### 6.4 移动端覆盖与桌面差异

`mobile.ts` 的路由存在表示页面入口已注册，不等于全部选项已验收；反过来，**没有独立路由也不能判定缺少功能**，弹层和共享编辑页是本项目常见实现。以下对照必要时核对页面内联入口；“未见”均限于所列源码范围。

| 业务范围 | 移动端已确认入口 / 能力 | 与桌面关系及证据 |
| --- | --- | --- |
| 总览与布局（01） | `/`、`/settings/overview_layout`；资产摘要、账户余额、未对账数、本月收支 / 支出进度、期间收支、净收入 / 储蓄率、支出排行、近期交易、交易 / 计划日历及快捷记账组件。 | 双端具备；移动组件名单按 `MOBILE_OVERVIEW_WIDGET_DEFINITIONS` 确认，不承诺与桌面相同数量 / 设置。`src/router/mobile.ts:129`、`:251`；`src/consts/overview_layout.ts:819`；`src/views/mobile/overview/`。 |
| 日常记账与浏览（02） | `/transaction/list`、`/transaction/add`、`/transaction/edit`、`/transaction/detail`、金额过滤页；ListPage 内有列表 / 日历 / 图库三种模式；EditPage 内有图片、地图与 AI 文本识别等入口。 | 日历 / 图库 / 附件没有独立路由也确实存在；不能列为移动缺失。`src/router/mobile.ts:163`；`src/views/mobile/transactions/ListPage.vue:42`；`src/views/mobile/transactions/EditPage.vue`。 |
| 账户与对账（03） | `/account/list`、新增 / 编辑、`/account/reconciliation_statements`、`/account/move_all_transactions`；账户列表动作还可清空账户交易。 | 对账、迁移、清理在移动端均有入口；补齐第一轮对清理入口的证据。`src/router/mobile.ts:188`；`src/views/mobile/accounts/ListPage.vue:157`。 |
| 分类 / 标签（04-01/02） | 分类全部 / 列表 / 新增 / 编辑 / 预设；标签列表、标签组列表。 | 双端有业务入口；自定义图标管理见下表，不能由能选图标推断能管理上传库。`src/router/mobile.ts:318`。 |
| 模板 / 计划（05） | `/template/list`、`/schedule/list`；模板新增 / 编辑复用 TransactionEditPage，计划字段在同一编辑体系。 | 没有单独 `/schedule/edit` 不能判定不能编辑计划。`src/router/mobile.ts:353`；`src/views/mobile/transactions/EditPage.vue`；`src/views/mobile/schedules/ListPage.vue`。 |
| 基础统计（06-01/02） | `/statistic/transaction`、`/statistic/settings`；同一统计页能切分类、趋势、资产趋势，支持账户 / 分类 / 标签过滤页，具体可用过滤取决于分析类型。 | 分类为饼图 / 条形列表；移动趋势实际使用 TrendsBarChart，并非桌面所有图表形态。`src/router/mobile.ts:213`；`src/views/mobile/statistics/TransactionPage.vue:16`、`:213`、`:238`；`src/core/statistics.ts`。 |
| 数据管理（07） | `/user/data/management`；统计数量、导出 CSV / TSV、清空数据等内联动作。 | 移动“Import Presets 数量”不等于导入预设管理；文件导入流程见下表。`src/router/mobile.ts:303`；`src/views/mobile/users/DataManagementPage.vue:28`、`:33`。 |
| 汇率（08） | `/exchange_rates`、`/exchange_rates/update`；列表与自定义修改页。 | 双端存在汇率能力，路径不同不表示功能缺失。`src/router/mobile.ts:283`；`src/views/base/ExchangeRatesPageBase.ts`。 |
| 账号与设置（10 / 11） | 登录、注册、解锁、资料、2FA、会话、应用锁、偏好、字号、图表配色、账户类别顺序、设置云同步与缓存管理。登录页还有忘记密码弹层及第三方登录入口；资料页有重发验证邮件。 | 忘记密码 / OAuth 登录不能仅因缺独立路由判为移动不支持；最终回调 / 邮件落地路径仍须结合桌面路由实测。`src/router/mobile.ts`；`src/views/mobile/LoginPage.vue:55`；`src/views/mobile/users/UserProfilePage.vue:563`。 |

| 桌面有、移动缺少对应入口 / 形态的部分 | 核对结果与边界 | 证据 |
| --- | --- | --- |
| Insights Explorer（06-03/06-04） | 桌面有 `/insights/explorer`，移动路由没有对应页面；本轮仅列差异，不深挖实现。 | `src/router/desktop.ts:152`；对照完整 `src/router/mobile.ts`。 |
| 自定义图标管理（04-03） | 桌面 `/custom_icon/list`，移动路由未注册对应管理页。此结论是管理页缺失，移动选用已存在图标的支持情况另看编辑组件。 | `src/router/desktop.ts:194`；`src/router/mobile.ts`。 |
| 导入预设管理（07-03） | 桌面 `/presets/import/list`，移动无对应管理路由；移动数据管理只显示预设数量。 | `src/router/desktop.ts:199`；`src/views/mobile/users/DataManagementPage.vue:28`。 |
| 文件导入 / 映射 / 检查与批量新增整理（07-01/02/04、02-04） | 桌面交易列表挂载 ImportDialog 与 BatchAddDialog；移动交易列表未见对应挂载 / 操作入口，mobile.ts 也无独立替代页。只能确认当前已读移动入口缺少这些桌面工作流，其他接入方式「待源码/实测确认」。 | `src/views/desktop/transactions/ListPage.vue:704`、`:706`；`src/views/mobile/transactions/ListPage.vue`；`src/router/mobile.ts`；第一轮 `src/views/desktop/insights/dialogs/`。 |
| 桌面特有总览组件 | 桌面有 IncomeExpenseTrend、NetAssetsTrend、TransactionCalendarHeatmap 三种组件，移动组件定义没有；移动新增 AddTransactionButton。**移动统计页有趋势，不等于移动首页也有同名趋势组件。** | `src/consts/overview_layout.ts:58`、`:819`。 |
| 基础统计的桌面特有表现 | CategoricalChartType.Radar、ChartDataType.Overview 标记 desktopOnly；移动分类类型列表不包含它们。收支 / 资产趋势在移动页渲染条形列表，不等同桌面的面积、气泡、K 线等图形全部可用。 | `src/core/statistics.ts:15`、`:124`；`src/views/mobile/statistics/TransactionPage.vue:16`、`:213`、`:238`。 |
| 桌面安全页的外部身份绑定 / 令牌生成 | 桌面 Security 页面有绑定 / 解绑外部身份、Generate Token 弹窗；移动资料 / 会话页及路由未见对应管理操作。不能与“移动可以第三方登录 / 查看会话”混为一谈。 | `src/views/desktop/users/UserSecuritySettingPage.vue:70`、`:138`；`src/views/mobile/users/UserProfilePage.vue`；`src/views/mobile/users/SessionListPage.vue`；`src/router/mobile.ts`。 |
| 邮件验证 / 重置密码 / OAuth 回调专页 | 桌面分别注册 `/verify_email`、`/resetpassword`、`/oauth2_callback`；移动无相同专页。移动已有发送链接 / 发起登录入口，因此这里仅确认落地页形态差异，最终跳转 / 回到移动流程「待源码/实测确认」。 | `src/router/desktop.ts:276`、`:290`、`:297`；`src/views/mobile/LoginPage.vue`；`src/router/mobile.ts`。 |
| 开发工具页面 | 桌面 `/settings/developer_tools`，移动无对应路由；本轮不深挖维护 / CLI。 | `src/router/desktop.ts:249`；`src/router/mobile.ts`。 |

上述“移动端”指参考项目的移动 Web / Framework7 界面，**不能当作已存在 Flutter 或 Android 原生实现的证据**。新项目只迁移产品规则与适用交互，具体原生组件、后台行为与设备权限均待新项目实现 / 实测。

## 7. Android 离线优先版 MVP 分层建议

### 7.1 目标与分层口径

本节是**新项目范围建议**，不是参考项目已实现功能的结论。项目约束采用用户明确定位：**Flutter、Android 移动端优先、本地 SQLite 为唯一事实源；同步、自动汇率、AI 为可选增强。** 所有账单列表、余额与统计都读本地 SQLite；网络响应只有经过本地领域校验并提交本地事务后才改变账务事实。首启可在无账号、无网络、无云服务条件下完成创建账户 → 记账 → 查询 → 查看余额 / 基础统计 → 导出。

层级含义如下；一个二级模块只指定一个**主层级**，表中再说明首版保留子集与延后部分。标为 P0 不表示照搬该模块的所有小组件、图表和高级选项；标为“舍弃”指本 Android 产品路线不复刻该完整模块，不是判定参考项目没有价值。

| 层级 | 判断标准 | 交付边界 |
| --- | --- | --- |
| P0 首版离线闭环 | 没有它会让日常账务无法完成、金额难以解释或数据无法带走。 | 以固定页面、少量必要设置和可靠本地事务交付；不要求登录、同步或实时行情。 |
| P1 离线体验完善 | 能完全在本地运行，但不是首次完成记账闭环的必要条件。 | 在本地账务与基础统计口径稳定后扩展；优先减少重复输入、改善查账和迁移。 |
| P2 在线增强 | 需要外部服务 / 在线账号，或服务价值主要来自跨设备、自动获取和识别。 | 明确开关、网络失败可退出 / 重试，核心本地写账持续可用；在线结果不成为第二套账务事实源。 |
| 舍弃 | 桌面重交互、脚本 / 外部 Agent 接入、服务端实例运维，或当前移动定位下收益较低。 | 不为兼容这类功能引入编辑器、脚本执行器、对外服务端或管理员产品界面。 |

### 7.2 第 2 节全部 47 个二级模块分层

下表编号与名称逐项对应第 2 节；参考入口用于说明沿用的业务来源，**优先级与裁剪理由属于本次设计建议**。统计 / 汇率依据以第 6 节为准，其余沿用第 2～5 节已记录证据，未在本轮重查全部实现。

| 编号 | 二级模块 | 建议主层级 | 范围与理由 | 参考入口 |
| --- | --- | --- | --- | --- |
| 01-01 | 总览指标与小组件 | **P0 首版离线闭环** | 固定首页：净资产 / 资产 / 负债、本月收支 / 结余、近期账单和新增按钮。首版不交付全套小组件库；保证统计范围可解释、缺汇率可见。 | `src/views/mobile/overview/`；第 6.2～6.3 节。 |
| 01-02 | 总览布局与组件设置 | **P1 离线体验完善** | 首版固定布局，后续提供有限卡片开关 / 排序；不移植桌面自由栅格，减少手机端配置成本。 | `src/views/mobile/overview/LayoutEditorPage.vue`；`src/consts/overview_layout.ts`。 |
| 02-01 | 交易录入与维护 | **P0 首版离线闭环** | 收入、支出、转账、初始余额及其增改删；金额 / 日期 / 账户 / 分类 / 备注完整，双账户原子性和删除回退必须正确。余额调整沿用已核实的基线约束，首版不额外承诺任意时点盘点调差。 | `pkg/services/transactions.go`；第 4.1 / 5.1 / 5.2 节。 |
| 02-02 | 账单列表、日历与图库 | **P0 首版离线闭环** | 先交付按日期分组列表、分页、详情和月合计；日历 / 图库随 P1 附件能力增加，首版不要求三种视图齐备。 | `src/views/mobile/transactions/ListPage.vue`；第 4.2 节。 |
| 02-03 | 搜索与组合筛选 | **P0 首版离线闭环** | 日期、类型、账户、分类、金额与备注关键词；查询语义本地执行。标签条件随标签模块 P1，复杂条件编辑不阻塞首版。 | `pkg/services/transactions.go:2986`；第 4.3 节。 |
| 02-04 | 批量录入与整理 | **P1 离线体验完善** | 从多选删除 / 改分类入手，再考虑批量录入和换账户；必须显式选择全批原子或逐笔结果，不能沿用含糊的部分成功反馈。 | `pkg/api/transactions.go:1657`；第 4.4 节。 |
| 02-05 | 交易图片附件 | **P1 离线体验完善** | 拍照 / 选择图片、压缩、离线查看；本地文件配合 SQLite 元数据，备份时包含附件。云上传属于后续增强，不能作为保存凭证的前置条件。 | `pkg/models/transaction.go`；`src/views/mobile/transactions/EditPage.vue`。 |
| 02-06 | 交易位置与地图 | **P2 在线增强** | 可选地图展示 / 选点，优先级低于账务；原始坐标可作为本地附加字段，但地图供应商与网络不可阻塞记账。具体 Android 权限与离线地图能力待设计 / 实测。 | `src/views/mobile/transactions/EditPage.vue` 的 map-sheet；第 2.2 节。 |
| 03-01 | 账户与子账户管理 | **P0 首版离线闭环** | 先支持常用类别的独立叶子账户、币种、隐藏和排序；两级组合账户放 P1，首版无需依赖父账户容器才能记录银行卡 / 现金。模型预留稳定 ID 与引用。 | `pkg/models/account.go`；第 4.5 节。 |
| 03-02 | 余额、资产负债与信用卡信息 | **P0 首版离线闭环** | 初始余额、存储余额投影、资产 / 负债符号及总额是必需；账单日 / 额度展示可随 P1，自动出账 / 利息不纳入。流水能重建并校验余额。 | `pkg/services/accounts.go:220`；第 4.6 / 6.2 节。 |
| 03-03 | 对账单与对账进度 | **P1 离线体验完善** | 本地逐笔期初 / 期末与对账水位，帮助长期查错；不扩成银行联网匹配。水位不等同每笔人工勾销，产品描述要准确。 | `pkg/services/transactions.go:106`；第 4.7 节。 |
| 03-04 | 账户交易迁移与清理 | **P1 离线体验完善** | 首版先支持普通编辑 / 删除，后续增加同币种迁移和账户级清理；必须处理转账对侧、初始余额、附属关系与失败恢复。 | `pkg/services/transactions.go:1649`、`:2111`；第 4.8 节。 |
| 04-01 | 两级交易分类与预设 | **P0 首版离线闭环** | 收入 / 支出 / 转账分类、两级归组、基础预设和维护；使用内置图标即可。删除引用、父子类型约束统一由本地域规则校验。 | `pkg/models/transaction_category.go`；第 4.9 节。 |
| 04-02 | 标签与标签分组 | **P1 离线体验完善** | 分类足以支撑首版；随后增加轻量标签与过滤，分组可再晚于标签本体。处理集合关系与重名，不引入服务端依赖。 | `pkg/models/transaction_tag.go`；第 4.10 节。 |
| 04-03 | 自定义图标管理 | **舍弃** | 当前路线使用内置账户 / 分类图标与颜色；不建设上传、排序、引用检查组成的自定义图标库。以后若需求明确再单独评估。 | `src/router/desktop.ts:194`；第 6.4 节。 |
| 05-01 | 普通记账模板 | **P1 离线体验完善** | 常用交易模板本地保存、选用后确认入账，直接改善移动端重复输入；不要求云端模板库。 | `pkg/models/transaction_template.go`；第 4.11 节。 |
| 05-02 | 计划交易与周期生成 | **P1 离线体验完善** | 本地计划预览、打开应用时到期检查与补记、持久化发生键防重；首版不承诺应用关闭后严格准点入账。后台任务只是触发优化，可选云调度另列 P2。 | 第 5.4 节；`pkg/models/transaction_template.go`。 |
| 06-01 | 分类与账户收支分析 | **P0 首版离线闭环** | 日期 / 账户范围、分类收入支出排行 / 占比、金额明细与下钻账单；先一种饼图或条形列表即可。统一负值、隐藏、缺报价规则，避免总额 / 占比不一致。 | 第 6.1～6.3 节；`src/stores/statistics.ts:1195`。 |
| 06-02 | 收支与资产趋势 | **P1 离线体验完善** | 先做月收支 / 结余及日终净资产趋势，再增加更长周期；余额按 Last，期间流量按 Sum。不复刻所有图表类型或历史汇率收益核算。 | 第 6.2 节；`src/views/mobile/statistics/TransactionPage.vue:224`、`:256`。 |
| 06-03 | 自定义查询与数据表 | **舍弃** | 属桌面重型探索界面，手机首版由组合筛选与固定统计覆盖主要需求；依用户要求不继续深挖。 | `src/router/desktop.ts:152`；第 2.6 / 6.4 节。 |
| 06-04 | 自定义图表与脚本 | **舍弃** | 不引入脚本编辑 / 执行环境，减少移动交互、维护和测试面；固定统计足够支撑定位。 | `src/views/desktop/insights/`；第 2.6 节。 |
| 07-01 | 多来源账单导入 | **P1 离线体验完善** | 从少量明确格式与参考项目迁移需求做起，完全本地解析 / 检查 / 入账；不把全部银行与支付格式兼容当作一个首版任务。支持来源清单待产品选择。 | `pkg/converters/transaction_data_converters.go`；第 2.7 节。 |
| 07-02 | 自定义 CSV / Excel 映射与处理 | **舍弃** | 不复刻完整自定义映射 / 规则 / 脚本工作台；若导入需要，保留有限列匹配作为 07-01 子集即可。不能因此推定首版支持任意表格。 | `src/views/desktop/transactions/import/tabs/`；第 2.7 节。 |
| 07-03 | 导入预设管理 | **P1 离线体验完善** | 随选定导入器保存本地来源 / 列匹配参数，优先提供最近使用配置；不保存可执行脚本，也不必建设复杂独立预设中心。 | `pkg/models/import_preset.go`；第 2.7 / 6.4 节。 |
| 07-04 | 导入进度与结果检查 | **P1 离线体验完善** | 与 07-01 同时交付预览、账户 / 分类映射、行错误、重复提示与明确提交结果；导入器不能先上线、检查流程无限后置。 | `pkg/models/transaction.go` 的导入响应；第 2.7 节。 |
| 07-05 | 交易数据导出 | **P0 首版离线闭环** | 提供本地可保存 / 分享的 CSV，确保数据可带走；另补本产品完整本地备份 / 恢复，见 7.3，不能把 CSV 宣称为完整备份。 | `src/views/mobile/users/DataManagementPage.vue:33`；第 2.7 节。 |
| 07-06 | 数据量查看与清空 | **P1 离线体验完善** | 数据量 / 附件占用与有范围的清空是后续管理能力；整库重置放明确设置入口，不把清空作为释放缓存的手段。 | `src/views/mobile/users/DataManagementPage.vue`；第 2.7 节。 |
| 08-01 | 多币种账户与金额展示 | **P0 首版离线闭环** | 模型从首版携带币种；支持原币余额 / 双金额转账，默认币种可改。跨币种总额可使用本地手工估值报价，缺报价显示原币分组与未折算项；不得悄悄按 1:1 或无提示漏算。 | 第 5.1 / 6.3 节；`pkg/models/account.go`。 |
| 08-02 | 汇率查看、更新与自定义 | **P2 在线增强** | 主层级指自动报价获取、刷新与数据源管理。为支撑 08-01，**最低限度手工报价录入 / 日期标记前置为 P0 本地子集**；复杂汇率管理后置。自动报价只写入本地报价表，不影响离线原币记账。 | `src/stores/exchangeRates.ts`；第 6.3 节。 |
| 09-01 | 文本识别记账 | **P2 在线增强** | 识别结果为待确认草稿，用户确认后才经本地记账服务写 SQLite；超时或离线时直接手工记账。端侧模型如另选属于新方案，本轮未核实。 | `src/components/mobile/AITextRecognitionSheet.vue`；第 2.9 节。 |
| 09-02 | 票据图片识别记账 | **P2 在线增强** | 基于 P1 本地附件选择启用识别；金额 / 币种 / 日期须能人工修正，识别与附件本地保存解耦。先单张，不复刻桌面批量票据工作台。 | `src/views/mobile/transactions/EditPage.vue`；第 2.9 节。 |
| 09-03 | AI 图表代码助手 | **舍弃** | 与已舍弃的脚本图表功能强相关，无需为手机基础统计保留代码生成链。 | `src/views/desktop/insights/ExplorerPage.vue`；第 2.9 节。 |
| 09-04 | MCP 工具访问 | **舍弃** | 当前路线不对外提供 MCP 服务，不给离线账务引入对外 HTTP / 令牌产品面；本轮按要求不深挖。 | 第 2.9 节的 `pkg/mcp/` 记录。 |
| 09-05 | API Token 与 Agent 脚本 | **舍弃** | 独立 Android 本地应用无需复刻服务端 API Token 和 Bash / PowerShell 脚本；未来同步认证不等同这套对外 Agent 接入。 | `pkg/api/tokens.go`；第 2.9 节。 |
| 10-01 | 注册、登录、邮箱验证与找回密码 | **P2 在线增强** | 仅在用户主动启用云同步等在线账号时需要；本地账本首次使用、日常写账与数据恢复不以注册登录为门槛。 | `src/router/mobile.ts`；第 2.10 / 6.4 节。 |
| 10-02 | 个人资料与密码维护 | **P2 在线增强** | 云账号昵称 / 邮箱 / 密码与本地账务分离；默认币种、日期格式等本地必需项移到 11-01，不因本模块后置而缺失。 | `src/views/mobile/users/UserProfilePage.vue`；第 2.10 节。 |
| 10-03 | 双因素认证与恢复码 | **P2 在线增强** | 用于可选云账号认证；本地设备解锁由 10-06 负责，不强制用户为离线记账配置 TOTP。 | `src/views/mobile/users/TwoFactorAuthPage.vue`；第 2.10 节。 |
| 10-04 | 第三方登录与绑定管理 | **P2 在线增强** | 仅在在线账号确有需求时建设；先明确本地账本绑定 / 换绑和退出后的数据归属，再扩展第三方身份。 | `src/views/mobile/LoginPage.vue`；第 2.10 / 6.4 节。 |
| 10-05 | 登录会话与令牌管理 | **P2 在线增强** | 服务于多设备在线账号；退出云会话不应删除或锁死本地账务，撤销远端授权与本机删除是独立动作。 | `src/views/mobile/users/SessionListPage.vue`；第 2.10 节。 |
| 10-06 | 应用锁与本机解锁 | **P1 离线体验完善** | 增加本机锁及 Android 适用的解锁交互；不照搬浏览器 WebAuthn。具体凭据存储、失败恢复和系统能力待设计 / 设备实测。 | `src/views/base/settings/AppLockPageBase.ts`；第 2.10 节。 |
| 10-07 | 交易可编辑范围 | **P1 离线体验完善** | 默认可维护自己的全部本地账务；后续增加对账截止等自我防误改规则，不包装成服务端权限系统。导入 / 清理等入口须一致。 | `pkg/models/user.go` 的 TransactionEditScope；第 4.7 节。 |
| 11-01 | 语言、时区与地区格式 | **P0 首版离线闭环** | 至少明确默认币种、账本统计时区、日期 / 金额格式与每周起始日；首版选定有限语言。设置本地保存，不借用云用户配置才可启动。 | `src/core/timezone.ts:90`；`src/core/setting.ts`；第 6.2 节。 |
| 11-02 | 外观与记账偏好 | **P0 首版离线闭环** | 保留直接影响录入 / 阅读的基础项，如金额显隐、草稿、常用选择与文字适配；布局、全套图表色板 / 定位偏好随 P1/P2，不首版照搬全部选项。 | `src/views/base/settings/AppSettingsPageBase.ts`；第 2.11 节。 |
| 11-03 | 应用设置云同步 | **P2 在线增强** | 可选同步本地设置；若增加业务数据同步，另建协议与冲突处理，不能以参考“设置云同步”替代账务同步设计。同步合并结果仍提交本地 SQLite。 | `src/views/base/settings/AppCloudSyncPageBase.ts`；第 2.11 / 3.4 节。 |
| 11-04 | 浏览器缓存管理 | **P1 离线体验完善** | 以 Android 本地可再生资源 / 报价缓存管理替换浏览器缓存页；SQLite 账本和未备份附件不是可随意清除的缓存，必须分类展示。 | `src/views/base/settings/AppBrowserCacheSettingPageBase.ts`；第 2.11 节。 |
| 12-01 | 用户维护与功能限制 | **舍弃** | 不建设自托管实例管理员 / CLI 用户维护；本地所有者和可选云账号连接设置已足够。依要求不继续深挖。 | 第 2.12 节的 `cmd/user_data.go` 记录。 |
| 12-02 | 健康检查、日志与数据维护 | **舍弃** | 舍弃服务端健康检查、CLI 和独立运维产品面；**本地数据库迁移、完整性检查与诊断属于基础工程，仍需做**，见 7.3。 | 第 2.12 节的 `pkg/api/healths.go` / `cmd/` 记录。 |

按主层级计数：**P0 12 项、P1 16 项、P2 10 项、舍弃 9 项，共 47 项**。其中“手工报价前置”和“P0 模块的高级视图后置”已在对应行显式说明，不能把这个计数直接解释为完整功能实现工作量。

### 7.3 不应漏掉的本地基础能力与验收口径

以下为满足新项目约束所需的**补充建议**，不冒充第 2 节已有独立模块，也不暗示参考项目已具备这些离线实现。

| 能力 / 决策 | 建议阶段 | 最小交付与验收边界 |
| --- | --- | --- |
| 本地事实源与领域事务 | P0 | Flutter 页面 / 统计只读 SQLite 或由其构建的投影；一笔转账、双方流水 / 关联和余额更新一个本地事务。稳定本地 ID、金额整数尺度、外键式引用校验、数据库迁移与失败回滚从首版建立。云端不可越过本地提交直接改屏幕上的“最终余额”。 |
| 余额 / 统计一致性 | P0 | 以账务流水重建余额并与持久化投影核对；明确收入支出排除转账 / 调整、资产包含其余额贡献。用新增 / 修改 / 删除跨币种转账、负值收支、信用卡负余额、初始余额验证一致性。 |
| 隐藏与统计范围分离 | P0 | 建议将“在账户列表隐藏”和“排除统计”分成两个概念：隐藏仅改变界面，统计范围由明确选项控制；首页与统计页展示范围并保持一致。这是主动统一参考项目差异，**不宣称完全复刻原逻辑**。 |
| 本地报价与缺汇率提示 | P0 最小子集；自动更新 P2 | 首版原币数据始终可用；本地手工报价保存来源 / 日期，统一估值明确标报价时点。缺失时显示按币种分组和未折算金额，统一给总额 / 图表加不完整标志。首版选择“按当前本地报价估值”，不声称历史汇率收益；自动报价只替换本地报价记录，变化应可解释。 |
| 占比与符号统一 | P0 | 明确负值收支如何抵扣；建议先按最终分类净额归组，图形、文字占比与总额使用同一显式可见范围；净额≤0 的项保留金额解释，正向占比分母单独标明。不要无说明复刻“隐藏条目仍计分母”的差异。具体负值交互在设计稿中确认。 |
| 完整本地备份 / 恢复 | P0 补充 | 在 CSV 导出之外，提供本产品可恢复的账本包，包含账户 / 分类 / 交易 / 报价 / 必要设置与格式版本，P1 附件加入时扩展附件清单；恢复前校验、以事务提交并验证金额。**SQLite 是运行时唯一事实源，不妨碍用户导出与恢复一致快照。** 参考 CSV 是否可恢复全量信息仍按第 2.7 节待确认，不借用其能力承诺。 |
| 计划发生记录与补记 | P1 | 本地持久化发生键、执行结果与补记水位；重启 / 重复触发只入账一次；关闭期间漏过日期的补记 / 确认规则清楚。Android 后台准点执行能力与采用方式待平台 / 设备实测，不先做保证。 |
| 业务数据同步 / 云调度 | P2 新增能力 | 作为原 11-03 以外的新增范围单列：出入站操作幂等、修订 / 墓碑、引用冲突、计划发生键与失败队列必须有设计。远端数据导入本地后再参与余额 / 统计；没有联网不影响本地记账。此处是范围建议，尚未选择同步服务或 Flutter 依赖。 |

建议首版验收集中在三组场景：**完全断网完成账务闭环；崩溃 / 重启后交易与余额仍一致；导出完整备份并在空库恢复后账单、余额和统计一致。** P1 再验收计划补记、导入检查与附件恢复；P2 才验收多设备冲突和在线增强失败降级。实现方案、Android 平台细节与性能指标留待新项目设计 / 实测，不从参考源码外推。

