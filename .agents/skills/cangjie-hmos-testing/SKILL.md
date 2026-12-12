---
name: cangjie-hmos-testing
description: "仓颉鸿蒙测试能力路由。用于为 HarmonyOS 应用的执行或评估测试：已有应用结合 spec 的设备级测试与评测使用 hmos-app，ArkUI 页面或组件的 UI 单元测试使用 hmos-ui。不用于普通构建修复、运行故障诊断或非 UI 的通用仓颉单元测试。"
---

# 仓颉鸿蒙测试

根据测试目标选择一个子 Skill，并完整读取所选子 Skill 的 `SKILL.md` 后执行。不要默认同时加载两个子 Skill，也不要在父级重复其详细流程。

## 能力路由

### 鸿蒙应用测试：hmos-app

当用户提供已有 HarmonyOS 应用及需求 spec，并希望完成以下一项或多项工作时，读取并遵循 [references/hmos-app/SKILL.md](references/hmos-app/SKILL.md)：

- 从 spec 生成应用级测试场景或自动化用例；
- 构建、安装并在真机或模拟器上执行端到端回归；
- 根据设备执行证据生成应用评测报告；
- 对 spec 与已有应用实现的一致性进行验证。

该模式评测仓库中的现有应用，不生成或修复应用业务代码。目录调整后，子 Skill 中的 `<skill目录>/scripts/...` 统一解析为本父 Skill 目录下的 `scripts/...`。

### UI 单元测试：hmos-ui

当目标是 ArkUI 页面或组件的单元级验证，并涉及组件渲染、状态变化、事件回调、交互行为、依赖替身、断言或 UI 测试代码时，读取并遵循 [references/hmos-ui/SKILL.md](references/hmos-ui/SKILL.md)。典型输入是页面或组件源码、待测行为、测试工程或已有测试文件，而不是完整应用的 spec-first 设备评测任务。

该子 Skill 覆盖：UI 测试三层模型（`std.unittest` 底座、TestRunner/AbilityDelegator 适配、`ohos.ui_test` 控件驱动）、宿主页注入式被测视图、`waitForComponent` 等待链与 inspector 属性断言、测试套注册与 `aa test`/xdevice 执行链路、设备预置与常见故障排障。`.cj` 写入仍须配对加载 `cangjie-lang-features` 与 `cangjie-std`；组件编码规则见 `cangjie-hmos-arkui`；Hvigor/ohpm 构建失败转 `cangjie-hmos-build`。

## 选择规则

1. 输入包含“已有应用 + spec”，输出要求包含设备回归或评测报告：选择 `hmos-app`。
2. 输入聚焦某个页面、组件或 UI 行为，并要求编写或完善单元测试：选择 `hmos-ui`。
3. 同一请求同时要求 UI 单元测试和应用级设备评测：分别加载两个子 Skill，先确定共享的测试范围，再按各自契约执行和报告；不要用其中一种测试替代另一种。
4. 用户只说“鸿蒙测试”时，先根据现有输入判断：spec 与应用仓库指向 `hmos-app`，组件源码、测试目标或测试文件指向 `hmos-ui`。仍无法判断且选择会实质影响产物时，再询问一个简短问题。

## 边界

- 仅处理 Hvigor、ohpm、签名或 HAP 构建失败：使用 `cangjie-hmos-build`。
- 仅排查白屏、崩溃、ANR、hilog 或单点运行交互故障：使用 `cangjie-hmos-app-diagnose`。
- 非 UI 的普通仓颉函数、类或库单元测试不进入本路由。
- 应用测试发现产品缺陷时按测试结果记录，不自动扩展为产品代码修复任务。
