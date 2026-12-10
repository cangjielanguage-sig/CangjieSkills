# 开发环境

验证日期：2026-08-13。

| 项目 | 实际值 |
|---|---|
| 开发系统 | Ubuntu 26.04 LTS，WSL2 |
| 内核 | `6.6.114.1-microsoft-standard-WSL2` |
| 架构 | `x86_64` |
| 仓颉编译器 | `1.0.5 (cjnative)` |
| cjpm | `1.0.5` |
| 编译目标 | `x86_64-unknown-linux-gnu` |
| C 库 | Ubuntu glibc 2.43 |
| 系统链接器 | GNU ld 2.46 |
| C/C++ 工具链 | Ubuntu GCC 15.2，`build-essential` |
| stdx | 不使用 |

SDK 安装在 `~/.local/cangjie/1.0.5`，通过官方 `envsetup.sh` 加载。官方 Linux x64 SDK 包 SHA256 为：

```text
BACAD84DF8E0281C5395BAB4C40E481E3EA6CC712EED5C953903B0D561A14562
```

当前已确认 `/proc/stat`、`/proc/self/stat` 和 `/proc/self/status` 可读，系统 `CLK_TCK=100`、页大小为 4096。`cjtop` 不依赖 `getconf` 的运行时结果：计算比例时两侧都使用内核导出的时钟计数，RSS 直接读取 KiB。

Ubuntu 26.04 WSL2 是本次实际验证平台。