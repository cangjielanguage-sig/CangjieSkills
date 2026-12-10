# cjtop 0.2.0 设计

## 目标与边界

`cjtop` 使用仓颉裸 SDK 直接读取 Linux `/proc`，持续显示系统和进程摘要。它是对工程实践的可运行验证，不复刻 GNU `top` 的全部口径和交互。

本版明确不实现复杂 TUI、键盘交互、并发扫描等。当前支持范围是已验证的 Ubuntu 26.04 WSL2；其他 Linux 环境需要重新构建和测试。

## 用户接口

```text
cjtop [OPTIONS]

  --iterations N       输出 N 次后退出；未指定时持续运行
  --interval-ms N      采样间隔，默认 1000，范围 100..60000
  --limit N            进程行上限，默认 20，范围 1..1000
  --sort FIELD         cpu、memory 或 pid，默认 cpu
  --show-cmdline       显示 cmdline，失败时回退短命令名
  --batch/--no-clear   追加画面，不发送 ANSI 清屏序列
  --help
  --version
```

CPU 使用率需要两个样本。程序先读取基线，等待一个间隔，再输出第一帧；以后每个间隔输出一帧。默认模式在每帧前输出 `ESC[H ESC[2J`，没有终端能力探测；重定向和测试必须显式使用 batch/no-clear。有限次数范围为 1..100，内部值 0 仅表示默认持续运行，不是合法 CLI 参数。

## 数据和显示语义

- `/proc/stat`：总量累加 user、nice、system、idle、iowait、irq、softirq、steal，不重复 guest；摘要分别显示 user+nice、system+irq+softirq、idle+iowait。
- `/proc/meminfo`：`used = MemTotal - MemAvailable`；`buff/cache = Buffers + Cached + SReclaimable`；统一从 KiB 转为 MiB 显示。
- `/proc/<pid>/stat`：解析 PID、comm、state、utime、stime、starttime。通过最后一个右括号定位 comm 边界。
- Tasks：R→running，S/D/I→sleeping，T/t→stopped，Z→zombie，其他→other。
- 进程 CPU：`Δ(utime+stime) / Δ总 CPU * 100`，表示整机份额，不采用 GNU top 的单核口径。
- RSS 和 `%MEM`：来自 status 的 VmRSS 和系统 MemTotal；VmRSS 缺失时显示 `-`，进程仍参与任务统计。
- COMMAND：默认 comm；启用 `--show-cmdline` 后读取 NUL 分隔 argv，空值、权限错误和无效 UTF-8 均回退 comm。

进程身份使用 `PID + starttime`。两次采样间 PID 复用、CPU 计数倒退或新进程没有前样本时，不输出该进程的 CPU 行并计入 skipped。进程排序使用选定主字段，同值以 PID 升序决定顺序。

## 失败处理和输出契约

根级 `/proc/stat`、`/proc/meminfo` 或 `/proc` 枚举失败会终止并返回 1。单 PID 因退出、权限或内容变化而读取失败是动态 procfs 的正常竞态：跳过并继续，stderr 按采样汇总数量。

正常画面写 stdout，诊断写 stderr。参数错误返回 2；有限采样成功、help 和 version 返回 0。默认持续模式依赖外部中断结束，本版不承诺自定义信号映射。输出是人类可读契约，不是稳定机器格式。

cmdline 可能包含秘密，因此默认不读取；只有显式选项才读取。显示前替换换行、回车、制表、ESC/C1 CSI、响铃、退格等常见控制字符，避免终端控制注入。

本版不显示 TIME。Linux 文档虽将 schedstat 第一字段定义为 CPU 执行纳秒，但真实多线程进程的 `/proc/<pid>/schedstat` 只反映 leader task，低于各 task 合计；而 stat 的 utime+stime 又需要经 `_SC_CLK_TCK` 换算。仓颉裸 SDK 的对应公共 API 尚未验证，因此不输出一个语义不可靠的列。

## 代码结构

同一 package 下保持四个职责文件：`main.cj` 协调循环，`cli.cj` 解析参数，`procfs.cj` 读取和解析 Linux 数据，`sampler.cj` 计算、排序和显示。文件系统边界以可传入 `procRoot` 的函数集中，不为了单一 Linux 实现预建 interface。

## 验证顺序

1. 探针验证文件读取、procfs 字段、cmdline NUL、schedstat 边界、ANSI 与 flush。
2. 每加入 system CPU、内存/任务、TIME、cmdline、持续 ANSI 后分别 `cjpm build` 并实跑。
3. 单元测试验证解析、状态分组、排序、未知字段和 CLI 边界。
4. smoke 实际启动程序，验证 stdout/stderr/退出码、真实 procfs、ANSI、默认持续模式、进程 churn 和 CPU 负载。
5. 最终重新检查动态依赖、发行物 checksum 和文档版本。

## 下一版规划

0.2.0 已能读 /proc 显示系统摘要（CPU/内存/Tasks）和进程表、持续刷新。下版可继续补：load average、swap、每核 CPU、%Cpu 分项、PR/NI、VIRT、SHR、nTH、nFLT、更多排序字段、`-p` 过滤。

待验证裸 SDK API：USER（getpwuid）、TTY、`_SC_CLK_TCK`、信号/SIGWINCH。

TIME 暂不做：schedstat 仅 leader task（见 `probes/verify-schedstat.sh`），待 `_SC_CLK_TCK` 或逐 task 合计验证。

TUI/键盘/颜色/... 不在计划内。
