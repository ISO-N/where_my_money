# 文档索引

本目录收录 Where My Money 的产品、业务规则、架构、功能专题、真机验收与发布说明。金额与业务口径以[领域规则](domain-rules.md)、[架构设计](architecture.md)和 [UI / UX / Motion](ui-ux-motion.md)为准；运行、测试与发布命令见根目录 [README](../README.md)。

## 产品与设计

- [产品需求](product-requirements.md)：产品方向、已确认范围、交付顺序与下一阶段提案。
- [领域规则](domain-rules.md)：账户、账本、分类、优惠分摊、收入、退款、估值、汇率和共享账户的业务口径与验收算例。
- [架构设计](architecture.md)：Flutter 客户端分层、本地模型、离线预设、备份恢复、保存与同步设计。
- [UI / UX / Motion](ui-ux-motion.md)：视觉语言、页面状态、动效、无障碍与适配规范。

## 功能专题

- [汇率功能](exchange-rates.md)：与 ezBookkeeping 的行为对照、离线精度、数据来源、网络与持久化。
- [软件更新](app-updates.md)：检查、下载、校验与安装行为，以及版本和发布约定。

## 真机验收

- [前端问题修复真机验收](ui-device-acceptance.md)：周期规则离开确认、搜索首屏与条件摘要、大字号日期、窄屏下一步的 P2／P3 修复和回归记录。
- [商品退款真机验收](refund-device-acceptance.md)：退款业务流程、金额核对与复现记录。
- [汇率功能真机验收](exchange-rate-device-acceptance.md)：汇率业务流程、真实来源连接结果与复现记录。

## 发布与参考

- [Android release 签名配置](android-release-signing.md)：密钥生成、本地与 GitHub Actions 配置、签名检查与发布。
- [与 ezBookkeeping 的业务语义对照](business-semantics-comparison.md)：完整业务目录、语义差异、来源与迁移边界。
