# SDK 选择与环境配置

## 默认使用 PATH

直接调用当前环境中的工具。无需查找安装目录或校验工具路径；有项目版本/平台约束时核对版本和目标支持。

Bash（Linux/macOS，或已配置 SDK 的兼容环境）：

```bash
cjc --version && cjpm --version
```

PowerShell：

```powershell
cjc --version
if (-not $? -or $LASTEXITCODE -ne 0) { throw 'cjc 无法启动' }
cjpm --version
if (-not $? -or $LASTEXITCODE -ne 0) { throw 'cjpm 无法启动' }
```

检查退出状态，两个命令均成功后再初始化。版本号不要求字面相同；实际编译和运行用于进一步验证工具链可用性。普通 `cjpm` 命令在各平台相同，shell 的命令串联、路径引用和可执行文件后缀按宿主调整。

## 工具缺失或需要安装、切换时

仅在命令不可用、环境报错或用户明确要求时配置 SDK。

- 通用仓颉 SDK：从 [官方发布渠道](https://cangjie-lang.cn/download/) 按项目要求、宿主 OS/架构和目标支持选择发行包。无版本要求的新安装选官方稳定版；按发行说明安装依赖，若提供哈希/签名则验证。
- HarmonyOS SDK：按工程的 DevEco/HarmonyOS 版本选择配套 SDK，不根据应用 SDK 标签猜测编译器版本。
- 安装时使用独立目录并保留已有 SDK。使用官方页面给出的下载地址，不猜测 URL。

优先加载发行包为当前 shell 提供的环境脚本；它可能同时配置 PATH 和运行库。以下路径为占位符，替换为本次安装或用户指定的 SDK 目录，并确认发行包提供相应脚本。

Bash：

```bash
source "/path/to/cangjie/envsetup.sh" && cjc --version && cjpm --version
```

PowerShell：

```powershell
. '/path/to/cangjie/envsetup.ps1'
if (-not $?) { throw 'SDK 环境加载失败' }
cjc --version
if (-not $? -or $LASTEXITCODE -ne 0) { throw 'cjc 无法启动' }
cjpm --version
if (-not $? -or $LASTEXITCODE -ne 0) { throw 'cjpm 无法启动' }
```

脚本或版本检查失败时停止后续步骤，按该 SDK 的安装说明处理。Windows 发行包若只提供 `.bat`，在 CMD 中用 `call` 加载并在同一会话构建；不要假定子进程能修改父进程环境。脚本不可用时按该发行包说明合并 PATH 和运行库配置，不硬编码某一版本的目录布局。

环境加载、初始化和构建应在同一个 shell 会话中进行。Linux/macOS 的运行库加载方式与 Windows 不同，按目标 SDK 文档配置；产物只能在兼容的系统与架构上运行。

## 持久配置

仅在用户要求时修改实际使用的 shell 启动配置或用户环境变量，保留原有内容。Bash/Zsh、PowerShell 和 Windows 环境变量分别按对应 shell/平台配置。重新打开终端宿主后验证版本、构建和运行；从已配置会话启动的子 shell 会继承环境，不能证明持久配置已生效。
