# cjtop

`cjtop` 是一个使用仓颉裸 SDK 实现的 Linux 进程监视工具。它直接读取 `/proc`，持续显示系统 CPU、内存和任务摘要，以及进程的状态、CPU、内存和命令。

它用于检验仓颉 CLI 工程实践在真实系统观测场景中的可行性。

## 已验证环境

- Ubuntu 26.04 LTS，WSL2，x86_64；
- Cangjie Compiler/cjpm 1.0.5，cjnative；
- target `x86_64-unknown-linux-gnu`；
- 不使用 stdx、仓颉线程或并发扫描。

当前只把上述环境标记为实际验证。该工具依赖 Linux procfs，不能在 Windows 或 macOS 原生运行；其他 Linux 发行版和裸机环境尚未完成交付验证。

> 构建前按安装位置加载仓颉 1.0.5 SDK，例如 `source /path/to/cangjie/envsetup.sh`，并用 `cjc -v` 核对编译器版本和目标。

## 构建和运行

```bash
source ~/.local/cangjie/1.0.5/envsetup.sh
cd cjtop
cjpm build
./target/release/bin/main
```

默认每秒刷新一次，并向 stdout 写入 ANSI `ESC[H`、`ESC[2J` 来回到左上角并清屏。按 Ctrl+C 可请求终止；本项目尚未实现或承诺自定义信号处理和固定的信号退出码。

用于脚本、重定向或保留历史快照时，应显式选择有限次数和无清屏模式：

```bash
./target/release/bin/main --iterations 1 --batch
./target/release/bin/main --iterations 3 --interval-ms 500 --limit 10 --sort memory --no-clear
./target/release/bin/main --iterations 1 --batch --show-cmdline
```

| 选项 | 含义 |
|---|---|
| `--iterations N` | 输出 N 次后退出，范围 1～100；未指定时持续运行 |
| `--interval-ms N` | 两次样本间隔，默认 1000 ms，范围 100～60000 |
| `--limit N` | 每次最多显示的进程数，默认 20，范围 1～1000 |
| `--sort FIELD` | `cpu`、`memory` 或 `pid`，默认 `cpu` |
| `--show-cmdline` | 尝试显示 `/proc/<pid>/cmdline` 的完整 argv，而不是短命令名 |
| `--batch` | 不输出 ANSI 清屏序列，连续追加快照 |
| `--no-clear` | 与 `--batch` 相同 |
| `--help` | 显示帮助并退出 |
| `--version` | 显示 `cjtop 0.2.0` 并退出 |

典型 batch 输出：

```text
%Cpu(s): 0.33 us, 0.33 sy, 99.34 id
MiB Mem : 15871.02 total, 14569.60 free, 774.82 used, 729.23 buff/cache, 15096.20 avail
Tasks: 26 total, 1 running, 25 sleeping, 0 stopped, 0 zombie, 0 other
PID S CPU% MEM% RSS_KiB COMMAND
368 R 0.34 0.07 10816 main
1 S 0.00 0.09 15120 systemd
```

## 字段含义

- system CPU 的 `us` 包含 user+nice，`sy` 包含 system+irq+softirq，`id` 包含 idle+iowait；三项之外的 steal 等时间不会伪装进这三项。
- `used = MemTotal - MemAvailable`；`buff/cache = Buffers + Cached + SReclaimable`，数值来自 `/proc/meminfo`。
- Tasks 将 `R` 计为 running，`S/D/I` 计为 sleeping，`T/t` 计为 stopped，`Z` 计为 zombie，其余状态计入 other。
- Tasks 统计当前成功读取 state 的进程，不是线程总数；无法读取 stat 的 PID 会进入 stderr 的 skipped 汇总。
- 进程 `CPU%` 是进程时钟增量占整台机器总 CPU 时钟增量的百分比，不是 GNU `top` 的按单核口径。
- `%MEM = VmRSS / MemTotal * 100`。僵尸或瞬时进程没有 `VmRSS` 时显示 `-`，但仍参与 Tasks 统计。
- 默认 `COMMAND` 来自 `/proc/<pid>/stat` 的 `comm`。`--show-cmdline` 将 cmdline 中的 NUL 分隔符显示为空格；文件为空、不可读或不是有效 UTF-8 时回退到 `comm`。

`--show-cmdline` 可能显示访问令牌、密码或其他作为参数传递的秘密，只应在输出接收方可信时使用。换行、制表符和常见终端控制字符会显示为 `?`，避免命令参数注入 ANSI 控制序列或破坏一进程一行。

## 输出与退出码

- 正常画面、help 和 version 写 stdout；参数错误、根级 procfs 错误和跳过进程汇总写 stderr。
- `0`：请求的有限快照完成，或 help/version 正常返回。
- `1`：无法读取或解析 `/proc/stat`、`/proc/meminfo` 等根级数据。
- `2`：参数错误。

进程可能在枚举和读取之间退出，也可能受 hidepid 或权限限制。单 PID 失败会被跳过并在 stderr 汇总，监视继续；PID 加 `starttime` 用于识别 PID 复用。输出面向人阅读，不承诺稳定的机器格式。

## 测试

```bash
cjpm test
bash tests/smoke.sh
```

当前结果：11/11 单元测试、18 项进程级 smoke 检查全部通过。smoke 覆盖真实 `/proc` 摘要、参数错误、排序、有限 batch、ANSI 帧、默认持续刷新、cmdline、受控 CPU 负载和短进程 churn。`timeout`、`yes` 和 POSIX shell 只用于测试，不是运行依赖。

## 明确不实现和已知限制

- 不实现复杂 TUI、键盘交互、kill/renice、线程视图、“仓颉线程”或外部 `ps/top`。
- 不自动检测 stdout 是否为终端；重定向时由调用者选择 `--batch`/`--no-clear`。
- 不显示 TIME：`/proc/<pid>/schedstat` 实测只覆盖 leader task，多线程进程会被低估；裸 SDK 下尚未验证获取 `_SC_CLK_TCK` 的公共 API，不能可靠换算 stat 的进程 ticks。
- cmdline 受 hidepid、权限及进程自行改写 argv 的影响，不保证等于进程最初启动参数。
- 容器中可见范围取决于 PID namespace 和 `/proc` 挂载。
- 尚未验证自定义 Ctrl+C 行为、broken pipe、裸机 Linux 和其他发行版。
- 构建物动态依赖仓颉运行时和系统库，不能仅复制 ELF 就宣称无依赖运行。

## 下一版规划

0.2.0 已能读 /proc 显示系统摘要（CPU/内存/Tasks）和进程表、持续刷新。下版继续补：

- load average、swap、每核 CPU、%Cpu 分项细化
- PR/NI、VIRT、SHR、nTH、nFLT、更多排序字段、`-p` PID 过滤

需先验证裸 SDK API 再做：USER（getpwuid）、TTY 设备名、`_SC_CLK_TCK`、信号/SIGWINCH。

TIME 调查过暂不做：`/proc/<pid>/schedstat` 只覆盖 leader task，多线程低估（见 `probes/verify-schedstat.sh`），等 `_SC_CLK_TCK` 或逐 task 合计验证后再说。

TUI、键盘交互、颜色、... 不在计划内。

完整契约见 [DESIGN.md](DESIGN.md)，环境与 API 证据见 [docs/ENVIRONMENT.md](docs/ENVIRONMENT.md) 和 [docs/API_VERIFICATION.md](docs/API_VERIFICATION.md)，实际测试见 [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md)。