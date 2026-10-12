---
name: cangjie-build-diagnose
description: "当独立仓颉命令行或库工程的 cjc/cjpm 报语法、类型、废弃 API、链接（如 undefined reference）或运行库加载错误，需要分析日志、修复并重新构建验证时使用。鸿蒙应用的 Hvigor/ohpm 构建、HAP/HAR 打包失败使用 cangjie-hmos-build；包识别、workspace、import 依赖可见性、no '.cj' file、can not find dependencies 或循环依赖问题优先使用 cangjie-package-manage。"
---

# 仓颉构建与诊断

将日志中的根因变成最小可验证修复。错误关键词只用于归类，修复必须有源码、配置、版本文档或实际命令证据。

本 Skill 无配套脚本依赖，使用本文、`references/` 和目标 SDK 即可开展诊断。同级 Skill 链接为可选的专题协作；缺失时使用目标 SDK 文档，主动加载时再核对其额外工具要求。涉及版本差异，以目标 SDK 的实际签名、随附文档和迁移说明为准；仓库专题和 [原始文档](../cangjie-original-docs/SKILL.md) 用于检索，不能覆盖不同版本的契约。

## 收集与复现

1. 找到入口：单文件 cjc、cjpm 模块/workspace，或 HarmonyOS 工程。默认使用 PATH 中的工具，记录原命令、工作目录、`cjc --version` / `cjpm --version`、host/target、debug/release 及增量模式。
2. 优先读取用户已有完整日志，再检查报错位置附近的源码和 `cjpm.toml`。日志不全时重跑同一入口并打开详细日志：cjpm 使用 `build -V`，cjc 使用 `-V`；保留原有 target、成员和其它参数。命令和环境不可用时明确哪些结论只是静态推断。
3. 按 [日志采集与错误模式](references/error-patterns.md) 归类。找到最早的有效失败阶段，结合紧随其后的 `note`、源码范围和依赖链；并行构建的首行不一定是根因。把上层 `build failed` 与下游级联错误分开。
4. 主日志若提示脚本输出被重定向，沿提示读取对应模块的实际 `script-log`。区分 `build.cj` 编译、pre-build、post-build 和业务源码阶段；依赖模块也可能运行脚本，`build -V` 的控制台输出不一定包含其根因。

## 定位与修复

- **语法/类型**：配合 [语言特性](../cangjie-lang-features/SKILL.md) 和 [标准库](../cangjie-std/SKILL.md)，检查包/import 位置、名称绑定、可变性、Option、泛型约束、参数和所有返回路径。修复首次根因后重建，不一次改写所有级联报错。
- **废弃或移除 API**：从告警确定包、符号、目标 SDK 和版本；读对应版本的原始 API/迁移说明。核对替代接口的签名、返回类型、副作用、失败语义和平台可用性，再修改调用和 import。扩展库使用 [stdx](../cangjie-stdx/SKILL.md)，鸿蒙 API 使用 [鸿蒙文档检索](../cangjie-hmos-doc-search/SKILL.md)。禁止凭同名 API 猜迁移或用 `-Woff deprecated` 作为修复。
- **依赖/包结构**：按 [包管理](../cangjie-package-manage/SKILL.md) 检查模块名、组织名、源码根、workspace、依赖可见性、锁定版本、target 条件以及二进制导入路径。区分网络/认证故障与声明错误，保留 `cjpm.lock`，不盲目升级全部依赖。
- **链接/加载**：按 [cjc](../cangjie-cjc/SKILL.md) 区分 `.cjo` 导入、`-L/-l` 链接、运行库加载；核对架构、ABI、SDK 和动态/静态模式。链接通过但运行找不到库属于加载问题。
- **平台配置**：确认是否误用宿主 SDK、错误 target/sysroot 或不支持的编译选项。HarmonyOS 构建由 [鸿蒙构建](../cangjie-hmos-build/SKILL.md) 复现并遵循其既有排查顺序；本 Skill 处理其中 cjc/cjpm 子阶段，修复后仍回到原应用入口验证。

## 验证闭环

每轮说明“证据 → 根因假设 → 最小修改 → 同入口重建结果”。保存构建退出码，确认生成新产物；涉及 API/行为变化时运行相关测试或最小用例，保留原需求、接口和可观察行为。不能通过删掉业务逻辑或换成演示程序来证明修复。怀疑缓存时，检查并关闭 cjpm profile/CLI 与 cjc 透传的两层增量，用一致配置和独立输出目录做全量对照。

只有原入口构建通过且相关行为得到验证才报告修复成功；只修复子阶段、仅静态检查、目标设备不可用时分别标明验证范围。相同错误在没有新证据时停止重复试改，列出已尝试方案及缺失的 SDK/依赖/日志等具体信息。

交付包含根因及文件位置、修改或迁移要点、验证命令/退出码和仍未解决的告警。若需沉淀高频模式，只记录经重建验证的方案并附适用版本，不将一次性路径写成通用要求。
