# Cangjie HarmonyOS Skills

面向**仓颉语言与鸿蒙应用开发**的 AI Skills 工具集，覆盖鸿蒙应用的需求分析、编码、构建与调试，以及仓颉命令行工具和 Web 服务工程。

## 快速安装

在你的**项目根目录**执行。鸿蒙项目的根目录与 `entry`、`AppScope` 同级。

```bash
npx skills add https://gitcode.com/Cangjie-SIG/CangjieSkills.git#cangjie-harmonyos-cbgSR-6.0.2.636-compatible -a opencode -y
```

> 根据你使用的 AI 开发工具，`-a` 后可替换为 `claude-code`、`cursor`、`github-copilot`、`trae` 等，详见 [skills CLI 文档](https://www.npmjs.com/package/skills)。

如果没有 Node.js 环境，也可以手动克隆本仓库的 `cangjie-harmonyos-cbgSR-6.0.2.636-compatible` 分支，将 `.agents/skills` 目录复制到项目根目录，并根据你实际使用的工具将`.agents`更名为`.opencode`或`.claude`。

## 安装后配置

构建路径直接写在 `cangjie-hmos-build/build.py` 顶部。如果你的 DevEco Studio 安装位置与默认值不同，请打开该文件修改对应平台的常量：

```python
# Windows 默认路径
DEVECO_HOME_WINDOWS = r"C:/Program Files/Huawei/DevEco Studio"
# Linux 默认路径
DEVECO_HOME_LINUX = "/opt/DevEco-Studio"
# macOS 默认路径
DEVECO_HOME_MACOS = "/Applications/DevEco-Studio.app/Contents"
```

仓颉 SDK 路径会自动检测，无需手动配置。**改完即可使用。**

## 安装后可选启用 DevEco CLI 协同

Skills 安装完成后，可让 `cangjie-hmos-app-diagnose` 按明确请求加载嵌套的 `deveco-cli-setup`，检测并准备 DevEco CLI：

```text
请使用 $cangjie-hmos-app-diagnose，并加载其子 Skill $deveco-cli-setup 检测当前环境，按检测结果启用 DevEco CLI 协同。
```

setup 子 Skill 会区分“已经安装”、“PATH 异常”、“安装损坏”和“尚未安装”场景；安装、升级、持久 PATH、扩展操作或 MCP 配置前会先请求确认。它不会因普通诊断缺少 CLI 自动触发，也不会通过 `devecocli init --skill` 或 `devecocli skills add` 安装、覆盖本仓库 Skills。

## 开发样例

| 读书应用 | 电影院选座应用 |
|:---:|:---:|
| ![读书应用](https://raw.gitcode.com/user-images/assets/9193544/2a6fce05-0a70-4ca3-93ae-34d232fa688b/book.png '读书应用') | ![电影院选座应用](https://raw.gitcode.com/user-images/assets/9193544/70ba4747-ed4e-4508-bdbc-264b7376c22c/微信图片_20260324103103_152_4.png '电影院选座应用') |

## Skills 一览

| 分类 | Skill | 说明 |
|------|-------|------|
| **鸿蒙开发** | `cangjie-hmos-doc-search` | 基于Openviking的鸿蒙开发文档语义检索 |
| | `cangjie-hmos-project-init` | 从零初始化可运行的仓颉鸿蒙项目模板（含完整目录与配置） |
| | `cangjie-hmos-requirements` | 鸿蒙需求分析与设计 Skill（需求分析→方案设计→知识搜集） |
| | `cangjie-hmos-arkui` | 仓颉 ArkUI 声明式 UI、build()、状态宏、观察边界与渲染控制防错指南 |
| | `cangjie-hmos-build` | 标准构建与日志采集，失败按固定优先级排查（Evolution→基础技能→文档检索） |
| | `cangjie-hmos-evolution` | 仅沉淀 BUILD SUCCESSFUL 后的已验证经验，失败排查优先复用历史记录 |
| | `cangjie-hmos-stdx` | 鸿蒙项目 stdx 依赖自动解压与 `entry/cjpm.toml` 路径配置 |
| | `cangjie-hmos-app-diagnose` | 构建成功后采集截图、控件树和 hilog 并生成交互场景；嵌套 `deveco-cli-enhance` 补充诊断能力，或按明确请求加载 `deveco-cli-setup` 准备 CLI 环境 |
| | `cangjie-hmos-auto-case-eval` | 对已有鸿蒙应用按 spec 生成原子测试用例，执行设备回归并输出 Markdown/HTML 评测报告 |
| **仓颉语言** | `cangjie-lang-features` | 仓颉语言核心特性优先参考（语法、类型、泛型、并发、项目管理等） |
| **工具链** | `cangjie-cjc` | 单文件与源码包编译、编译/链接选项、交叉编译与增量编译 |
| | `cangjie-build-diagnose` | cjpm/cjc 日志解析，语法、类型、废弃 API、依赖、链接与平台问题修复及重建验证 |
| | `cangjie-project-init` | SDK 选择/安装、环境配置、最小 cjpm 工程初始化与首次构建运行 |
| **互操作** | `cangjie-arkts-interop` | 仓颉与 ArkTS 互操作实战（@Interop 宏优先，库方式兜底） |
| **标准库** | `cangjie-std` | 仓颉标准库常用功能速查（核心类型、集合、IO、网络、并发、正则等） |
| | `cangjie-stdx` | 仓颉扩展标准库速查（JSON、日志、编码、HTTP、WebSocket、TLS 等） |
| **应用工程** | [`cangjie-cli-tool-skill`](.agents/skills/cangjie-cli-tool-skill/SKILL.md) | 命令行参数、stdin/stdout/stderr、进程级测试与分发 |
| | [`cangjie-scene-web-service`](.agents/skills/cangjie-scene-web-service/SKILL.md) | stdx HTTP 服务的分层、路由、错误契约、可观测性与交付 |
| **文档兜底** | `cangjie-original-docs` | 仓颉语言 / 标准库 / 扩展标准库 / 工具链原始文档 |
