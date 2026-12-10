# 版本与验证范围

本文件记录本项目实际使用的仓颉工具链、平台和已执行测试。它只说明“在哪个环境中验证过什么”，不把一个平台的结果推广到其他版本或操作系统。

## Windows 最小示例记录（2026-08-06）

2026-08-06 在本机重新读取到以下信息：

| 项目 | 记录值 | 说明 |
|---|---|---|
| 仓颉编译器 | `1.0.5 (cjnative)` | 来自 `cjc -v` |
| cjpm | `1.0.5` | 来自 `cjpm --version` |
| 编译目标 | `x86_64-w64-mingw32` | 来自 `cjc -v` |
| 主机系统 | `Microsoft Windows 10.0.26200`，x64 | 只记录系统实际返回值，不据此推断其他 Windows 版本 |
| 标准库 | 随仓颉 1.0.5 SDK 提供 | 不脱离 SDK 单独推断版本 |
| stdx | 未使用 | 两个最小示例均不依赖 stdx |

stdx 是仓颉扩展库。使用它时，需要同时记录 stdx 的发布版本或提交，以及与之配合的仓颉 SDK；只引用 stdx 主线文档不能证明当前项目可以构建。

### 已执行的示例验证

2026-08-06，交付目录中的两个最小示例在上述编译目标中重新执行了以下检查：

#### hello-cli

- `cjpm build` 成功；
- `cjpm run` 成功；
- 进程退出 0，stdout 输出预期文字，stderr 为空；
- 输出为 `hello from a verified Cangjie CLI example`。

#### argopt-cli

- `cjpm build` 成功；
- `--output result.txt input.txt` 返回 0，stdout 显示一个选项和操作数 `input.txt`，stderr 为空；
- `-- -x` 返回 0，stdout 将 `-x` 显示为操作数，stderr 为空；
- `-x` 返回 2，参数错误写入 stderr，stdout 为空；
- `--output` 返回 2，缺少值的错误写入 stderr，stdout 为空。

构建和运行后生成的 `target/` 目录不属于交付源码，检查完成后已移除。示例的使用命令见[示例说明](../examples/README.md)。

这些测试只证明示例及对应行为，不证明完整 CLI 骨架、全部标准库能力或所有 Windows 环境已经验证。

## Linux 案例记录（2026-08-13～2026-08-17）

本节于 2026-09-03 汇入已有案例证据；上述 Windows 记录继续保留。以下版本值是历史环境报告的摘要，报告未保留 `cjc -v`、`cjpm --version` 的逐字输出。本节的 WSL2 数值保留为对应环境的历史证据。

| 项目 | 案例记录值 | 核对方式或边界 |
|---|---|---|
| 仓颉编译器 | `1.0.5 (cjnative)` | 复验时执行 `cjc -v` |
| cjpm | `1.0.5` | 复验时执行 `cjpm --version` |
| 编译目标 | `x86_64-unknown-linux-gnu` | 复验时核对 `cjc -v` 的 target |
| 主机系统 | Ubuntu 26.04 LTS，WSL2 | 内核 `6.6.114.1-microsoft-standard-WSL2` |
| 处理器架构 | `x86_64` | 不涵盖其他架构 |
| 系统库与工具链 | glibc 2.43、GCC 15.2 | 不据此承诺其他发行版可运行 |
| 标准库 / stdx | 随 1.0.5 SDK 提供 / 未使用 stdx | 不构成 HTTP、JSON 等扩展库的运行证据 |
| 文件系统与权限 | cjdu-linux 使用 WSL Linux `/tmp`、非 root 用户 | 不用 Windows DrvFS 或 root 运行结果替代权限测试 |

### cjtop（验证日期 2026-08-13）

环境、具体 API 和测试结果分别见 [ENVIRONMENT.md](../../case-studies/cjtop/docs/ENVIRONMENT.md)、[API_VERIFICATION.md](../../case-studies/cjtop/docs/API_VERIFICATION.md)、[VERIFICATION_REPORT.md](../../case-studies/cjtop/docs/VERIFICATION_REPORT.md)。在案例目录执行的命令：

```bash
cjpm build
cjpm test
bash tests/smoke.sh
```

构建成功，单元测试 11/11、进程级 smoke 18 项通过，覆盖 `/proc` 文本解析、PID 枚举和复用、缺失 proc 根、真实非零 CPU 采样、stdout 刷新以及 stdout/stderr/退出码。独立文件读取与枚举探针的命令为在 `probes/proc-api/` 执行 `cjpm build`、`./target/release/bin/main`。

未覆盖：裸机 Linux、其他发行版、容器 hidepid、长时间稳定性、终端尺寸适配、自定义 Ctrl+C/信号退出映射、POSIX broken pipe、最小运行时打包和干净机器安装。leader schedstat 不满足进程 TIME 语义，已撤回该方案，不能因探针能运行而将其作为正确实现。

### cjdu-linux（API 验证日期 2026-08-14；交付验证日期 2026-08-17）

证据见 [ENVIRONMENT.md](../../case-studies/cjdu-linux/docs/ENVIRONMENT.md)、[API_VERIFICATION.md](../../case-studies/cjdu-linux/docs/API_VERIFICATION.md)、[VERIFICATION_REPORT.md](../../case-studies/cjdu-linux/docs/VERIFICATION_REPORT.md)。在案例目录执行的命令：

```bash
cjpm build -o cjdu
cjpm test
bash probes/fs-behavior.sh
bash tests/smoke.sh
bash tests/stress.sh
bash tests/clean-build.sh
bash tests/runtime-prerequisite.sh
```

构建成功，单元测试 5/5、文件系统探针 12 项、进程级 smoke 28 项通过；80 层目录、5000 文件和干净源码 build/test/version 检查通过。权限拒绝、局部失败、TOCTOU、普通/稀疏文件、符号/硬链接、FIFO/socket 均有实际结果。清除 `LD_LIBRARY_PATH`、`CANGJIE_HOME` 后因缺仓颉运行时退出 127，证明当前产物仍有运行时依赖。

报告另记录 Windows/Linux 可移植契约 10/10 一致；对应 [contract-parity.ps1](../../case-studies/cjdu-linux/tests/contract-parity.ps1) 在 Windows PowerShell 中以 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\contract-parity.ps1 -LinuxEnvScript /path/to/cangjie/envsetup.sh` 调用。先加载 Windows SDK，在 Windows 版 `cjdu` 和 WSL 下的 `cjdu-linux` 目录分别执行 `cjpm build -o cjdu`。这是独立的跨平台契约检查，不能算作纯 Linux 环境可执行的测试。

未覆盖：裸机 Linux、其他发行版、容器、超过 80 层的递归边界、极大目录性能、POSIX broken pipe 和脱离 SDK 的最小运行时打包。运行时前提检查默认使用源码构建产物。验证正式发布包时，可另行传入实际发行文件。

## Linux x86_64 复验（2026-11-24）

使用 Cangjie SDK 与 cjpm 1.0.5，目标为 `x86_64-unknown-linux-gnu`。

- `hello-cli` 和 `argopt-cli` 均构建成功。直接运行构建产物，验证正常参数、`--`、未知选项和缺值对应的 stdout、stderr 和退出码。
- `cjdu-linux` 运行 `cjpm test` 和 `bash tests/smoke.sh`，5 个单元测试与 28 个冒烟检查通过。压力测试、干净源码构建和运行时依赖检查也通过。
- `cjtop` 运行 `cjpm test` 和 `bash tests/smoke.sh`，11 个单元测试与 18 个冒烟检查通过。

Windows 和 Windows/WSL 跨平台对照保留各自的历史结果。

## 当前可以怎样描述支持范围

| 范围 | 当前状态 | 可以声称什么 |
|---|---|---|
| 仓颉/cjpm 1.0.5，`x86_64-w64-mingw32` | 已运行最小示例 | 两个示例在该环境通过已列测试 |
| 其他 Windows 版本和架构 | 未单独测试 | 不能据当前结果承诺完全兼容 |
| Linux：仓颉/cjpm 1.0.5，`x86_64-unknown-linux-gnu`，Ubuntu 26.04 WSL2 | cjtop、cjdu-linux 已构建并运行 | 仅承诺上述案例在记录环境通过所列测试；其他发行版、裸机、容器和未覆盖行为仍待验证 |
| macOS | 未测试 | 只能讨论一般工程要求，不能标记已运行 |
| 仓颉 1.0.0、1.0.1 等其他版本 | 仅引用部分官方文档 | 可以说明文档中存在的能力，不能冒充 1.0.5 编译结果 |

“编译目标”也不等同于完整平台支持。文件系统、管道、信号、TLS、外部进程和安装行为仍需要各自的进程级或系统测试。

## 不能从当前结果推出的结论

当前记录不能证明：

- 示例可以在所有仓颉版本中直接构建；
- 已验证的 WSL2 案例能代表其他 Linux 环境，或 Windows、Linux、macOS 具有相同的路径、信号和进程行为；
- stdx 主线中的 HTTP 类型可与仓颉 1.0.5 直接组合；
- 单个可执行文件没有运行时或系统库依赖；
- 未编译的示意目录和伪代码可以作为项目模板；
- 官方其他版本文档中的准确签名在 1.0.5 保持不变。

涉及这些内容时，应在正文中写明版本限制，或者标记为尚未验证。

## 增加新版本或平台时怎样记录

验证新的仓颉版本、stdx 版本或操作系统时，应新增一条记录，不覆盖旧结果。至少保存：

- `cjc -v` 和 `cjpm --version` 输出；
- stdx 发布版本、tag 或提交；
- 主机系统、处理器架构和编译目标；
- 构建命令；
- 运行和测试命令；
- 成功、失败及未覆盖的场景；
- 验证日期。

随后重新检查：

- `hello-cli` 和 `argopt-cli`；
- 参数、stdout、stderr 和退出码；
- 文件、网络、外部进程和仓颉线程的目标平台行为；
- 安装、动态依赖和核心工作流程；
- 文档中引用的具体 API 签名。

只有完成对应测试后，才能把范围从“官方资料可查”或“尚未验证”更新为“已构建”或“已运行”。

## 版本资料怎样使用

- 目标版本的官方文档、随 SDK 提供的接口和官方源码优先。
- 官方主线用于发现能力，但引用时要固定提交，不能直接成为发布承诺。
- 其他仓颉版本的文档只能支持对应版本的说明。
- 其他语言的源码只能帮助理解工程问题，不能证明仓颉包名和函数签名。
- 社区 README 和列表只用于寻找线索。

具体 API 的运行证据保存在各案例的 API 与验证报告中，入口见本文件对应的平台记录；官方页面和核验日期见[资料来源](sources.md)。
