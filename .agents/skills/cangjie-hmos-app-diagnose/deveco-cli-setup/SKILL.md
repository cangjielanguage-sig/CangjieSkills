---
name: deveco-cli-setup
description: "Optional nested DevEco CLI environment setup for cangjie-hmos-app-diagnose. Use only after the parent Skill is loaded and the user explicitly asks to detect, install, upgrade, repair, enable, or configure DevEco CLI or DevEco MCP. Not for ordinary diagnosis, Cangjie builds, or automatic recovery when CLI is absent."
---

# DevEco CLI 诊断协同配置子 Skill

## 核心职责

本 Skill 是 `cangjie-hmos-app-diagnose` 的可选子 Skill。仅在用户明确选择 DevEco CLI 时，为已经安装仓颉鸿蒙 Skills 的 Agent 建立外部协同环境；只处理 CLI 状态探测、安装或升级、PATH 修复和可选 MCP 配置，完成后返回父 Skill。

## 强制边界

1. 只在父 Skill 已加载、用户明确要求使用、安装、检查或配置 DevEco CLI，且当前任务尚未确认 CLI 就绪时执行本 Skill。普通构建和诊断不得自动触发。
2. 触发后先探测，后变更。始终先运行 `scripts/check_deveco_cli.py`。
3. 安装、升级、卸载、PATH 持久化或写入 MCP 配置前，先向用户说明影响并取得授权。
4. 不执行 `devecocli init` 的默认 Skill 安装模式、`devecocli init --skill` 或 `devecocli skills add`。
5. 不安装、覆盖、删除或迁移现有仓颉鸿蒙 Skills。
6. 不把 DevEco MCP 描述为仓颉 `.cj` 检查器；它只作为 ArkTS/C++ 语法检查的可选增强。
7. 不自动接受模拟器许可，不自动下载大镜像，不自动创建/删除模拟器，不循环重试长时间操作。
8. 不默认使用 `sudo npm install -g`；权限失败时优先修复 Node/npm 全局目录。
9. 以当前安装版本的 `devecocli --help` 和子命令 `--help` 为事实来源。
10. 普通任务的主责仍属于 `cangjie-hmos-build` 或父 Skill；setup 完成后立即返回父 Skill，不在本 Skill 内做构建归因或日志诊断。
11. 仓颉构建固定使用 `cangjie-hmos-build/build.py`。禁止调用 `devecocli build`、`devecocli build clean`，也不为构建请求探测或安装 CLI。
12. `devecocli run` 默认可能触发 CLI 构建；仓颉项目只有在 Skill 构建已成功、产物已存在且当前帮助包含 `--skip-build` 时，才允许执行 `devecocli run --skip-build`。

## 执行流程

### 1. 确认 Skills 前提

确认当前嵌套结构及顶层 Skills 至少包含：

- 父 Skill：`../SKILL.md`
- 诊断增强子 Skill：`../deveco-cli-enhance/SKILL.md`
- 构建 Skill：`../../cangjie-hmos-build/SKILL.md`

前提不满足时停止，不要由本 Skill 反向安装仓颉鸿蒙 Skills。

### 2. 运行只读探测

从本 Skill 目录执行：

```bash
python scripts/check_deveco_cli.py --capabilities --json
```

处理具体项目时追加：

```bash
python scripts/check_deveco_cli.py --project <仓颉鸿蒙项目根目录> --capabilities --json
```

脚本只读取环境，不联网、不安装、不改配置。根据 `scenario` 分流：

| `scenario` | 处理 |
|------------|------|
| `installed_healthy` | 保留现有安装，按任务核对所需命令 |
| `installed_broken` | 读取执行手册的 PATH、多版本和损坏安装流程 |
| `installed_path_issue` | 修复 PATH，不先重装 |
| `not_installed` | 检查 Node/npm 与 DevEco Studio，授权后安装 |

读取 `references/DEPLOY.md` 中与当前场景对应的章节，不要把全部参考内容复述给用户。

### 3. 处理已安装场景

1. 运行 `devecocli --version`、`devecocli --help` 和当前任务所需子命令 `--help`。
2. 对协同主能力核对 `run`、`device`、`emulator`、`log` 和 `ui`，并确认 `run --help` 包含 `--skip-build`；不探测或使用 `devecocli build`，也不把 `docs` 或 Agent Skill 安装当作核心就绪条件。
3. 正常可用时不重装、不强制升级。
4. 命令缺失但 npm 全局包存在时，先用 `npm prefix -g` 定位 PATH。
5. 多版本时列出全部命令路径，确认当前 shell 实际命中项。
6. 如用户要求禁用扩展，先检查 `devecocli extension --help`。命令不存在时报告版本差异，不得改用 `skills remove`。
7. 发现旧方案注入的 `deveco-cli` Skill 时只报告，不自动删除。
8. 只有任务确实需要新命令且当前版本不支持时，才在用户授权后升级。

### 4. 处理未安装场景

1. 确认 Node.js 和 npm 可用，并核对待安装包的 `engines.node` 要求。
2. 说明将执行联网的 npm 全局安装并请求用户授权。
3. 获得授权后执行：

```bash
npm install -g @deveco/deveco-cli@latest
```

4. 运行 `devecocli --version` 和 `devecocli --help`。
5. 命令仍不可见时进入 PATH 修复，不重复安装。
6. 不继续安装 DevEco CLI 自带 Skill。

### 5. 按需配置 MCP

仅在用户明确要求 ArkTS/C++ 语法检查并授权写入配置时执行。优先项目级配置：

```bash
cd <仓颉鸿蒙项目根目录>
devecocli init --mcp --agent <agent-name> --project .
```

只有用户明确要求跨项目使用时才配置全局 MCP。配置后重启或刷新 Agent，并确认当前任务所需工具可调用。

### 6. 就绪检查

只检查当前任务依赖的能力：

1. CLI：`devecocli --version`、`devecocli --help`。
2. 命令面：`run/device/emulator/log/ui --help`，其中 `run` 必须支持 `--skip-build`。
3. 仓颉工具链：`cjpm --version`、`cjc --version`。
4. 项目：仓颉构建由 `cangjie-hmos-build/build.py` 完成；构建成功且产物存在后，按需确认 `devecocli run --help` 支持 `--skip-build`。不得据此推导 CLI 可以构建仓颉项目。
5. 设备：仅在运行任务需要时执行 `devecocli device list --format json` 或 `devecocli emulator list --format json`。
`device list` 为空只表示没有 HDC 活动目标；`emulator list` 为空只表示当前执行上下文没有发现本地实例。两者都不表示 CLI 安装失败。DevEco Studio 缺失时可报告“CLI 已安装，协同未完全就绪”。

## 协同移交

完成 setup 后返回父 Skill，再由父 Skill 按任务移交：

| 后续任务 | 主责 Skill | DevEco CLI 角色 |
|----------|------------|-----------------|
| 仓颉鸿蒙构建 | `cangjie-hmos-build` | 不参与构建；固定由 `build.py` 执行 |
| 设备、模拟器、运行、日志、UI 或崩溃 | `cangjie-hmos-app-diagnose` | 父 Skill 探测到 CLI 后按需加载嵌套 `deveco-cli-enhance`，在编号挂接点提供结构化设备/模拟器、`run --skip-build`、log 和 UI 原子命令 |
| 鸿蒙平台文档 | `cangjie-hmos-doc-search` | 本地 docs 只作补充证据 |
| 项目初始化 | `cangjie-hmos-project-init` | 不用通用 `devecocli create` 替换仓颉专用模板 |

构建链固定使用 `build.py` 并保留 `SyncCangjieResource` 等仓颉步骤。不要因为 CLI 已安装就调用 `devecocli build`，也不要用普通 `devecocli run` 隐式触发 CLI 构建。

## 输出要求

只报告当前 CLI 路径与版本、任务所需命令是否可用、是否修改环境，以及下一步移交的领域 Skill。不要输出与当前任务无关的检查项。
