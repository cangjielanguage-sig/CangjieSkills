---
name: cangjie-cjc
description: "当需要创建并编译单文件 main、直接用 cjc 编译源码包或库、选择编译/链接选项、配置交叉编译或增量编译、核对 cjpm 透传编译参数时使用。安装 SDK 或新建通用 cjpm 工程使用 cangjie-project-init；已有语法、类型、API 或链接错误的定位修复使用 cangjie-build-diagnose；鸿蒙应用的 Hvigor 构建与 HAP/HAR 打包使用 cangjie-hmos-build。"
---

# 仓颉编译器

将源码编译成用户需要的可执行文件或库，并以实际退出码、产物和运行结果验证。普通应用使用 `cjc`；`cjc-frontend` 只完成前端到 LLVM IR 的编译，不能替代完整构建。

本 Skill 只需本文、`references/` 和目标 SDK，无配套脚本依赖。下文的同级 Skill 链接是可选协作入口；未安装时按本文和目标 SDK 文档继续。主动加载其他 Skill 时，其额外工具要求应单独核对。版本冲突时，目标 SDK 随附文档、实际帮助与诊断优先于仓库参考副本。

## 开始前

1. 确认工作目录、宿主系统/架构、目标平台以及预期产物。默认使用 PATH 中的工具，执行 `cjc --version`、`cjc --help`；涉及 cjpm 时也确认 `cjpm --version`。命令不可用或与项目明确约束不匹配时按 [项目初始化](../cangjie-project-init/SKILL.md) 处理。
2. 以项目指定 SDK、该版本帮助和文档为准。区分宿主编译器版本、目标平台和应用 SDK 版本，不能用另一版本或另一目标的编译成功证明兼容。
3. 创建或修改 `.cj` 时核对目标版本的语法和 API，可按需查 [语言特性](../cangjie-lang-features/SKILL.md) 和 [标准库](../cangjie-std/SKILL.md)。有 `cjpm.toml` 的工程保留包/依赖配置，检查入口 manifest、源码目录、package/import 和依赖；复杂规则可查 [包管理](../cangjie-package-manage/SKILL.md)，不用单文件命令绕过原工程。

## 选择编译方式

- **单文件 main 或最小复现**：读 [基础编译与选项](references/commands.md)，创建最小 `main.cj`，显式指定输出名称，编译后在宿主可运行的目标上运行。
- **源码包、静态库、动态库、导入或链接参数**：同一参考包含 `-p`、`--output-type`、`.cjo` 与 native 库路径的区别。直接编译多个文件时，它们应属于同一包；多包工程优先由 cjpm 管理编译顺序。
- **交叉编译、增量构建**：读 [交叉与增量编译](references/cross-incremental.md)。先确认 SDK 支持的 host/target 组合及目标库；没有匹配工具链时报告缺口，不猜测 triple 或路径。
- **HarmonyOS HAP/HAR**：使用现有 [鸿蒙构建](../cangjie-hmos-build/SKILL.md) 完成应用构建；cjc 成功只验证仓颉编译阶段，不能代表应用打包、签名或设备运行成功。

## 验证与交付

保留完整命令、执行目录、SDK 版本、退出码和产物路径。编译失败后使用 [构建与诊断](../cangjie-build-diagnose/SKILL.md)，只在编译成功后运行新产物；不要误运行上次遗留的程序。库产物验证生成与消费端链接，不能把库当作可执行程序运行。交叉目标无法运行时明确说明只完成编译验证。

## 原始依据

- [cjc 使用](../cangjie-original-docs/kernel/source_zh_cn/compile_and_build/cjc_usage.md)
- [编译选项](../cangjie-original-docs/kernel/source_zh_cn/Appendix/compile_options.md)：遇到选项组合或平台限制时按对应标题核对，不整本加载。
- [cjpm 手册](../cangjie-original-docs/tools/source_zh_cn/cmd-tools/cjpm_manual.md)：透传参数和包级构建行为。
