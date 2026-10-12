---
name: cangjie-project-init
description: "当需要新建通用仓颉命令行或库的 cjpm 工程并完成首次构建运行，或安装/选择仓颉 SDK、配置环境、检查 cjc/cjpm 可用性时使用。默认复用 PATH 中的工具。新建 HarmonyOS 应用使用 cangjie-hmos-project-init；只创建编译单文件 main 使用 cangjie-cjc；已有工程的包结构与依赖配置问题使用 cangjie-package-manage，已有编译或链接错误的修复使用 cangjie-build-diagnose。"
---

# 仓颉项目初始化

完成从 SDK 到首个可运行 cjpm 工程的闭环。默认直接使用 PATH 中的 `cjc`、`cjpm`；安装或切换 SDK 时按宿主、目标及项目版本选择官方发行包。

本 Skill 由本文和 `references/` 组成，不依赖仓库脚本。同级 Skill 是可选协作入口，缺失时按本文及目标 SDK 文档完成相应步骤；主动加载其他 Skill 时再核对其额外工具要求。目标版本文档与实际工具帮助优先于仓库参考副本。

## 判断项目形态

- 只需一个 `main.cj`：准备环境后按 [cjc](../cangjie-cjc/SKILL.md) 创建与验证单文件，无需生成 cjpm 工程。
- 通用命令行应用/库：按下述流程初始化 cjpm。
- HarmonyOS 应用：保留 DevEco SDK 和工程版本，交给 [鸿蒙项目初始化](../cangjie-hmos-project-init/SKILL.md) 生成模板，用 [鸿蒙构建](../cangjie-hmos-build/SKILL.md) 验证；通用 `cjpm init` 不生成 HAP/HAR 工程。
- 已有 `cjpm.toml`：读取已有配置，按 [包管理](../cangjie-package-manage/SKILL.md) 检查，不重新初始化覆盖。

## 准备工具链

直接执行 `cjc --version` 和 `cjpm --version`，成功后继续初始化。记录版本及宿主/目标平台，两个工具的版本号不要求字面相同。项目有明确版本或平台约束时核对该约束。

仅在命令缺失、环境报错或用户明确要求安装/切换时，读取 [SDK 选择与环境配置](references/sdk-setup.md)。日常初始化无需查找安装目录或断言工具路径。命令失败时先解决报错，再执行后续步骤。

## 创建可执行工程

1. 确认用户目录与合法包名，检查已有文件。模块名使用目标 SDK 支持的 ASCII 普通标识符并避开关键字；目录名可与模块名不同，显式传 `--name`，不要直接将带连字符或中文的目录名作为包名。对新工程使用空目录；不覆盖现有 `src/main.cj` 或 `cjpm.toml`。
2. 检查当前版本 `cjpm init --help`，在父目录执行：

   ```shell
   cjpm init --name demo --path demo --type=executable
   ```

3. 退出码为 0 后进入 `demo`。最小关键文件为 `cjpm.toml` 和 `src/main.cj`，保留初始化器生成的其它文件；读取配置与源码，确认 `[package].name`、源码根和包声明一致。优先保留 SDK 生成的 manifest，不手写跨版本的 `cjc-version`。
4. 在工程根目录执行 `cjpm build -V`；成功后执行 `cjpm run --skip-build`（先确认该版本支持）。如需编辑源码，核对目标版本语法/API，可查 [语言特性](../cangjie-lang-features/SKILL.md) 与 [标准库](../cangjie-std/SKILL.md)，使入口输出一条确定消息。
5. 确认构建与运行均退出 0，输出与生成源码一致。通常可执行文件在 `target/release/bin`，但应报告此次实际产物路径，不能硬编码其它 SDK 的布局。

## 创建库工程

1. 在父目录执行 `cjpm init --name mylib --path mylib --type=static`；需要动态库则选 `dynamic`。检查退出码和生成目录，不能假定初始化器会生成库源码或 `main.cj`。
2. 在空的 `mylib/src/` 中创建 `lib.cj`，包名与生成的 manifest 对齐，例如：

   ```cangjie
   package mylib
   public func answer(): Int64 { return 42 }
   ```

3. 在库根目录执行 `cjpm build -V`，除了退出码，还检查日志和实际 `.cjo`、静态/动态库产物。`no '.cj' file` 加退出码 0 不代表已有可用库。扩展为子包时，每个源码包及其上游包目录都须直接包含至少一个 `.cj`；只有 `src/child/` 有源码而 `src/` 为空时，可能没有包参与构建。
4. 创建单独的可执行消费工程 `libcheck`，在其 manifest 的 `[dependencies]` 表合并 `mylib = { path = "../mylib" }`；保留其他字段。消费端源码为：

   ```cangjie
   package libcheck
   import mylib.answer
   main() { println(answer()) }
   ```

5. 在消费工程执行 `cjpm build -V`，确认链接的是所选库类型；成功后 `cjpm run --skip-build`，预期输出 `42`。动态库还需按 SDK 和实际产物位置配置运行时加载路径。无需保留验证工程时，只清理本次创建的临时消费端。

跨平台产物只在兼容目标运行；无法运行时分别报告库构建、消费端链接与运行的验证状态。

## 失败与交付

工具无法启动先诊断环境；源码、依赖或链接失败按 [构建诊断](../cangjie-build-diagnose/SKILL.md) 处理。缺少 SDK 包、下载权限或目标设备时继续完成能验证的部分，明确具体缺口，不报告首次运行成功。

交付包括工程路径、工具版本、宿主/目标平台、构建和运行命令/退出码、预期及实际输出。若本次修改了环境配置，补充其作用域及新终端所需的加载方式。

依据：[安装工具链](../cangjie-original-docs/kernel/source_zh_cn/first_understanding/install.md)、[cjpm 手册](../cangjie-original-docs/tools/source_zh_cn/cmd-tools/cjpm_manual.md)。
