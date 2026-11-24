# API 与平台能力验证

验证日期：2026-08-13。环境见 [ENVIRONMENT.md](ENVIRONMENT.md)。本记录区分官方资料和本项目实际结果；其他版本和平台不能直接继承这些结论。

## 实际编译运行的仓颉能力

| 能力 | 1.0.5 中采用的形式 | 实际结果 |
|---|---|---|
| 程序参数与退出码 | `main(args: Array<String>): Int64` | 构建并按 0/1/2 退出 |
| 参数解析 | `std.argopt.*`、`ArgumentSpec.Long`、`ArgumentMode.RequiredValue/NoValue`、`parseArguments` | 正常值、未知项、缺值、重复项和边界均测试 |
| 文件整读 | `File.readFrom(Path): Array<Byte>` | 实际读取 `/proc` 文本 |
| UTF-8 转换 | `String.fromUtf8(Array<Byte>)` | 实际解析 `/proc/self/stat` |
| 目录枚举 | `Directory.readFrom(Path): Array<FileInfo>` | 实际枚举 `/proc` 数字 PID 目录 |
| 文件元数据 | `FileInfo.isDirectory()`、`Path.fileName`、`Path.join` | 实际运行 |
| 字符串解析 | `indexOf`、`lastIndexOf`、范围切片、`split`、`lines`、`startsWith` | 探针和单元测试通过 |
| 数值解析 | `Int64.parse` | 正常数值和错误值均经过测试 |
| 毫秒等待 | `sleep(Int64 * Duration.millisecond)` | 100 ms～采样流程实际运行 |
| 集合 | `ArrayList`、`HashMap.get/add` | 进程快照和前后样本匹配实际运行 |
| 排序 | `std.sort.sort(ArrayList, by:, stable:)` | CPU、内存、PID 排序实际运行 |
| 浮点格式 | `Float64.format(".2")` | CPU 百分比输出两位小数 |
| NUL 与显示清理 | `String.replace` | cmdline 的 NUL 分隔符及常见控制字符经实跑/单测处理 |
| 即时刷新 stdout | `print(String, flush: true)` | ANSI 帧在 stdout 重定向且进程被 timeout 终止前可见 |
| 异常 | `FSException`、`IllegalArgumentException`、`ArgumentParseException` | 根级失败和单 PID 局部失败分开处理 |
| 测试 | `std.unittest`、`@Test`、`@Assert` | 11/11 通过 |

独立探针位于 `probes/proc-api/`，其构建和运行命令：

```bash
cd probes/proc-api
cjpm build
./target/release/bin/main
```

## 验证过程中调整的假设

- `String.trim()` 不是 1.0.5 默认可见成员。正式实现改为按空格分割 PID 前缀，没有引入未经验证的扩展 import。
- `ParsedArguments.options` 在本环境中的值是单个 `String`，不是值数组。应用在调用解析器前计算选项出现次数，显式拒绝重复选项。
- `ArrayList.remove` 的位置参数采用命名形式 `remove(at: index)`；不使用从其他版本资料猜出的无标签形式。
- 自定义普通 enum 不自动支持 `==`。测试使用显式 `sortFieldName`，不伪设等价能力。
- `sleep` 和 `Duration` 在本项目中无需显式导入 `std.sync/std.time` 也可编译；以实际 1.0.5 编译结果为准。

## Linux `/proc` 事实来源

- Linux `proc_pid_stat(5)`：字段 14/15 为 utime/stime，字段 22 为 starttime，`comm` 位于括号内且可包含空格；实现通过最后一个 `)` 确定字段边界。
- Linux `proc_stat(5)`：聚合 CPU 行包含 user、nice、system、idle、iowait、irq、softirq、steal、guest、guest_nice；guest 已计入 user/nice，计算总量时不重复累加。
- Linux `proc_pid_status(5)`：`VmRSS` 以 kB 报告常驻集近似值。
- Linux `proc_meminfo(5)`：`MemTotal`、`MemFree`、`MemAvailable`、`Buffers`、`Cached`、`SReclaimable` 的含义和 kB 单位。
- Linux procfs 文档：`/proc/<pid>/schedstat` 第一字段是 CPU 执行纳秒数；但实测多线程进程的 PID 文件只覆盖 leader task，不能直接作为整个进程 TIME。
- Linux `proc_pid_cmdline(5)`：内容由 NUL 分隔，僵尸为空，进程可改写 argv，访问受挂载和 ptrace 权限影响。

官方/一手资料：

- <https://man7.org/linux/man-pages/man5/proc_pid_stat.5.html>
- <https://man7.org/linux/man-pages/man5/proc_stat.5.html>
- <https://man7.org/linux/man-pages/man5/proc_pid_status.5.html>
- <https://man7.org/linux/man-pages/man5/proc_meminfo.5.html>
- <https://man7.org/linux/man-pages/man5/proc_pid_cmdline.5.html>
- <https://docs.kernel.org/filesystems/proc.html>
- <https://docs.kernel.org/scheduler/sched-stats.html>
- <https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/core/core_package_api/core_package_funcs.html>
- <https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_classes.html>
- <https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/argopt/argopt_package_overview.html>

## 尚未升级为已验证

- Ctrl+C 和 POSIX 信号到仓颉异常/退出码的映射；
- broken pipe 的仓颉 Linux 行为；
- 静态链接和脱离 SDK 的最小运行时打包；
- 非 WSL Linux、容器 hidepid 配置和其他内核版本；
- 用户/组名称和 load average 等未实现指标所需的额外接口。

## 验证失败并放弃的 TIME 方案

`probes/verify-schedstat.sh` 比较 `/proc/<pid>/schedstat` 与 `/proc/<pid>/task/*/schedstat`。真实结果包括：

```text
pid=128 threads=14 leader_sched_ns=57062383 all_threads_ns=85845366
pid=133 threads=8 leader_sched_ns=38209467 all_threads_ns=44602218
```

因此 leader schedstat 会低估多线程进程。逐 task 合计会引入额外动态枚举和竞态；`/proc/<pid>/stat` 的 utime+stime 虽是进程 ticks，但 Linux 要求使用 `sysconf(_SC_CLK_TCK)` 换算，本轮没有验证仓颉裸 SDK 的公共调用。本版据此删除 TIME，而不是硬编码本机 `getconf CLK_TCK=100`。
