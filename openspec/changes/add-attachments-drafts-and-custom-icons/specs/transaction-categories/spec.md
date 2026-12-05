# Spec Delta

## MODIFIED Requirements

### Requirement: 分类资料和排序

应用 SHALL 支持通过设置查看、新建和编辑分类，并为分类配置内置或共享自定义图标和颜色以及调整同级顺序。分类名称 SHALL 在去掉首尾空白并作 Unicode NFC 规范化后按精确字符串判重，大小写 SHALL 保留。

#### Scenario: 修改分类并重启
- **WHEN** 用户修改分类的名称、内置图标、颜色或顺序后重新打开应用
- **THEN** 应用 SHALL 在分类管理和选择流程中显示保存后的资料及顺序

#### Scenario: 分类使用共享自定义图标
- **WHEN** 用户为分类选用共享图标库中的图标后重新打开应用
- **THEN** 应用 SHALL 离线显示该图标，并保留分类的名称、颜色、顺序和图标引用
