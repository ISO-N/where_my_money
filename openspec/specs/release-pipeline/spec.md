# release-pipeline Specification

## Purpose
让主干上的每次合并在无人值守的情况下通过静态检查与全部无需设备的测试，并让带版本标签的发布稳定产出可被既有安装覆盖升级的 Android 安装包。

## Requirements

### Requirement: 主干推送的自动验证

推送 `master` SHALL 在干净的 CI 环境安装依赖、执行静态检查并运行全部不需要设备或模拟器的测试；任一步失败 SHALL 使该次运行失败。依赖设备的集成测试 SHALL NOT 参与该验证。

#### Scenario: 主干推送全部通过

- **WHEN** 维护者向 `master` 推送一个通过静态检查与全部无设备测试的提交
- **THEN** CI SHALL 从干净环境安装 Flutter 与 Android 工具链、补装数据库测试所需的系统 SQLite，并报告该次运行成功

#### Scenario: 静态检查或测试失败

- **WHEN** 推送的提交存在静态检查错误，或任何一条无设备测试失败
- **THEN** CI SHALL 报告该次运行失败并保留失败步骤的完整日志，不继续执行后续步骤

#### Scenario: 不因数需要设备的测试而失败

- **WHEN** 运行环境没有任何 Android 设备或模拟器
- **THEN** CI SHALL 仍然完成静态检查与无设备测试，且不因缺少设备而失败或跳过其余步骤

### Requirement: 标签触发的发布

推送格式为 `v<主>.<次>.<修订>` 的标签 SHALL 触发发布构建。标签所指提交不在 `master` 上、格式不符合该规则、或版本不高于当前最新发布时，发布 SHALL 失败，且 SHALL NOT 创建新的发布记录。

#### Scenario: 合规标签完成发布

- **WHEN** 维护者向 `master` 上的提交推送标签 `v1.2.3`，且当前最新发布为 `v1.2.2`
- **THEN** 发布流程 SHALL 构建、签名并创建名为该标签的 GitHub Release

#### Scenario: 标签不在主干上

- **WHEN** 标签指向的提交不在 `master` 的历史中
- **THEN** 发布流程 SHALL 以明确的失败信息结束，不产出任何安装包或发布记录

#### Scenario: 版本回退或重复

- **WHEN** 标签的版本小于或等于当前最新发布
- **THEN** 发布流程 SHALL 失败并说明当前最新版本，不覆盖既有发布

#### Scenario: 标签格式不合规

- **WHEN** 推送的标签形如 `v1.2`、`1.2.3` 或 `v1.2.3-rc1`
- **THEN** 发布流程 SHALL 失败并说明必须使用 `v<主>.<次>.<修订>` 格式

### Requirement: 发布产物契约

每次发布 SHALL 提供按 ABI 分割的已签名安装包，覆盖 `armeabi-v7a` 与 `arm64-v8a`，文件名为 `where-my-money-<版本>-<ABI>.apk`，并 SHALL 同时提供 `SHA256SUMS.txt`。发布 SHALL NOT 包含 `x86_64` 产物，也 SHALL NOT 包含由调试密钥签名的安装包。

#### Scenario: 发布包含两个 ABI 的安装包

- **WHEN** 一次发布完成
- **THEN** 该发布的资产 SHALL 恰好包含 `where-my-money-<版本>-armeabi-v7a.apk`、`where-my-money-<版本>-arm64-v8a.apk` 与 `SHA256SUMS.txt`，且两个安装包的 SHA-256 与校验文件一致

#### Scenario: 缺少发布签名凭据

- **WHEN** CI 环境没有取到发布签名所需的密钥或口令
- **THEN** 发布流程 SHALL 失败，且 SHALL NOT 用调试密钥签名后发布

### Requirement: 版本与升级连续性

发布安装包的版本名 SHALL 等于标签去掉 `v` 后的版本，版本号 SHALL 由该版本按固定规则推导，同一发布中不同 ABI 的安装包 SHALL 使用各自的固定 ABI 偏移。所有发布 SHALL 使用同一把发布签名密钥，使新发布的安装包可覆盖安装同一应用标识的既有安装。

#### Scenario: 版本名与版本号从标签推导

- **WHEN** 发布标签为 `v1.2.3`
- **THEN** 安装包的版本名 SHALL 为 `1.2.3`，版本号 SHALL 为 `10203` 加上该 ABI 的固定偏移

#### Scenario: 新发布覆盖旧安装

- **WHEN** 用户在已安装 `v1.2.2` 的同 ABI 设备上安装 `v1.2.3` 的安装包
- **THEN** Android SHALL 把它识别为同一应用的升级，保留原应用私有目录中的账本，且不要求先卸载旧版本

#### Scenario: 签名与既有安装不一致

- **WHEN** 发布的安装包不是由既有安装所用的同一把发布密钥签名
- **THEN** Android SHALL 拒绝覆盖安装，并报告签名不一致；该发布 SHALL 被视为不可用于升级而不是可忽略的差异
