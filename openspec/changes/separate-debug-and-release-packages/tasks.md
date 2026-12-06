# Tasks

行为以 `specs/offline-ledger/spec.md` 的「构建变体的账本隔离」为准，取舍与代码形态见 `design.md`。实施期遵守仓库规则：默认不跑测试；本变更改的是构建配置，验证以构建产物清单与真机安装结果为主。`flutter build` 属于构建而非测试，使用 `timeout 600s` 包裹；不执行全量测试。

## 1. 应用标识与源码包迁移

- [ ] 1.1 把 `android/app/build.gradle.kts` 的 `namespace` 与 `defaultConfig.applicationId` 改为 `top.kariscode.wmm`，并把 `MainActivity.kt` 迁到 `android/app/src/main/kotlin/top/kariscode/wmm/` 且改 `package` 行；验证：`timeout 600s flutter build apk --debug` 成功，`$ANDROID_HOME/build-tools/36.0.0/aapt dump badging build/app/outputs/flutter-apk/app-debug.apk | head -1` 的包名为 `top.kariscode.wmm.debug`，且 `grep -rn "com.example" android/app/src android/app/build.gradle.kts` 无结果。
- [ ] 1.2 在 `buildTypes` 里给 `debug` 加 `applicationIdSuffix = ".debug"`，给 `profile` 同样加后缀，保留 release 现状（debug keystore 签名）；验证：`timeout 600s flutter build apk --profile` 成功且 `aapt dump badging build/app/outputs/flutter-apk/app-profile.apk | head -1` 显示 `top.kariscode.wmm.debug`，`timeout 600s flutter build apk --release` 的产物显示 `top.kariscode.wmm`。
- [ ] 1.3 把清单 `android:label` 改为占位符 `${appName}`，`defaultConfig` 设为 `Where My Money`，debug 与 profile 覆盖为 `WMM Debug`；验证：`aapt dump badging build/app/outputs/flutter-apk/app-release.apk | grep application-label` 为生产文案，`app-debug.apk` 为调试文案。

## 2. 验收脚本

- [ ] 2.1 把 `tool/scheduled_interruption_acceptance.sh` 与 `tool/template_interruption_acceptance.sh` 的 `PKG` 改为 `top.kariscode.wmm.debug`，并在注释里写明两者面向调试构建；验证：`grep -n 'PKG=' tool/*_interruption_acceptance.sh` 两处均为新值，`bash -n tool/scheduled_interruption_acceptance.sh tool/template_interruption_acceptance.sh` 通过，脚本内不再出现旧标识。

## 3. 文档

- [ ] 3.1 在 `docs/where-my-money-technical-architecture.md` 增补「构建身份与账本隔离」：三个构建类型的应用标识与私有数据目录、`release` 只用于发布与最终验收、旧标识 `com.example.where_my_money` 的账本对新包不可达属于预期；验证：文中表格的包名与 1.1、1.2 构建产物一致，且不描述已不存在的 flavor 或运行时分支。

## 4. 真机并排安装与账本隔离

- [ ] 4.1 在真机或模拟器安装调试包与生产包，确认两者并排存在、启动器标签可区分，`adb shell pm list packages | grep kariscode` 显示 `top.kariscode.wmm` 与 `top.kariscode.wmm.debug` 两条；验证：两个图标可同时启动，未出现覆盖安装提示。
- [ ] 4.2 在调试包记一笔流水，再在生成包记另一笔，交替启动确认各自只看到自己的数据；验证：`adb shell run-as top.kariscode.wmm.debug ls -l no_backup` 与生产包各自的 `ledger.sqlite` 均在独立目录，且两边流水互不可见。
- [ ] 4.3 确认 `flutter run` 仍能把调试包拉起并热重载；验证：`flutter run -d <device>` 后 `adb shell pidof top.kariscode.wmm.debug` 有输出、`adb shell pidof top.kariscode.wmm` 无输出。
- [ ] 4.4 说明并记录旧标识的处置：确认设备上 `com.example.where_my_money` 的数据目录仍存在且新包无法读取，卸载旧包后该目录随之清除；验证：卸载前 `adb shell pm list packages | grep com.example` 有结果，卸载后无结果，调试包数据不受影响。

## 5. 规划校验

- [ ] 5.1 运行 `timeout 30s openspec validate separate-debug-and-release-packages --strict --no-interactive` 通过，并确认 `specs/offline-ledger/spec.md` 的五条场景与本文档、`design.md` 无矛盾。

## Workflow follow-up

- 评审通过后按 `openspec-archive-change` 归档，并在归档记录中写明真机并排安装与账本隔离的验收结果。
- 若后续需要「release 模式的测试包」，另提变更加 `releaseTest` 构建类型或 flavor，不在本次范围内追加。
