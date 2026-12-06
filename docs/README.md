# Where My Money 项目文档

## 产品与交互

- 了解首期功能范围、主要使用流程和验收场景。 [产品需求文档](where-my-money-prd.md)
- 查看页面结构、返回路径、表单校验和失败反馈。 [交互设计](where-my-money-interaction-design.md)
- 在浏览器中打开原型，选择左侧的评审场景，体验第一笔流水、跨币种转账、标签筛选、对账和月末计划。 [可点击 HTML 原型](where-my-money-wireframes.html)
- 核对金额精度、历史补录、对账时区、计划去重和本地中断恢复等边界行为。 [记账边界规则](where-my-money-bookkeeping-edge-cases.md)

## 技术与数据

- 查看 Flutter 分层、依赖选型、Drift 迁移流程、实现顺序和验证方式。 [技术架构](where-my-money-technical-architecture.md)
- 查看 SQLite 表结构、约束、事务边界、索引和版本升级要求。 [数据库设计](where-my-money-database-design.md)
- 查看页面清单、共用组件、断点与版面约定。 [前端布局规格](frontend-spec.md)
- 查看响应式、路由扁平化与逐页布局的评审定稿。 [前端布局与交互架构优化评审](code_artifact.md)
- 查看色彩与字阶 token、动效曲线、触觉与无障碍降级规范。 [UI 视觉与动效设计规范](ui-motion.md)
- 查看本次只读路径优化的基线、实测倍率与剩余瓶颈。 [性能基准与改造报告](perf-report.md)
- 查看不变量登记、bug 到属性测试的映射、证明方式与反例日志。 [不变量与属性测试](invariants.md)

## 参考资料

- 查阅 ezBookkeeping 的功能明细和首期范围的参考依据。 [ezBookkeeping 功能矩阵](reference/ezbookkeeping-功能矩阵.md)
- 查阅 ezBookkeeping 的数据模型和存储设计。 [ezBookkeeping 数据库设计分析](reference/ezbookkeeping-数据库设计.md)
