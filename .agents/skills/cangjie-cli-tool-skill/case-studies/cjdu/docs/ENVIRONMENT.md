# Phase 0 环境记录

核对日期：2026-08-10。

本文件记录 `cjdu` 开发开始前实际读取到的环境。

## 开发环境

执行：

```powershell
cjc --version
cjpm --version
```

得到：

```text
Cangjie Compiler: 1.0.5 (cjnative)
Target: x86_64-w64-mingw32
Cangjie Package Manager: 1.0.5
```

主机运行时返回：

```text
Microsoft Windows 10.0.26200
X64
```

工具位置：

```text
D:\Software\Cangjie\bin\cjc.exe
D:\Software\Cangjie\tools\bin\cjpm.exe
```

## SDK 文件系统能力入口

本机 SDK 中实际存在以下编译模块：

```text
D:\Software\Cangjie\modules\windows_x86_64_cjnative\std\std.fs.cjo
D:\Software\Cangjie\modules\windows_x86_64_cjnative\std\std.argopt.cjo
```

模块文件存在只证明 SDK 安装了对应包，不证明任意猜测的函数签名能够编译。精确名称、类型、异常和运行行为继续通过 `probes/fs-api` 验证。

## 官方 1.0.5 调查入口

- [`std.fs` 概览](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_overview.html)
- [`Directory`、`File` 等类](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_classes.html)
- [`FileInfo`、`Path` 等结构体](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_structs.html)
- [`std.argopt` 概览](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/argopt/argopt_package_overview.html)

官方文档用于确认调查方向；只有探针在上述本机工具链中实际构建和运行后，API 才会在本项目中标记为“已编译验证”或“已运行验证”。

## 开始时的仓库状态

- 仓库根目录没有 `cjpm.toml`。
- 开始执行前不存在 `cjdu/`。
- `mentor-delivery-next/` 只作为只读工程决策依据，本阶段不修改。
- 现有 `hello-cli` 与 `argopt-cli` 是独立示例，不是 `cjdu` 的项目清单。

## 开发环境与交付环境

当前 API 探针只在 Windows x64 上执行。`std.fs` 官方概览列出 Windows、Linux 和 macOS，但文档列出平台不等于 `cjdu` 已在这些平台交付验证。

- 当前开发环境：Windows x64。
- 后续候选交付环境：Windows x64、Linux x64。
- Linux 验证环境：计划使用单独准备的 Docker 环境，尚未配置和运行。
- macOS：当前不声明支持。

符号链接、权限、路径大小写和文件占用等行为必须按平台分别测试；本阶段无法在 Windows 复现的行为将明确记录为待 Linux 验证。
