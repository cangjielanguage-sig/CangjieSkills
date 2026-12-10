# Linux 开发与验证环境

验证日期：2026-08-14。

| 项目 | 实际值 |
|---|---|
| 系统 | Ubuntu 26.04 LTS（Resolute Raccoon），WSL2 |
| 内核 | Linux 6.6.114.1-microsoft-standard-WSL2 |
| 架构 | x86_64 |
| 用户 | `sherry`，uid/gid 1000，非 root |
| Cangjie | 1.0.5，cjnative |
| cjpm | 1.0.5 |
| target | `x86_64-unknown-linux-gnu` |
| SDK | `/home/sherry/.local/cangjie/1.0.5` |
| glibc | 2.43 |
| GCC | 15.2.0 |
| stdx | 未使用 |

权限、链接、FIFO、socket 和稀疏文件探针在 WSL 的 Linux `/tmp` 文件系统运行，而不是用 Windows DrvFS 权限行为代替 Linux 结果。
