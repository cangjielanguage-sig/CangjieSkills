# cjdu

`cjdu` 是一个使用仓颉裸 SDK 编写的文件大小统计工具。它同步扫描一个文件或目录，输出其中普通文件的**表观大小**总和，用来验证仓颉 CLI 在参数解析、文件系统、错误处理、测试和交付方面的实际工程做法。

它不是 GNU `du` 的兼容实现：不统计文件系统分配块，也不提供 GNU `du` 的完整参数集。

## 环境前提（验证前必读）

- **SDK 版本**：Cangjie Compiler / cjpm **1.0.5**。`cjc --version` 应显示 `1.0.5 (cjnative)`、`cjpm --version` 应显示 `1.0.5`。
- **SDK 配置**：加载本机仓颉 1.0.5 SDK，使 `CANGJIE_HOME` 指向实际安装目录，并用 `cjc -v` 和 `cjpm --version` 核对版本。
- **平台**：Windows x64（`x86_64-w64-mingw32`）。Linux / macOS 未验证，不在本次支持声明内。
- **运行时依赖**：`dist\bin\cjdu.exe` 动态依赖 `libcangjie-runtime.dll` 和 `libboundscheck.dll`，须让 SDK 的 `runtime\lib\windows_x86_64_cjnative` 位于 `PATH`。移除后实测以 `0xC0000135`（STATUS_DLL_NOT_FOUND）退出，程序入口不会执行。"裸 SDK 开发"不等于"无运行时依赖的单文件"。

### 从源码构建并验证

```powershell
cd <解压后的 cjdu 目录>
cjc --version                               # 确认 1.0.5
cjpm build -o cjdu                          # 构建 → target\release\bin\cjdu.exe
cjpm test                                   # 5 个仓颉单元测试，预期 5/5
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1    # 44 项进程级契约
powershell -NoProfile -ExecutionPolicy Bypass -File .\manual-check.ps1 -NonInteractive   # 26 项手动检查
.\target\release\bin\cjdu.exe --version     # cjdu 0.1.0
```

### 直接用预构建产物（仍需 SDK 运行时在 PATH）

```powershell
.\dist\bin\cjdu.exe --version
.\dist\bin\cjdu.exe -h .\src
.\dist\bin\cjdu.exe .\src\main.cj
```

完整证据见 [`docs/VERIFICATION_REPORT.md`](docs/VERIFICATION_REPORT.md)；从开发中得到的最佳实践回写见 [`docs/BEST_PRACTICES_FEEDBACK.md`](docs/BEST_PRACTICES_FEEDBACK.md)。

## 已验证环境

| 项目 | 当前交付状态 |
|---|---|
| Cangjie Compiler | `1.0.5 (cjnative)` |
| cjpm | `1.0.5` |
| 开发与测试平台 | Windows x64，`x86_64-w64-mingw32` |
| 依赖 | 仅仓颉标准库：`std.argopt`、`std.fs`、`std.collection`、`std.unittest` |
| stdx | 未使用 |
| Linux / macOS | 尚未运行验证，不在本次支持声明内 |

## 快速开始

先加载仓颉 1.0.5 环境，然后执行：

```powershell
cd cjdu
cjpm build -o cjdu
.\target\release\bin\cjdu.exe --help
.\target\release\bin\cjdu.exe -h .
```

`cjpm build` 默认生成 `main.exe`；这里显式使用 `-o cjdu`，使产物名称与工具名称一致。

## 命令

```text
cjdu [OPTIONS] [PATH]
```

| 参数 | 含义 |
|---|---|
| `PATH` | 一个文件或目录；省略时使用当前目录 `.` |
| `-h`, `--human-readable` | 使用 1024 进制的 `B/KiB/MiB/GiB/TiB/PiB` 显示大小 |
| `--help` | 显示帮助 |
| `--version` | 显示 `cjdu 0.1.0` |
| `--` | 结束选项解析，使后续以 `-` 开头的内容可作为路径 |

示例：

```powershell
# 单个文件，输出字节数
.\target\release\bin\cjdu.exe .\README.md

# 递归统计目录并显示易读单位
.\target\release\bin\cjdu.exe --human-readable .\src

# 统计名为 -input 的路径
.\target\release\bin\cjdu.exe -- -input
```

## 结果和失败语义

正常 stdout 只有一行：

```text
<SIZE><TAB><输入路径>
```

- `SIZE` 是成功测量的普通文件从文件头到文件尾的逻辑字节数之和。
- 目录条目自身不计入；隐藏文件会被统计。
- 符号链接不跟随并计为 0；硬链接不去重。
- 正常结果、help 和 version 写 stdout；错误与扫描警告写 stderr。
- 如果根路径无法检查，不输出大小。
- 如果部分子项失败，stdout 仍输出成功部分的总和，stderr 明确说明结果不完整，退出码为 1。调用方不能忽略退出码。

| 退出码 | 含义 |
|---:|---|
| `0` | 完整扫描成功，或正常显示 help/version |
| `1` | 根路径失败、扫描不完整、不支持的对象或大小溢出 |
| `2` | 未知选项、参数冲突、空参数或路径超过一个 |

## 测试

仓颉单元测试：

```powershell
cjpm test
```

Windows 进程级测试会重新构建 `cjdu.exe`，创建临时文件树，并验证 stdout、stderr 和退出码：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1
```

发布前可另外执行压力检查和运行时前提检查：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\stress.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\runtime-prerequisite.ps1
```

2026-08-11 的本机结果：

- `cjpm build -o cjdu`：成功；
- `cjpm test`：5/5 通过；
- `tests/smoke.ps1`：44 项通过、0 项失败、2 项按已知平台或权限限制跳过；
- `tests/stress.ps1`：80 层目录和 5000 个文件均得到准确合计；
- `tests/runtime-prerequisite.ps1`：移除 SDK 运行时路径后复现 `0xC0000135`。

测试覆盖普通文件、默认路径、空目录、40 层目录、隐藏文件、中文子文件名、硬链接计数、Windows 目录联接、缺失路径、受限目录的部分成功、help、version、易读单位、空格路径、`--`、未知选项、多路径和重复执行稳定性。

## 已知限制

- 当前只声明 Windows x64 + Cangjie 1.0.5 已验证。
- Windows 1.0.5 把非 ASCII 路径**直接作为 argv** 传入时，会在进入 `main` 前触发 `Invalid unicode scalar value`。从 ASCII 父目录递归枚举并统计中文子文件名已经通过。工具没有用 FFI 绕过该 SDK/运行时限制。
- Windows 目录联接已验证为 `isSymbolicLink=true` 并被跳过；普通文件符号链接在普通权限和本次权限提升尝试下均无法创建，因此仍待具备相应权限的 Windows 或 Linux 环境验证。
- 不统计 allocated blocks，不做硬链接去重。
- 采用同步递归；已验证 80 层目录，但该结果只是当前环境的已测下限，不代表极端深度的上限。
- 扫描时文件系统仍可能变化；“枚举后删除”已由探针和单元测试复现，子项消失按局部失败处理，不尝试制造一致性快照。
- 不支持多路径、逐目录输出、深度限制、配置文件或并发扫描。

## 分发

生成本地安装目录：

```powershell
cjpm install --path . --root .\dist --name cjdu
```

产物位于 `dist\bin\cjdu.exe`。该可执行文件动态依赖仓颉 1.0.5 的 `libcangjie-runtime.dll` 和 `libboundscheck.dll`；使用前必须加载兼容 SDK 的环境。移除 SDK 运行时路径后，Windows 加载器实测以 `0xC0000135` 退出且程序入口没有执行。当前交付不声称它是脱离仓颉运行时的单文件便携程序。

## 项目结构

```text
cjdu/
├── cjpm.toml
├── README.md
├── DESIGN.md
├── src/
│   ├── main.cj
│   ├── cli.cj
│   ├── scanner.cj
│   └── cli_test.cj
├── tests/
│   ├── smoke.ps1
│   ├── stress.ps1
│   └── runtime-prerequisite.ps1
├── docs/
│   ├── ENVIRONMENT.md
│   ├── API_VERIFICATION.md
│   ├── DEVELOPMENT_NOTES.md
│   ├── BEST_PRACTICES_FEEDBACK.md
│   └── VERIFICATION_REPORT.md
├── probes/
│   ├── fs-api/
│   ├── toctou/
│   └── broken-pipe/
└── dist/
    └── bin/cjdu.exe
```

- [`DESIGN.md`](DESIGN.md) 固定 MVP 和用户可见契约。
- [`docs/API_VERIFICATION.md`](docs/API_VERIFICATION.md) 保存官方来源、最小探针和失败实验。
- [`docs/DEVELOPMENT_NOTES.md`](docs/DEVELOPMENT_NOTES.md) 保存可回写最佳实践的工程观察。
- [`docs/BEST_PRACTICES_FEEDBACK.md`](docs/BEST_PRACTICES_FEEDBACK.md) 把已验证观察整理为总纲/skill 的候选补充。
- `probes/` 是 API 证据，不是产品代码。
