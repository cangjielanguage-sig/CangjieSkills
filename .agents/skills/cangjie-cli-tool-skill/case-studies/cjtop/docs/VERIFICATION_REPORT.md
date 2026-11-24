# 验证报告

验证日期：2026-08-13。平台和工具链见 [ENVIRONMENT.md](ENVIRONMENT.md)。

## 最终结果

```bash
cjpm build
cjpm test
bash tests/smoke.sh
```

- `cjpm build success`；
- 仓颉单元测试 11/11 通过，失败 0；
- Linux 进程级 smoke 检查 18 项通过。

单元测试覆盖 CPU/meminfo/stat/status 解析、guest 不重复计数、comm 特殊字符、CLI 默认与边界、CPU/%MEM 格式、排序、PID 复用、任务状态分组、未知 RSS、缺失 proc 根和终端控制字符清理。

smoke 实际覆盖：

- help/version 的 stdout、空 stderr 和参数错误退出 2；
- system CPU、内存、Tasks 摘要和新进程表头；
- PID/memory/CPU 排序、limit、两次 batch 快照；
- 默认 ANSI 帧和 `--no-clear` 中不存在 ESC；
- 未指定 iterations 时持续运行，`timeout` 终止前实际观察到至少两个已 flush 的 ANSI 帧；
- `--show-cmdline` 显示真实测试进程标记；
- `yes` 产生非零 CPU；
- 300 个短进程 churn 期间连续三次采样完成。

实际运行曾观察到：

```text
%Cpu(s): 0.00 us, 0.31 sy, 99.69 id
MiB Mem : 15871.02 total, 14565.75 free, 777.51 used, 730.82 buff/cache, 15093.51 avail
Tasks: 27 total, 1 running, 26 sleeping, 0 stopped, 0 zombie, 0 other
PID S CPU% MEM% RSS_KiB COMMAND
132 S 0.00 0.23 37008 snapd
```

数值随机器和采样时刻变化，不作为固定断言。

## 分阶段构建记录

system CPU、meminfo/Tasks/%MEM、cmdline、默认持续 ANSI、未知 RSS 和 stdout flush 均在加入后单独执行 `cjpm build` 与真实运行。cmdline 探针确认 `String.replace("\u{0}", " ")`；ANSI 探针确认 `ESC[H ESC[2J`；timeout 测试确认显式 flush 是重定向场景的必要条件。

TIME 曾用 schedstat 实现并通过编译，但多线程实测发现 leader 值低于所有 task 合计，语义不满足“进程 TIME”，最终撤回。失败证据保存在 [API_VERIFICATION.md](API_VERIFICATION.md) 和 `../probes/verify-schedstat.sh`。

## 动态依赖和交付边界

`file`/`ldd` 确认构建物是 Linux x86-64 PIE ELF，动态依赖仓颉 SDK 1.0.5 的 `libcangjie-runtime.so`、`libboundscheck.so`，以及 glibc、libstdc++ 等系统库。因此本版不声称静态、单文件或脱离 SDK 可运行。

## 尚未覆盖

- 裸机 Linux、其他发行版、容器 hidepid 和大规模进程压力；
- 自定义 Ctrl+C/信号退出映射及 broken pipe；
- 长时间稳定性和终端尺寸适配；
- 安装包、最小运行时集合和干净机器安装。
