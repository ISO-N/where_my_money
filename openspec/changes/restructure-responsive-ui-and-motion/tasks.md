# Tasks

约定：每条任务末尾写明完成判据。允许跑的验证命令按仓库规则加 `timeout 30s`，测试只用受影响文件的过滤形式，禁止无过滤全量跑。

## 1. 响应式与视觉底座

- [ ] 1.1 在 `lib/ui/core/layout.dart` 新增 `ResponsiveClass`（compact/medium/expanded）、`kMediumLayoutBreakpoint = 600`、`kExpandedLayoutBreakpoint = 840` 与 `Breakpoints.of(context)`，保留 `kWideLayoutBreakpoint` 为兼容别名。判据：`timeout 30s flutter analyze` 无告警，且壳层改成调用 `Breakpoints.of` 后仍可编译。
- [ ] 1.2 让 `ContentWidth` 按档位解析上限（紧凑不限、medium 760、expanded 1160），但默认解析保持 760，新增 `kExpandedContentMaxWidth` 供已采纳栅格的页面显式选择。判据：紧凑/medium 下现有内容宽度不变，`timeout 30s flutter test test/widget/app_flow_test.dart` 通过。
- [ ] 1.3 新增 `ResponsivePageLayout` 并让 `FormScaffold` 使用，使 push 出来的表单页在宽屏居中限宽。判据：400 与 1080 两种视口下打开同一表单都不出现横向溢出。
- [ ] 1.4 新增 `AdaptiveGrid`（卡片栅格与 sliver 两种形态，支持 `maxCrossAxisExtent` 与固定 `mainAxisExtent`）。判据：紧凑/medium/expanded 三档分别得到 1/2/3 列，带最小列宽断言。
- [ ] 1.5 新增 `MasterDetailScaffold`（`≥840` 左右双栏、`<840` 只有主栏）。判据：临时用例断言 1080 宽出现两栏、400 宽只有主栏，随后删掉该临时用例。
- [ ] 1.6 新增 `lib/ui/core/tokens.dart`：表面槽位、`kIncomeMoneyColor`/`kExpenseMoneyColor`/`kNeutralMoneyColor`、`kWarningColor`/`kWarningContainer`、`kHiddenBadgeTokens`、`kCategoryPalette`（12 色）、字阶与圆角常量。判据：色板常量个数为 12，`timeout 30s flutter analyze` 通过。
- [ ] 1.7 在 `theme.dart` 用 tokens 覆盖 `surface`/`surfaceContainer*` 槽位，`ColorScheme` 其余仍取自 `fromSeed(#2E7D32)`；导航栏背景改 `surface` 并加顶边细线。判据：主题相关断言更新后通过，且未改动 `primary`/`error` 等语义槽。
- [ ] 1.8 让 `MoneyText` 与所有金额、日期时间、日历数字、期次序号、版本号、下载百分比文本启用 `FontFeature.tabularFigures()`，颜色改引 tokens。判据：金额符号与颜色断言用例通过，等宽数字在代码中只由一处工具函数提供。
- [ ] 1.9 把 `InfoRow` 改为弹性标签列（最小 72dp、最大占行宽 32%）并对长值换行，更新 46 处调用点。判据：`timeout 30s flutter analyze` 通过，且详情页用例在 400 宽下长值不被挤压。
- [ ] 1.10 改造 `StickyActionBar`：仅在内容滚入时画顶线、大字号或双按钮超宽时上下全宽堆叠、键盘态上下内边距收至 8dp。判据：新增用例覆盖常态、大字号、键盘态三种形态。
- [ ] 1.11 新增 `InlineBannerCard`（info/warning/error 三级，12dp 圆角、无外框、右侧文字按钮或箭头），并把现有内联提示替换为它。判据：三级提示各有对应用例，页面中原有的红底黄字异常条被清除。
- [ ] 1.12 新增 `FilterChipBar`（横向胶囊回显 + 最右固定清除按钮 + 48dp 热区），用于流水筛选与对账条件回显。判据：仅在有激活条件时出现，清除后回到无条状态。
- [ ] 1.13 新增 `AmountHeroCard`：币种胶囊、15 位千分位、0/2/3 位小数校验、按字符长度阶梯缩放（32/26/22/18sp）、聚焦态边框换色。判据：四档长度各有字号断言，超长金额不折行不溢出。
- [ ] 1.14 新增 `lib/ui/core/motion.dart`：五个时长/曲线 token、页面转场封装、`AnimatedSize` 展开收起封装、校验抖动。所有封装先读 `MediaQuery.disableAnimationsOf` 并降级为不超过 80ms 的透明度切换。判据：新增用例断言开启移除动画后不产生位移与缩放。
- [ ] 1.15 更新 `docs/frontend-spec.md` 的「全局约束」段：三档断点、两级内容上限、token 分层与动效短路机制；并在 `docs/README.md` 补 `frontend-spec.md`、`code_artifact.md`、`ui-motion.md` 的入口。判据：文中阈值与 `layout.dart` 常量、色彩段落与 `tokens.dart` 一致。
- [ ] 1.16 检查点：底座可独立验收。判据：`timeout 30s flutter analyze` 通过，`test/widget/app_flow_test.dart` 与 `test/widget/management_flow_test.dart` 在结构未改动的前提下通过（允许视觉断言更新）。

## 2. 导航壳层

- [ ] 2.1 侧边导航在 `≥1100` 时 `extended: true`，`leading` 承接「记一笔」圆角矩形按钮（`600–1099` 仅图标）。判据：1100 宽用例断言出现文字标签与按钮，640 宽用例断言只有图标。
- [ ] 2.2 四个分区切换包裹 `FadeThrough` 微过渡（60ms 淡出 + 120ms 缩放淡入），保留 `IndexedStack` 保活。判据：新增用例断言切换过程无横向位移，且滚动位置与折叠态在切换后保留。
- [ ] 2.3 切换一级入口时让 `LedgerPage` 退出多选态并清空选择。判据：进入多选后切到「账户」再返回，顶栏恢复常态文案且无残留勾选。
- [ ] 2.4 所有 push 页面统一使用 `ResponsivePageLayout` 限宽（详情、表单、工具、选择器外壳之外的页面）。判据：1080 宽下表单内容宽度不超过 880，紧凑宽度不变。
- [ ] 2.5 统计页跟随统一限宽，不重排版面。判据：`timeout 30s flutter test test/widget/statistics_page_test.dart` 通过。
- [ ] 2.6 检查点：壳层可独立验收。判据：`timeout 30s flutter analyze` 通过，`test/widget/app_flow_test.dart` 通过，四个分区切换与返回路径行为与现状一致。

## 3. 路由扁平化与模态化

- [ ] 3.1 把模板管理能力并入 `PlansPage` 普通模板页签：编辑、隐藏/恢复、删除、排序与「显示已隐藏」开关放页签工具栏，卡片右侧加 48dp「套用」热区（携带模板跳表单预填，不直接入账）。判据：`test/widget/template_management_flow_test.dart` 与 `test/widget/template_application_flow_test.dart` 按新入口更新断言后通过。
- [ ] 3.2 删除 `lib/ui/features/plans/views/template_management_page.dart` 并清理引用。判据：`timeout 30s flutter analyze` 通过，库内再无该类型引用。
- [ ] 3.3 把标签管理改为分组折叠卡单页：组头显示组名、标签数与组操作，展开后窄屏单列呼吸行、`≥600` 微卡网格（`maxCrossAxisExtent: 240`、`mainAxisExtent: 48`），整行点击弹出编辑/换组/隐藏/删除底单。判据：`test/widget/tag_management_flow_test.dart` 按新结构更新断言后通过，四个档位列数为 1/2/3/4。
- [ ] 3.4 删除 `lib/ui/features/tags/views/tag_group_page.dart` 并清理引用。判据：`timeout 30s flutter analyze` 通过，设置到组内标签的路径深度由 4 层降为 3 层。
- [ ] 3.5 新增 `AdaptivePickerModal` 外壳：紧凑为带拖拽条的半屏弹层（初始 65%、上限 92%），medium/expanded 为限宽 560dp、限高 640dp 的居中弹窗，内置搜索框与已选快删栏。判据：两档渲染形态各有断言用例。
- [ ] 3.6 分类、标签、账户、模板四个选择器改用该外壳，模板与标签补搜索与无结果态，标签多选把「确定」移到 `StickyActionBar`。判据：四个选择器各有用例，且 `ui-layout`「同类选择器只有一种实现」与「搜索型选择器的无结果态」场景均有用例覆盖。
- [ ] 3.7 流水筛选页改为紧凑 `Dialog.fullscreen`（左上关闭）与 `≥840` 右侧 400dp 模态抽屉；账户、分类、标签分区默认折叠并显示已选计数徽章，标签匹配模式仅在已选标签数 ≥1 时出现。判据：两档形态与折叠默认态各有断言，应用与清除仍固定在底部。
- [ ] 3.8 账户组表单与单条标签表单改为模态层（紧凑底部弹层、`≥600` 居中弹窗）。判据：`test/widget/management_flow_test.dart` 与标签表单相关用例按新入口更新后通过。
- [ ] 3.9 依赖阻塞与批量报错按 `kBlockerListThreshold = 3` 分流：不超过 3 条用紧凑确认框，超过 3 条用可滚动、可按需构建、可逐项跳转的列表弹层。判据：2 条与 5 条两处用例分别命中两种形态。
- [ ] 3.10 给账户组下拉（`isExpanded: true`）、账户组图标行、模板选择器名称摘要、排序页标题补齐单行省略号截断。判据：无空格超长串用例在 320 宽下不溢出。
- [ ] 3.11 更新 `docs/frontend-spec.md` 的页面与组件清单（去掉两个已删页面、改入口位置）与 `docs/where-my-money-interaction-design.md` 的页面结构与返回路径。判据：文档列出的页面类与 `lib/ui/features/**/views/` 实际文件一致。
- [ ] 3.12 检查点：路由与模态层可独立验收。判据：`timeout 30s flutter analyze` 通过，`test/widget/tag_management_flow_test.dart`、`test/widget/template_management_flow_test.dart`、`test/widget/management_flow_test.dart` 通过。

## 4. 流水与批量处理版面

- [ ] 4.1 流水列表改 `CustomScrollView`，按自然日分组并吸顶组头（高 32dp，左日期星期、右当日净额）。判据：跨自然日滚动时组头吸顶，`test/widget/app_flow_test.dart` 中按金额与分类的断言更新后通过。
- [ ] 4.2 顶部改为高 44dp 横向筛选条件条（`FilterChipBar`，仅激活时出现），待处理计划收敛为高 40dp 单行轻告警条。判据：同时存在筛选与待处理时首屏仍可容纳至少 4 条流水。
- [ ] 4.3 重排流水行：移除行尾菜单槽位、上下内边距 12dp、摘要行按「账户 · 首标签 (+N) · 淡色备注」呈现、跨币种转账改主次两行右对齐金额。判据：窄屏 360 宽下标题可用宽度不小于 160，且无备注行不留空白占位。
- [ ] 4.4 中宽屏单行展开为三段（左 40% 标题、中 30% 账户与最多 2 枚标签、右 30% 金额），行高 58dp。判据：760 宽下三列同时可见且金额列右对齐。
- [ ] 4.5 `≥840` 流水页改主从双栏：左固定 400dp 列表、右自适应内嵌详情（未选中时显示筛选区间概览与记账引导），右栏切换用交叉淡化（140ms），编辑仍 push 全屏表单。判据：1080 宽点行后列表不移出视野、右栏出现详情；保存返回后右栏刷新。
- [ ] 4.6 多选态：长按进入、分类图标原位翻转为对勾且文字 0 位移、FAB 120ms 缩小淡出后底部操作栏滑入（错峰 60ms）、顶栏显示已选笔数、全选文案「全选当前已加载 (N)」、多选期间冻结下拉刷新。判据：`test/widget/batch_history_flow_test.dart` 与新增多选用例通过。
- [ ] 4.7 批量录入移除冲突 FAB，列表末尾改为高 48dp 虚线添加卡，底部只留「保存整批 (N 笔)」主按钮与「添加一笔」次按钮，`≥840` 用两列待提交卡片、单卡报错外框标红并展开多行说明。判据：`test/widget/batch_entry_flow_test.dart` 通过，页面不再同时出现 FAB 与固定底栏。
- [ ] 4.8 整批调整确认页每张卡片内用三行垂直 `InfoRow` 展示调整前、目标与差额，`≥840` 双列核对卡。判据：360 宽下 15 位余额数字不横向碰撞、不折行出框。

## 5. 账户、对账与迁移版面

- [ ] 5.1 账户总览把组头菜单移出金额行（改为长按组头或顶栏「管理结构」），使组头汇总与所有子账户余额对齐同一右边缘（距卡内边 16dp）。判据：组头与子账户金额右边缘像素级对齐，`test/widget/management_flow_test.dart` 通过。
- [ ] 5.2 信用卡行右侧只保留设置选定的唯一主金额，另一指标移入左侧次行淡色摘要。判据：信用卡账户行不再并排两个金额。
- [ ] 5.3 窄屏与中宽屏改为描边圆角分组卡（外边距 16dp、组间距 14dp），支持一键折叠，组头右侧显示首币种汇总与「等 N 种币种」角标。判据：折叠态与滚动位置在切换分区后保留。
- [ ] 5.4 `≥840` 账户页按组卡两列等宽栅格（间距 16dp），组头直接展开前 2 种币种汇总。判据：1080 宽下一屏并列呈现至少两组。
- [ ] 5.5 账户详情改三卡结构（资产主卡、3 列等宽快捷动作、对账状态与属性卡），「查看流水」用 `FilledTonalButton` 突出，迁移全部流水移入顶栏溢出菜单；`≥840` 改左 380dp + 右内嵌最近流水预览。判据：`test/widget/app_flow_test.dart` 与账户详情用例通过，迁移入口仍从该页可达。
- [ ] 5.6 账户对账页紧凑宽度改 `NestedScrollView`：上滑时账面余额与最近确认卡滚出，仅吸顶保留 48dp 日期/时区条件条，底部操作栏上方贴 40dp 期初/期末单行对照条；`≥840` 改左 340dp 固定控制面板 + 右全高明细。判据：`test/widget/account_reconciliation_flow_test.dart` 通过，窄屏明细可视行数不少于现状 2 倍。
- [ ] 5.7 迁移页底栏只保留唯一通栏「确认迁移全部流水」，重新预览移到顶栏刷新图标；紧凑单列流向卡 + 冲突列表，`≥840` 左 360dp 配置卡 + 右列表或就绪说明。判据：底栏不再并排两个按钮，重新预览仍可触达。

## 6. 模板、计划、分类与标签版面

- [ ] 6.1 模板与计划页：两页签保留，待处理与自动入账提示移入计划交易页签内部顶部、页签挂数字徽标；普通模板卡片按 1/2/3 列栅格（紧凑/medium/expanded），计划卡片按 1/2 列。判据：普通模板页签首屏不含待处理提示，1080 宽下模板呈 3 列。
- [ ] 6.2 模板表单补齐 `FormScaffold` + `StickyActionBar`，与流水表单同享紧凑单列、`≥600` 双列。判据：`test/widget/template_management_flow_test.dart` 通过，模板表单存在唯一底部保存按钮。
- [ ] 6.3 计划表单把五种频率改为窄屏 `Wrap` 的 `ChoiceChip`（间距 8dp）、每月日期改 7 列 48dp 网格并保留折叠摘要，`≥840` 左「交易内容组」右「重复规则 + 时间与时区组」。判据：320 宽下五个频率同时完整可见且无横向滚动，`test/widget/scheduled_plan_management_flow_test.dart` 通过。
- [ ] 6.4 模板详情与计划详情统一英雄主卡 + 弹性 `InfoRow` 卡，计划详情把待处理异常期次置顶于主卡下方，`≥840` 左规则详情 + 右待处理与近期排期。判据：两详情页各有唯一主按钮（套用记账 / 手动记账）。
- [ ] 6.5 待处理期次页底部主按钮固定为「保存并重试入账」（未改字段时文案为「重试入账」），左侧次按钮「仅保存修正」；`≥840` 左错误摘要 + 右修正表单。判据：两种状态文案均有用例，重试与仅保存的路径互不混淆。
- [ ] 6.6 计划月历紧凑宽度用 `NestedScrollView`，上滑把 7 列月历收合为高 56dp 的「当前选中周」吸顶条；`≥840` 左固定 380dp 完整月历 + 右选中日明细；纯预测项用虚线描边与淡化字色且不显示右箭头。判据：月历折叠与展开跟随滚动，选中日切换后明细同步刷新。
- [ ] 6.7 分类管理顶部固定 3 段 `SegmentedButton`、树标题限制 2 行省略，`≥840` 按一级父分类卡两列排布；分类表单 12 色色板外包 48dp 触控区、选中态带外环与中心对勾。判据：360 宽下二级分类超长名不破坏缩进，色板选中态可辨。
- [ ] 6.8 标签批量创建页紧凑居中单列、`≥600` 居中 640dp 容器，每行配序号、输入框与 48dp 删除热区，末尾虚线「添加一行」点击后滚至新行并聚焦。判据：`test/widget/tag_management_flow_test.dart` 通过，删除热区不小于 48dp。

## 7. 设置、更新与通用工具页版面

- [ ] 7.1 设置页拆为三张卡（数据字典、记账与显示偏好、系统与更新），信用卡展示改双段 `SegmentedButton`，`≥840` 左列数据字典 + 系统更新、右列记账与显示偏好。判据：`test/widget/app_flow_test.dart` 中设置相关断言更新后通过，`settingsAppUpdate` 稳定 Key 保留。
- [ ] 7.2 更新页首屏置顶版本状态与互斥阶段主操作卡（`minHeight: 88dp`，`AnimatedSwitcher` 200ms），下方接可换行发布说明；`≥840` 左 360dp 状态卡 + 右日志阅读面板；非最新态把「重新检查更新」收进顶栏。判据：`test/widget/app_update_page_test.dart` 通过，五个 `appUpdate*` 稳定 Key 全部保留。
- [ ] 7.3 图标库按最小格宽 64dp 自适应列数（紧凑 4–5 列、宽屏 7–8 列），导入流程改为先选文件、读成功后弹带 64dp 预览的命名确认框、保存后返回选用。判据：`test/widget/custom_icon_picker_test.dart` 通过，导入逆序不再先命名后选文件。
- [ ] 7.4 排序页锁定单行高 56dp（带副标题 68dp）并单行省略，保存移到底部 `StickyActionBar`。判据：拖动过程中行高不跳动，顶部不再有保存入口。
- [ ] 7.5 图片管理页网格按 3/4/5 列自适应（间距 10/10/14dp），点击图片直接进大图预览、右上角常驻 48dp 删除角标、长按直接拖拽排序。判据：`test/widget/transaction_attachment_reorder_test.dart` 与 `transaction_attachment_flow_test.dart` 通过。
- [ ] 7.6 图片预览页改黑底全屏 `PageView` 支持左右翻页、顶栏居中显示「2 / 6」、从管理页进入时右侧提供替换与移除，缩略图到全屏启用 `Hero`（260ms，开启移除动画时降级）。判据：同组多图可左右切换，页码与当前图同步。

## 8. 动效、触觉与无障碍编排

- [ ] 8.1 交易类型切换时金额颜色在 150ms 内平滑过渡，转入账户、分类与调整预览卡的显隐用 `AnimatedSize`（220ms）+ 淡入，使下方卡片顺滑位移。判据：切换四类交易时不出现瞬时跳变，帧序无闪烁。
- [ ] 8.2 表单校验失败时在 250ms 内把首个报错字段滚到视口偏上约 30%，随后执行一次 240ms 水平阻尼微震。判据：必填缺失提交后字段可见且完成抖动，抖动结束后布局复原。
- [ ] 8.3 补齐全应用触觉矩阵：类型切换/日期点选/标签勾选用选择刻度，长按进入多选与拾起拖拽用中等冲击，保存成功与对账完成用轻冲击，校验拦截与依赖阻塞用重冲击，滚动与导航切换不触发。判据：按矩阵逐节点有用例或可复现的手工核对记录。
- [ ] 8.4 对账页与计划月历的视口折叠改为跟随滚动偏移线性收合，列表回到顶部时自然展开；展开与收合各带 220ms/160ms 过渡。判据：慢速上滑时吸收过程连续无跳档。
- [ ] 8.5 排序页与图片管理页的拖拽拾起态：120ms 内放大至 1.03 倍、底 `surfaceContainer`、描边加粗 1.5dp，仅此态允许极轻 `elevation: 3`，落位 150ms 还原。判据：拖动中与落位后视觉差异明显且不影响落位动画。
- [ ] 8.6 更新页进度条改用 150ms 线性插值平滑推进，阶段切换时下方日志不上下跳动。判据：多段进度回调下进度条不卡跳，日志区位置稳定。
- [ ] 8.7 全库核查并移除滚动区域、吸顶栏与遮罩上的 `BackdropFilter`，遮罩统一为 32% 黑固定透明度并随模态线性淡出。判据：`grep` 全库无 `BackdropFilter`，模态遮罩在开合时透明度线性变化。
- [ ] 8.8 让完全收起的折叠分组停止构建内部子树（`maintainState: false` 或按展开状态裁剪），缩略图按显示尺寸传 `cacheWidth`。判据：收起后子树不再参与布局与动画，网格滚动时解码宽度不超过约 3 倍显示宽度。
- [ ] 8.9 在 `docs/frontend-spec.md` 的「视觉现状」段写入 token 与动效曲线来源，并链接 `ui-motion.md`；把本变更对无障碍与渲染红线的落地情况记入 `docs/perf-report.md` 的遗留项。判据：文档中的曲线与 `motion.dart` 常量一致，遗留项明确写出未在真机验收的项。
- [ ] 8.10 检查点：动效层可独立验收。判据：开启系统「移除动画」后逐页走查无位移动画，常规状态下各过渡时长符合 token。

## 9. 集成检查

- [ ] 9.1 三档断点全应用走查：在 360、700、1080、1280 四种宽度依次打开四个分区与主要子页，记录溢出与裁切。判据：无 RenderFlex 溢出，窄屏首屏至少 4 条流水，1080 宽下流水、账户、分类、模板、标签、设置均呈现多列或双栏。
- [ ] 9.2 返回与刷新语义回归：逐条核对隐藏引用标识、来源刷新、筛选条件保留、草稿继续/丢弃、整批原子提交、预览变更二次确认、模板保存与正式记账相互独立。判据：每项有对应的现有测试文件通过或明确的手工核对记录。
- [ ] 9.3 稳定 Key 清点：确认五个 `appUpdate*`、四个 `nav*`、流水与批量相关 Key 未被改动；两个被删页面相关的 Key 已随用例迁移。判据：迁移前后 Key 清单差异只包含被删页面自身的 Key。
- [ ] 9.4 `timeout 30s openspec validate restructure-responsive-ui-and-motion --strict --no-interactive` 通过，且 `openspec status` 显示四类规划产物齐备。判据：命令退出码为 0。
- [ ] 9.5 复核本变更的 5 处行为反转与 `openspec/specs/ui-layout/spec.md` 归档后的一致性：待处理提示位置、迁移页重新预览位置、寻呼摘要行信息位、动态集合搜索、触控与大字号追加约束。判据：归档后主规格正文与本次 delta 的 MODIFIED 段落逐条一致。

## Workflow follow-up

- 实施完成后提交前缀用 `openspec(apply):`，归档用 `openspec(archive):`；归档前确认主规格已同步 `ui-motion` 与 `ui-layout`。
- 归档目录会被 `openspec/.gitignore` 忽略，核对归档内容需用 `find`/`rg --hidden --no-ignore`。
- 真机验收（大屏双栏、折叠月历帧率、触觉强度）不在本次任务范围，归档记录中如实写为未执行。
