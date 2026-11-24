# cjdu Linux 0.1.0 交付验证报告

验证日期：2026-08-17。

## 构建与测试结果

```bash
cjpm build -o cjdu
cjpm test
bash probes/fs-behavior.sh
bash tests/smoke.sh
bash tests/stress.sh
bash tests/clean-build.sh
bash tests/runtime-prerequisite.sh
```

实际结果：

- `cjpm build success`；
- 仓颉单元测试 5/5，通过且失败 0；
- Linux 文件系统探针 12 项通过；
- Linux 进程级 smoke 28 项通过；
- 80 层目录返回 7 字节，5000 个一字节文件返回 5000；
- 只复制 manifest、lock 和 src 到新临时目录后，build/test/version 全部通过；
- 清除 `LD_LIBRARY_PATH` 与 `CANGJIE_HOME` 后，发行物因缺少仓颉运行时退出 127，程序 stdout 为空；
- Windows/Linux 可移植契约比对 10/10 一致。

smoke 覆盖单文件、空目录、默认路径、递归、隐藏/Unicode、40 层目录、硬链接、文件/目录符号链接、缺失路径、help/version、参数冲突、human-readable、空格、`--`、直接 Unicode argv、重复稳定性、权限部分失败、根权限失败、FIFO/socket 和稀疏文件。

## 交付边界

最终 ELF 及 SHA256 位于 `../dist/`。构建物动态依赖仓颉 1.0.5 运行时和 Linux 系统库，不声明静态、无依赖或任意发行版可运行。

尚未验证：裸机 Linux、其他发行版、容器、超过 80 层的递归边界、极大目录性能、POSIX broken pipe 和脱离 SDK 的最小运行时打包。
