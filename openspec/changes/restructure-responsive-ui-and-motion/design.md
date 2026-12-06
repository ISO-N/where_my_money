# Design

## Context

动机见 `proposal.md`。影响实现的现状事实（已在本次规划中逐项核对代码）：

- `lib/ui/core/layout.dart` 320 行：只有 `kWideLayoutBreakpoint = 600` 与 `kContentMaxWidth = 720`；`ContentWidth` 全库仅被 `ledger_shell.dart` 与 `statistics_page.dart` 调用（2 处），29 个 `Navigator.push` 页面没有任何宽度上限，在平板上字段拉满整屏。
- 断点判定全库只有一处：`ledger_shell.dart` 的 `MediaQuery.sizeOf`；`LayoutBuilder` 仅出现在 4 个文件。若逐页各写一遍判断，会重演上一份变更批评过的多实现问题。
- 滚动与动效原语缺失：`CustomScrollView`、`NestedScrollView`、`PageView`、`DraggableScrollableSheet`、`Hero`、`AnimatedSize`/`AnimatedSwitcher`/`AnimatedContainer`/`TweenAnimationBuilder`、`HapticFeedback`、`FontFeature`、`MediaQuery.disableAnimationsOf`、`PageRouteBuilder` 均为 0 处。
- 模态层现状：`showModalBottomSheet` 出现在 2 个文件，`showDialog` 13 个文件；`InfoRow` 硬编码 `width: 96`，有 46 处调用；`StickyActionBar` 顶线常驻、按钮恒为水平并排；`HiddenBadge` 用 `surfaceContainerHighest`；`kIncomeMoneyColor = 0xFF2E7D32`；支出直接用 `scheme.error`；分类色板在 `pickers.dart`，12 色为旧值。
- 横向滚动分段条 7 处，其中流水 4 类交易与计划 5 类频率两处会与 Android 全面屏侧滑返回手势冲突。
- 测试面：`test/widget/` 18 文件 5758 行，库内 272 个稳定 `Key`；9 个用例把视口设为 1080 宽（落在 Expanded），其余走 flutter_test 默认 800×600（落在 Medium）。
- 上一份 `restructure-ui-layout` 已归档，其 `design.md` 明确拒绝了三档断点、平板双栏、选择器搜索与视觉重做；本次是有意反转，见 Decisions 中的「反转既有决策」。

约束：`material_ui` 统一入口，不引入状态管理库、路由库或动画库；不动 Drift schema 与账本版本；界面文案中文直接写常量，无 ARB 流程。

## Goals / Non-Goals

**Goals:**

- 让三档断点成为唯一布局判定来源，页面按它选择版面，而不是各自写宽度判断。
- 把视觉与动效收敛为可引用的 token 层，页面不再硬编码色值与时长。
- 在单份变更内建立阶段检查点，使底座、路由、版面、动效四层可以分批验收，而不是最后一次性回归。
- 保留全部既有入口可达性与返回语义：任何被移到溢出菜单或模态层的操作仍从原页面到达。

**Non-Goals:**

- 不重写任何 ViewModel、Controller、Repository 或用例；不改任何写入、校验、依赖阻塞与草稿流程。
- 不改四个一级入口文案与顺序（`offline-ledger` 已规定），不改分区状态保留与显式刷新的机制。
- 统计页本期不重排版面，只跟随统一限宽；不在本次引入新统计口径。
- 不做国际化文件、不引入暗色主题、不做桌面/Web 适配。
- 不为 15 位上限做新的金额模型，只在展示层保证不折行不溢出。

## Decisions

### D1 断点收敛为 `Breakpoints.of(context)`，三档枚举单一来源

新增 `ResponsiveClass { compact, medium, expanded }` 与解析函数，`600` / `840` 为唯一阈值常量，`layout.dart` 保持既有 `kWideLayoutBreakpoint` 作为兼容别名以免一次性打断现有引用。页面用 `Breakpoints.of(context)` 取当前档位，不直接读 `MediaQuery.sizeOf`。

理由：现状只有壳层判一次，页面无从得知档位；若每页自己写 `LayoutBuilder` + 魔法数字，会立刻分叉出多套阈值。备选是把阈值放在每个页面的 `LayoutBuilder` 里，改动面小但无法保证一致，不采用。

### D2 限宽放大与栅格启用必须同批，`ContentWidth` 默认保持 760dp

`ContentWidth` 增加档位感知的 `maxWidth` 解析：紧凑不限、medium `760`、expanded `1160`；但**默认值仍解析为 `760`**，只有显式声明已采纳多列栅格的页面（账户、分类、标签、模板、设置、流水、对账、月历等）传入 `maxWidth: kExpandedContentMaxWidth`。

理由：若把全局上限直接抬到 1160 而不加栅格，所有单列页面会比现状更空，正是文档要消除的问题的反面。备选是全局一刀切抬到 1160 再逐页加栅格，中途会有一段明显更差的中间态，不采用。

### D3 给所有 push 页面一个统一限宽容器，先于任何双列改造

`FormScaffold`、详情页、工具页统一包一层 `ResponsivePageLayout`，紧凑全宽、medium/expanded 居中限宽。这样 29 个页面立刻从「拉满整屏」变成「居中一列」，再谈双列。

理由：这是本次性价比最高的一刀——一个容器覆盖 29 页，且不改变任何交互。备选是逐页加 `ConstrainedBox`，重复 29 次且必然漏写。

### D4 视觉色落为 `tokens.dart` 语义常量，不改写 `ColorScheme.fromSeed`

新增 `lib/ui/core/tokens.dart` 承载 `kIncomeMoneyColor`、`kExpenseMoneyColor`、`kNeutralMoneyColor`、`kWarningColor`/`kWarningContainer`、`kHiddenBadgeTokens`、`kCategoryPalette`（12 色）、字阶与圆角常量。`ColorScheme` 保持 `fromSeed(#2E7D32, light)` 不动，仅在 `surface`/`surfaceContainer*` 需要文档指定值时以 `copyWith` 覆盖这几个表面槽位。

理由：手写 hex 替换整个 scheme 会全局影响 `error`、`onSurface` 等语义与对比度，回归面不可控；只覆盖表面槽位既拿到文档的分层观感，又保留 M3 的对比度保证。备选是完整手写 `ColorScheme`，收益不足以承担风险，不采用。

### D5 分类 12 色只影响新选，存量 `colorRgb` 不动

`Category.colorRgb` 是持久化字段。替换色板只改变新建与编辑时的可选颜色；已存储的旧色值继续按原值渲染，新渲染规则（`14%` 同色柔光底托 + 满饱和图标）对旧色同样成立，因此不需要数据迁移。

理由：改存量色值等于数据迁移，会牵动 schema 版本、迁移测试与快照，超出本次「只改前端」边界。备选是迁移旧色，成本与收益不成比例，不采用。

### D6 动效统一走 `motion.dart`，并在最外层做 reduced-motion 短路

`motion.dart` 导出时长与曲线常量、`motionDuration(context, token)` 与若干封装（`AnimatedSize` 包装、页面转场、校验抖动）。所有封装先读 `MediaQuery.disableAnimationsOf(context)`，为真时把位移/缩放降为 `≤80ms` 透明度切换。

理由：把降级收在一个地方，才能保证「系统移除动画」不是逐页补漏。备选是每处 `if` 判断，必然漏。曲线用 Flutter 内置 `Easing.standard`/`emphasizedDecelerate`/`emphasizedAccelerate`，不引入动画包。

### D7 分区切换用 `FadeThrough` 实现，不用滑动

`IndexedStack` 保活不变，仅在其上包裹一层自定义淡入淡出（前 60ms 旧页淡出、后 120ms 新页从 98% 缩放淡入）。

理由：跨第 1 与第 4 个页签时滑动会让中间页飞掠。Flutter 无内置 `FadeThrough`，用 `AnimatedSwitcher` 组合实现即可，不引依赖。备选是接受默认无动画，但文档要求过渡存在；备选二是 `PageView`，会引入横向手势与保活冲突，不采用。

### D8 主从双栏只做流水页；其余详情页用页面内左右分栏

`MasterDetailScaffold` 只在 `LedgerPage` 使用：左侧固定 400dp 列表、右侧自适应内嵌 `TransactionDetailPage`。账户详情、计划详情、对账、迁移、月历的「左控制面板 + 右明细」用各页面内部的 `Row` 实现，不引入第二个主从骨架。

理由：只有流水页存在「列表常驻 + 反复切换右侧」的高频核查需求；其余页面是「一进一出一对照」，抽象成通用骨架会过度设计。备选是统一 `MasterDetailScaffold` 覆盖 6 页，会迫使各页向同一套参数妥协，不采用。

### D9 大屏双栏下编辑仍走 push 表单，不进右栏

主从双栏右栏展示详情；点「编辑」时仍 `Navigator.push` 打开 `TransactionFormPage`（全屏），保存返回后右栏刷新。不把表单嵌进右栏。

理由：表单需要唯一底部提交区、草稿恢复与离开确认，嵌进右栏会让仅 440dp 的宽度承担双列表单，与 D2 的双列阈值矛盾。备选是右栏内嵌表单，需要额外一套窄栏表单布局，成本高且与「唯一主提交」规则冲突，不采用。

### D10 模态外壳做成一个 `AdaptivePickerModal`，四类选择器共用

外壳接受「标题、可搜索项来源、单选/多选、确认回调」，内部按档位渲染：紧凑为 `DraggableScrollableSheet`（初始 65%、上限 92%），medium/expanded 为限宽限高居中 `Dialog`。分类、标签、账户、模板四个选择器改为在壳内提供内容。

理由：现状四类选择器各写一个全屏页，另有 `SearchablePickerScaffold` 承载币种与时区，共 6 套。统一外壳后「唯一实现」要求才有落点。备选是保留全屏页仅改样式，无法满足「选择器模态化」与「宽度自适应」。

### D11 受阻与报错按 3 条阈值分流，阈值常量单一来源

`kBlockerListThreshold = 3`。`showBlockersDialog` 与批量问题弹窗内部按条目数分支：`≤3` 用现有 `AlertDialog`，`>3` 用可滚动列表弹层（条目按需构建、可逐项跳转）。

理由：现状 `showBlockersDialog` 已用 `SingleChildScrollView` 包 `Column`，条目多时一次性构建且不能跳转。改动收在两个函数内部，调用方（5 处）不变。

### D12 测试基线压到 Compact，另补 Expanded 用例

把 `test/widget/` 的视口设置统一到一个夹具（如 `test/support/viewport.dart` 的 `useCompactViewport(tester)`），现有 9 个 1080 宽用例改用该夹具；新增少量用例显式设置 1080/1280 宽，覆盖主从双栏、二至三列栅格与选择器居中弹窗。

理由：本次把 800×600（Medium）与 1080（Expanded）都变成了新行为，若沿用旧视口，一次改动会同时触发「双列表单」「多列栅格」「主从双栏」三重期望变化，回归信号无法归因。备选是保持现状视口并逐个改断言，工作量更大且掩盖真实回归。

### D13 单份变更内按 6 阶段推进，每阶段有独立完成判据

`tasks.md` 分 P0 底座、P1 壳层、P2 路由与模态、P3 页面版面、P4 动效与触觉、P5 兜底与文档。P0/P1 完成后即可独立验收（底座上线、老页面结构与交互不变，只有外观与动效变化），再进 P2 之后。每阶段末列一条「检查点」任务，写明该阶段完成的判据。

理由：用户选择单份变更；不做阶段切分就只能最后一次性回归，无法定位问题来自布局还是动画。备选是拆成 4 份变更，用户已明确选择单份。

### D14 反转既有决策的取舍记录

| 被反转的既有决策 | 原出处 | 本次决定 | 理由 |
| --- | --- | --- | --- |
| 待处理期次与自动入账提示常驻页签上方 | `openspec/specs/ui-layout`「模板与计划分区页签」 | 移入计划交易页签内部，普通模板页签首屏不含提示 | 提示只与计划相关，常驻会占用无关页签首屏；以页签徽标保留可发现性 |
| 迁移页底栏并排「重新预览」 | 同上「长列表主操作可达」 | 底栏只留唯一通栏「确认迁移全部流水」，重新预览移到顶栏 | 自动重读机制下该按钮多为冗余触发；移到顶栏仍可达 |
| 不引入三档断点与平板双栏 | `archive/2026-12-06-restructure-ui-layout/design.md` | 引入三档断点、高级别双栏与多列栅格 | 当时无宽屏适配目标，现由两份规范明确要求 |
| 不为模板、标签、分类选择器引入搜索 | 同上 Non-Goals | 模板与标签选择器接入搜索 | 文档要求秒级定位上百条数据；`ui-layout` 追加「动态集合统一可搜索」 |
| 不重做视觉风格（种子色/圆角/描边保持） | 同上 Non-Goals | 新增 token 层与视觉规范 | `ui-motion.md` 是独立规范，视觉层需独立承载 |

## Risks / Trade-offs

- **两个页面类被移除会让按类型定位的用例失效** → 先改 `test/widget/` 中引用 `TemplateManagementPage`、`TagGroupPage` 的断言，改为按稳定 `Key` 与文案定位（模板管理入口改为页签内工具栏 Key，标签组卡沿用组名与组 Key）。
- **主从双栏与既有 push 导航语义并存容易产生双份详情** → 明确大屏点行只更新右栏、`TransactionDetailPage` 仍保留为独立路由供窄屏与其它入口使用；右栏与独立页共用同一个详情组件，不复制逻辑。
- **46 处 `InfoRow` 与全部 `MoneyText` 颜色变化是一次全局视觉抖动** → 收敛在 P0 一次落地，随后各页版面改造只动结构，避免视觉与结构两变量同时变动。
- **`material_ui` / Material 3 的 `surfaceContainerLow` 由 `fromSeed` 派生，可能与文档参考 hex 有偏差** → 以文档 hex 覆盖表面槽位后做一次对比度抽查；若某 hex 与 M3 语义冲突，保留 scheme 派生值并在 P5 记录。
- **大字号 + 双按钮堆叠会让底部操作区变高** → P0 的 `StickyActionBar` 改动同时收紧键盘态内边距，并在 P5 用放大字号用例守住输入区最小可视高度。
- **`NestedScrollView` 折叠月历在低端机可能掉帧** → 折叠只做「非选中周线性收合」，不做实时测量重排；若掉帧就在 P5 降级为两档（完整/单周）切换。
- **120fps 与 60fps 目标无法在本机证明** → `docs/perf-report.md` 已有基准流程；本次只在 P5 记录「未在真机验收」的遗留项，不声称达成。

## Migration Plan

无数据迁移、无 schema 变更、无版本号变更。界面层按 D13 的 6 阶段推进，每阶段可独立回滚（P0/P1 只动 `lib/ui/core/` 与壳层；P2 之后逐页改造，单页可单独回退）。阶段间不提交半成品：每阶段结束跑受影响的最小测试集。

## Open Questions

- 统计页在本期只跟随统一限宽，其二至三列栅格与主从结构留待独立变更，届时再定版面口径。
- 大屏右栏详情在 `840dp`～`1000dp` 区间右栏仅约 400dp，是否再引入一档更细的栅格（如 1000dp 起改为上下结构）留待真机观察后决定；当前按文档定稿的 840dp 单阈值执行。
