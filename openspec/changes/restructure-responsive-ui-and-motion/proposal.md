# Proposal

## Why

当前前端只有一档断点（`600dp`）和一条 720dp 单列上限，且这条上限只作用于主导航壳层与统计页：29 个 `Navigator.push` 出来的页面完全没有宽度约束，平板上字段拉满整屏。同时全库没有任何动效与触觉原语（`AnimatedSwitcher`/`Hero`/`PageView`/`HapticFeedback`/`FontFeature` 均为 0 处），没有吸顶与折叠滚动容器（`CustomScrollView`/`NestedScrollView` 为 0 处），轻量表单与选择器仍走全屏压栈，最深导航路径达 5 层。

`docs/code_artifact.md` 与 `docs/ui-motion.md` 给出了下一版前端契约：三档断点、扁平化路由、模态化选择器，以及以色彩景深、框线克制、等宽数字和物理动效兑现「小界面不密集、大界面不空旷」的视觉与动效体系。两份文档共 515 行规格目前没有任何 OpenSpec 能力承载——`ui-layout` 只描述版面结构，视觉 token 与动效曲线无处归属。

## What Changes

- **响应式底座**：断点由单档扩为三档（Compact `<600`、Medium `600–839`、Expanded `≥840`），新增 `840dp` 阈值与 `760dp`/`1160dp` 两级内容上限；断点判定收敛为单一 `Breakpoints.of(context)` 入口，取代只在壳层判一次的现状。**限宽放大与栅格启用同批落地**：默认上限保持 `760dp`，仅已采纳多列栅格的页面显式升至 `1160dp`。
- **全局导航**：保留四个一级入口及文案；宽屏侧栏在 `≥1100dp` 时 `extended: true`，`leading` 承接原 FAB 的「记一笔」；四个分区切换加 M3 `FadeThrough` 微过渡；切换分区自动退出流水页多选态。
- **路由扁平化**：`TemplateManagementPage` 并入「模板与计划」的普通模板页签，`TagGroupPage` 并入标签管理的分组折叠卡；设置模块最深路径由 4 层降到 3 层。
- **模态化**：`AccountGroupFormPage`、`TagFormPage` 等轻量双字段表单改为窄屏 `ModalBottomSheet` / 宽屏居中 `Dialog`；分类、标签、账户、模板四类选择器统一为 `AdaptivePickerModal`；流水筛选窄屏 `Dialog.fullscreen`、`≥840dp` 右侧 `400dp` 抽屉；受阻与批量报错按 `≤3` 条弹框 / `>3` 条可跳转列表底单分流。**BREAKING**（仅界面）：两个页面类被移除，入口位置改变。
- **页面三级响应式**：流水页改为吸顶筛选条 + 自然日分组 + 三段宽行 + `≥840dp` 主从双栏；表单页窄屏单列、宽屏双列并取消横向滚动分段条；账户、分类、标签、模板、设置改为 2–3 列栅格；对账与月历在窄屏用折叠吸顶、宽屏用左右双栏。
- **视觉 token 体系**：表面层级（`surface`/`surfaceContainerLow`/`surfaceContainer`/`surfaceContainerHighest`）、收支与告警语义色、`HiddenBadge` 冷灰绿、12 色分类色板、七级字阶与全应用强制等宽数字（`FontFeature.tabularFigures`）。全部落为语义常量层，**不改写 `ColorScheme.fromSeed`**，避免全局对比度回归。
- **动效与触觉**：统一时长/曲线 token 并读取 `MediaQuery.disableAnimationsOf` 短路；交易类型切换联动、校验失败滚动与微震、多选态错峰交接、附件 `Hero` + `PageView`、拖拽拾起态；触觉按交互节点分级调用；禁用 `BackdropFilter` 与折叠子树空转，并给缩略图加解码限宽。
- **保留不变**：任何记账、余额、对账、迁移、计划调度、草稿、批量提交、隐藏引用与依赖处理规则；数据库结构与 `schemaVersion`；四个一级入口文案与顺序；隐藏引用标识、来源刷新、筛选条件保留、草稿继续/丢弃、整批原子提交、预览变更二次确认、模板保存与正式记账相互独立。

## Capabilities

### New Capabilities

- `ui-motion`: 跨模块的视觉与动效契约——表面层级与语义色 token、字阶与等宽数字、圆角与描边克制、动效曲线与时长、断点转场与逐页微交互编排、触觉反馈矩阵、无障碍降级与离线低功耗渲染红线。

### Modified Capabilities

- `ui-layout`: 一级导航与宽屏布局改为三档断点与分级内容上限；流水列表行追加自然日分组与摘要行信息位；长列表主操作可达放宽为「可从页面到达」；模板与计划分区把待处理提示移入对应页签；同类选择器追加动态集合可搜索要求；表单唯一主提交操作、触控区与大字号、列表行截断各追加具体约束。

## Impact

- **代码**：`lib/app/ledger_shell.dart`；`lib/ui/core/{layout,theme,list_rows,widgets,pickers,media_widgets,sortable_list_page}.dart`，新增 `tokens.dart`、`motion.dart`；`lib/ui/features/{ledger,accounts,plans,categories,tags,settings}/views/` 下全部页面。删除 `template_management_page.dart`、`tag_group_page.dart`。
- **依赖与数据**：不新增依赖，只使用 Material 3 原生组件；不动 Drift schema、迁移与账本版本；分类存量 `colorRgb` 保持原值，新色板只影响后续新建与编辑选择。
- **测试**：`test/widget/` 18 个文件、库内 272 个稳定 `Key` 中按页面类或入口位置定位的部分需跟随调整；9 个用例把视口设为 1080 宽（落在 Expanded，会直接进主从双栏），需把基线统一压到 Compact 并另补 Expanded 用例。`integration_test/` 主流程返回路径需复核。按仓库规则只跑受影响的单个文件并带 `timeout`。
- **文档**：更新 `docs/frontend-spec.md`（现状描述与断点、限宽、页面清单）与 `docs/where-my-money-interaction-design.md` 的页面结构与返回路径；`docs/README.md` 补两份新规范的入口。
