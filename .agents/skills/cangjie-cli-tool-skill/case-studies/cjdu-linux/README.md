# cjdu（Linux/WSL）

`cjdu` 使用仓颉裸 SDK 同步统计一个文件或目录中普通文件的表观大小。这个目录是现有 Windows `cjdu` 的独立 Linux/WSL 交付版本，命令、统计语义、stdout/stderr 和退出码保持一致。

它不是 GNU `du` 的兼容实现：不统计 allocated blocks，不提供 GNU `du` 的完整参数集。

## 已验证环境

- Ubuntu 26.04 LTS，WSL2，Linux 6.6.114.1；
- Cangjie Compiler/cjpm 1.0.5，target `x86_64-unknown-linux-gnu`；
- glibc 2.43、GCC 15.2；
- 仅使用仓颉标准库，不使用 stdx、仓颉线程或外部 `du`。

当前只把上述组合标记为交付验证。其他 Linux 发行版、裸机和容器需要重新运行测试。

> 构建前按安装位置加载仓颉 1.0.5 SDK，例如 `source /path/to/cangjie/envsetup.sh`，并用 `cjc -v` 核对编译器版本和目标。

## 构建与运行

```bash
source ~/.local/cangjie/1.0.5/envsetup.sh
cd cjdu-linux
cjpm build -o cjdu
./target/release/bin/cjdu --version
./target/release/bin/cjdu README.md
./target/release/bin/cjdu -h src
```

命令接口：

```text
cjdu [OPTIONS] [PATH]
```

| 参数 | 含义 |
|---|---|
| `PATH` | 一个文件或目录，省略时使用 `.` |
| `-h`, `--human-readable` | 以 1024 进制显示 B/KiB/MiB/GiB/TiB/PiB |
| `--help` | 显示帮助 |
| `--version` | 显示 `cjdu 0.1.0` |
| `--` | 结束选项解析，使 `-name` 可作为路径 |

正常 stdout 只有一行：

```text
<SIZE><TAB><输入路径>
```

- 只累计普通文件从文件头到文件尾的 logical/apparent bytes；目录条目自身不计入。
- 隐藏文件正常统计；符号链接不跟随并计为 0；硬链接按路径重复计数。
- 根路径失败时不输出大小。子项失败时输出成功部分总和，stderr 报告失败，退出 1。

| 退出码 | 含义 |
|---:|---|
| `0` | 完整成功，或正常显示 help/version |
| `1` | 根路径失败、扫描不完整、不支持的对象或大小溢出 |
| `2` | 参数错误 |

## 测试

```bash
cjpm test
bash probes/fs-behavior.sh
bash tests/smoke.sh
bash tests/stress.sh
bash tests/clean-build.sh
bash tests/runtime-prerequisite.sh
```

Windows/Linux 共同契约比对从 Windows PowerShell 执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\contract-parity.ps1 -LinuxEnvScript /path/to/cangjie/envsetup.sh
```

先在 Windows 版 `cjdu` 和 WSL 下的 `cjdu-linux` 目录分别执行 `cjpm build -o cjdu`。脚本从 `CANGJIE_HOME` 读取 Windows SDK，也可通过 `-WindowsSdk` 指定。WSL 发行版可用 `-Distro` 指定。

历史验证结果包括5/5 仓颉单元测试、12 项 Linux 文件系统探针、28 项 Linux smoke、80 层/5000 文件压力测试、干净源码构建、运行时失败路径和 10 项 Windows/Linux 契约比对全部通过。

## 平台差异与限制

- Linux 直接 Unicode argv 和 Unicode 文件名已通过；Windows 1.0.5 已记录的直接非 ASCII argv 缺陷不复制到 Linux。
- Linux 文件/目录符号链接均已实际验证为不跟随；Windows 版使用其已验证的平台行为。
- FIFO 和 Unix socket 是不支持的根对象，stderr 报错且退出 1。
- 权限测试以非 root 用户在 `/tmp` 中完成；root 运行会改变权限测试结果。
- 同步递归已验证到 80 层，不代表任意深度保证。
- 分发物动态依赖仓颉运行时和系统库，不是静态或无依赖单文件。

用户契约见 [DESIGN.md](DESIGN.md)，API 与平台证据见 [docs/API_VERIFICATION.md](docs/API_VERIFICATION.md)，完整结果见 [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md)。
