# DevEco CLI 协同启用执行手册

> 本手册只在父 Skill `cangjie-hmos-app-diagnose` 已加载，且用户明确要求安装、检查、修复或配置 DevEco CLI 时，由子 Skill `deveco-cli-setup` 按需读取。普通构建和诊断不得自动进入本流程。前提是仓颉鸿蒙 Skills 已经安装。
>
> 目标是让 Skills 调用独立的 DevEco CLI，而不是让 DevEco CLI 再安装或管理一套 Skills。

## 目录

- [只读探测](#只读探测)
- [状态分流](#状态分流)
- [场景一：已经安装 DevEco CLI](#场景一已经安装-deveco-cli)
- [场景二：尚未安装 DevEco CLI](#场景二尚未安装-deveco-cli)
- [可选 MCP 配置](#可选-mcp-配置)
- [就绪检查](#就绪检查)
- [故障处理](#故障处理)
- [状态回报](#状态回报)

## 只读探测

先在 Skill 目录运行只读探测：

```bash
python scripts/check_deveco_cli.py --capabilities --json
```

处理现有项目时传入项目根目录：

```bash
python scripts/check_deveco_cli.py --project <project-root> --capabilities --json
```

不要在探测前执行 npm 安装、升级或 `devecocli init`。

## 状态分流

| `scenario` | 含义 | 下一步 |
|------------|------|--------|
| `installed_healthy` | 命令存在且版本可读取 | 保留安装并检查任务所需命令 |
| `installed_broken` | 命令存在但不能正常启动 | 检查 Node、PATH、多版本和损坏安装 |
| `installed_path_issue` | npm 包存在但命令不可见 | 修复 PATH，不先重装 |
| `not_installed` | 命令和 npm 包都不存在 | 授权后安装 |

## 场景一：已经安装 DevEco CLI

### 1. 核实命令与版本

PowerShell（Windows，或 macOS 上的 pwsh）：

```powershell
Get-Command devecocli -All -ErrorAction SilentlyContinue
devecocli --version
devecocli --help
```

macOS / Linux 的 zsh、bash：

```bash
command -v devecocli
type -a devecocli
devecocli --version
devecocli --help
```

记录实际命令路径、版本和重复路径。调用具体能力前核实对应帮助：

```bash
devecocli run --help
devecocli device --help
devecocli emulator --help
devecocli log --help
devecocli docs --help
devecocli ui --help
```

命令与当前任务匹配时保留现有安装，不重装、不强制升级。

### 2. 修复 PATH

如果 npm 全局包存在但命令不可见，执行：

```bash
npm list -g @deveco/deveco-cli --depth=0
npm prefix -g
```

处理顺序：

1. 获取 npm 的真实全局前缀。
2. 确认可执行文件目录是否在当前 shell 的 PATH 中。
3. 优先重新打开终端或按实际 Node 管理器修复 PATH。
4. 再次运行 `devecocli --version`。
5. 只有确认包损坏时才重装。

不要硬编码统一 npm 路径。系统 Node、nvm、fnm 和 Homebrew 的全局目录不同。

### 3. 处理多版本或损坏安装

1. 列出所有 `devecocli` 路径。
2. 确认当前 shell 命中的文件与其 Node 运行时。
3. 核对安装包的 `engines.node`。
4. 优先修复 PATH 和 Node 归属。
5. 需要覆盖安装或卸载时，先说明全局影响并取得授权。

不要在未定位命令来源前反复执行全局安装。

### 4. 按需升级

只有当前任务需要的命令在旧版本中不存在时才建议升级。取得授权后二选一：

```bash
devecocli update
```

或：

```bash
npm install -g @deveco/deveco-cli@latest
```

升级后重新检查版本、总帮助和任务所需子命令帮助。

### 5. 处理旧 Skill 遗留

旧方案可能已经注入名为 `deveco-cli` 的 Skill。发现后：

1. 记录实际目录和是否仍被 Agent 发现。
2. 不再次安装，不允许其覆盖仓颉鸿蒙 Skills。
3. 不在 setup 流程中自动删除。
4. 发生触发冲突时报告“建议迁移/清理”，由用户单独授权删除。

### 6. 版本化扩展检查

只有用户明确要求管理 CLI 扩展时才执行：

```bash
devecocli extension --help
```

- 命令存在：先 `extension list`，再对精确 id 执行 `extension disable <id>`。
- 命令不存在：报告当前安装版本不支持。
- 不得改用 `skills remove`；`skills` 管理 Agent Skills，不是 CLI 扩展开关。

## 场景二：尚未安装 DevEco CLI

### 1. 检查 Node.js 和 npm

```bash
node --version
npm --version
```

安装前先读该 npm 包的 `engines.node`。Node 缺失或版本过低时停止，不静默改动系统级 Node 环境。

### 2. 检查 DevEco Studio

CLI 可以独立安装，但构建、运行、设备和模拟器能力依赖 DevEco Studio：

- Windows 常见安装路径：`C:\Program Files\Huawei\DevEco Studio`。
- macOS 应位于 `~/Applications` 或 `/Applications`。
- 仓颉鸿蒙编译还需要仓颉鸿蒙开发插件和仓颉工具链。

DevEco Studio 缺失时允许完成 CLI 安装，但最终标记为“CLI 已安装，协同未完全就绪”。

### 3. 请求安装授权

明确告知用户将进行联网的 npm 全局安装。取得授权后执行：

```bash
npm install -g @deveco/deveco-cli@latest
```

安装后执行：

```bash
devecocli --version
devecocli --help
```

安装成功但命令不可见时进入 PATH 修复，不重复安装。

### 4. 停止 Skill 注入

不要继续执行：

```text
devecocli init
devecocli init --skill ...
devecocli skills add ...
```

当前 Agent 已有仓颉鸿蒙 Skills，可以直接把 `devecocli` 当作外部命令使用。

## 可选 MCP 配置

DevEco MCP 不是协同的必选条件，主要提供 ArkTS/C++ 语法检查，不验证仓颉 `.cj`。

仅在用户明确要求并授权写入 Agent 配置后执行。优先项目级：

```bash
cd <仓颉鸿蒙项目根目录>
devecocli init --mcp --agent <agent-name> --project .
```

常见 Agent 参数：

| Agent | 参数 |
|-------|------|
| Claude Code | `claude-code` |
| Codex | `codex` |
| Cursor | `cursor` |
| OpenCode | `opencode` |
| Trae | `trae-cn` |

只有用户要求跨项目使用时才配置全局 MCP：

```bash
devecocli init --mcp --agent <agent-name>
```

配置后重启或刷新 Agent，并执行一次真实 MCP 调用。

## 就绪检查

### A. CLI 层

```bash
devecocli --version
devecocli --help
```

通过条件：版本可读取，帮助包含当前任务需要的命令。

### B. 核心命令面

```bash
devecocli run --help
devecocli device --help
devecocli emulator --help
devecocli log --help
devecocli ui --help
```

这些是 Cangjie Skills 的设备与诊断协同命令；`run --help` 必须包含 `--skip-build`。`build` 不属于仓颉协同命令，`docs`、`skills` 和 `init` 是可选能力。

### C. 仓颉工具链层

```bash
cjpm --version
cjc --version
```

此层失败不代表 CLI 安装失败，但代表仓颉鸿蒙开发闭环未就绪。

### D. 项目层

在包含 `AppScope`、`entry`、`build-profile.json5` 和 `entry/cjpm.toml` 的项目根目录执行：

```bash
devecocli run --help
```

确认 `run --help` 包含 `--skip-build`。真实构建始终由 `cangjie-hmos-build/build.py` 执行并保留 `SyncCangjieResource`；禁止调用 `devecocli build`，普通 `devecocli run` 也不得隐式触发 CLI 构建。

### E. 设备层

仅在运行任务需要时执行：

```bash
devecocli device list --format json
devecocli emulator list --format json
```

`device list` 成功但输出空数组时记录“没有 HDC 活动目标”；`emulator list` 成功但输出空数组时记录“当前执行上下文没有发现本地模拟器实例”。都不要判定为 CLI 安装失败。

许可接受、镜像下载、模拟器创建和长时间启动需要用户单独确认。

## 故障处理

| 现象 | 处理 |
|------|------|
| `devecocli` 找不到 | 用 npm 包状态和全局 prefix 区分未安装与 PATH 异常 |
| CLI 报 Node 错误 | 核对包的 `engines.node` |
| npm 全局安装权限失败 | 修复 npm prefix 或使用 Node 版本管理器，不默认 sudo |
| 找不到 DevEco Studio | 安装/升级 Studio，或按当前 CLI 帮助指定路径 |
| `device list` 为空 | 连接真机或启动模拟器 |
| `emulator list` 为空但 HDC 已连接模拟器 | 两者数据源不同；继续按 HDC 序列号诊断，不修改用户 Emulator 配置 |
| 许可协议阻塞 | 用户在交互终端执行 `devecocli emulator license accept` |
| 镜像下载耗时 | 交给用户终端执行，不循环重试 |
| 构建缺少仓颉资源同步 | 返回 `cangjie-hmos-build`，恢复 `SyncCangjieResource` |
| MCP 配置存在但不可调用 | 重启 Agent、核对项目路径并真实调用 |
| `extension` 命令不存在 | 报告版本不支持；不用 `skills remove` 代替 |

## 状态回报

只回报当前 CLI 路径与版本、任务所需命令是否可用、实际发生的环境变更，以及下一步移交的领域 Skill。不要附带与当前任务无关的检查结果。
