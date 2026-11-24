# Cangjie 1.0.5 Linux API 与行为验证

验证日期：2026-08-14。环境见 [ENVIRONMENT.md](ENVIRONMENT.md)。官方调查入口：

- [std.fs 1.0.5 概览](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_overview.html)
- [Directory、File 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_classes.html)
- [FileInfo、Path 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_structs.html)
- [std.argopt 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/argopt/argopt_package_overview.html)
- [std.unittest 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/unittest/unittest_package_overview.html)

## 正式实现采用的已验证能力

| 能力 | 实际形式 | Linux 结果 |
|---|---|---|
| 入口与退出码 | `main(args: Array<String>): Int64` | 0/1/2 实跑 |
| 参数解析 | `std.argopt.*`、`parseArguments` | 正常、`--`、空 argv 项和错误组合实跑 |
| 元数据 | `FileInfo(Path)` | 普通文件、目录、链接、FIFO、socket、缺失路径实跑 |
| 类型判断 | `isRegular/isDirectory/isSymbolicLink` | 文件/目录链接均正确先识别为链接 |
| 目录枚举 | `Directory.readFrom(Path): Array<FileInfo>` | 递归、隐藏、Unicode、权限和 TOCTOU 实跑 |
| 文件大小 | `FileInfo.size: Int64` | 普通与稀疏文件均为 logical size |
| 异常 | `FSException`、`IllegalArgumentException` | 根失败与子项失败分层实跑 |
| 集合与溢出 | `ArrayList`、`Int64.Max` 前置检查 | 编译、单测通过 |
| 测试 | `std.unittest` | 5/5 通过 |

`exists()` 没有作为扫描前置检查；正式代码直接执行元数据/枚举并在操作位置处理异常，避免检查与使用之间再次变化。

## Linux 文件系统结果

- 1536 字节普通文件输出 1536。
- `stat` 显示逻辑长度 1 MiB、已分配块 0 的稀疏文件输出 1048576，证明本环境采用 apparent size。
- 文件和目录符号链接作为根路径均输出 0；作为目录子项不会进入目标。
- 两个硬链接路径各自累计，321 字节文件合计 642。
- Unicode/空格路径直接作为 argv 成功。
- FIFO 与 Unix socket 不属于支持对象：无 stdout，stderr 诊断，退出 1。
- chmod 000 根目录无 stdout、退出 1；不可读子目录产生部分合计、stderr 汇总和退出 1。
- 单元测试在枚举后删除条目，旧 `FileInfo` 访问形成局部失败，兄弟扫描边界不崩溃。

可复现脚本为 `../probes/fs-behavior.sh`。这些结果只限定于本文件声明的 SDK、内核和文件系统环境。