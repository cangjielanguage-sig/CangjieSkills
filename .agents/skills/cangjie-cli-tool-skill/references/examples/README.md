# 可运行示例

本目录只保留已经在当前基线中实际构建和运行过的最小示例。它们用于验证工具链和少量 API，不是完整 CLI 项目模板。

## hello-cli

进入 `hello-cli` 后执行：

```console
cjpm build
cjpm run
```

预期输出：

```text
hello from a verified Cangjie CLI example
```

## argopt-cli

该示例只验证 `std.argopt` 的基本参数解析和错误处理。进入 `argopt-cli` 后先执行：

```console
cjpm build
```

复验命令：

```console
./target/release/bin/main --output result.txt input.txt
./target/release/bin/main -- -x
./target/release/bin/main -x
./target/release/bin/main --output
```

Windows 下使用 `.\target\release\bin\main.exe`。直接运行构建产物可以核对程序的退出码。前两项退出 0，未知选项和缺少选项值应写入 stderr 并退出 2。实际命令、工具链与验证日期见 [版本与验证范围](../compatibility-and-sources/compatibility.md)。

## 使用边界

- 示例覆盖 Cangjie/cjpm 1.0.5 的 Windows x64 和 Linux x86_64 验证环境；
- `argopt-cli` 不提供子命令、完整帮助生成、配置合并或业务逻辑分层；
- 示例没有验证文件系统、网络、外部进程或仓颉线程 API；
- 复制到真实项目后，仍需按项目契约补充失败路径和进程级测试。
