# Cangjie 1.0.5 API 验证记录

核对日期：2026-08-10。

本文件记录 `cjdu` Phase 2 的基础 API 证据，以及正式实现阶段补充的失败路径实验。探针位于 `../probes/`，不是正式 `cjdu` 实现。

## 验证基线

| 项目 | 值 |
|---|---|
| Cangjie Compiler | `1.0.5 (cjnative)` |
| cjpm | `1.0.5` |
| Target | `x86_64-w64-mingw32` |
| 主机 | `Microsoft Windows 10.0.26200`，x64 |
| stdx | 未使用 |

SDK 和主机的完整记录见 [`ENVIRONMENT.md`](ENVIRONMENT.md)。

## 来源

- [`std.fs` 1.0.5 概览](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_overview.html)
- [`Directory`、`File` 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_classes.html)
- [`FileInfo`、`Path` 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/fs/fs_package_api/fs_package_structs.html)
- [`std.argopt` 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/argopt/argopt_package_overview.html)
- [`std.overflow` 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/overflow/overflow_package_overview.html)
- [`std.unittest` 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/unittest/unittest_package_overview.html)
- [`cjpm` 1.0.5 使用说明](https://docs.cangjie-lang.cn/docs/1.0.5/dev-guide/source_zh_cn/compile_and_build/cjpm_usage.html)

官方文档用于确认调查入口；下面的“已编译”或“已运行”只指本文件列出的本机环境。

## 小步构建记录

每个增量都在 `cjdu/probes/fs-api` 执行：

```powershell
cjpm build
```

| 增量 | 新验证内容 | 实际结果 |
|---:|---|---|
| 1 | `main(args: Array<String>): Int64`、`println`、`eprintln`、`std.argopt.*` | `cjpm build success` |
| 2 | `std.fs.*`、`Path`、`normalize`、`join`、`exists`、`FileInfo`、`FSException`、三种文件类型判断、`size` | `cjpm build success` |
| 3 | `File(path, Read)`、`File.length`、`try/finally`、`close`、`isClosed`、`Directory.readFrom` 的 `Array<FileInfo>` 返回类型 | `cjpm build success` |
| 4 | `Int64.Max`、加法前边界检查、默认整数溢出的 `ArithmeticException` | `cjpm build success` |
| 5 | 在进入 `std.argopt` 前检查空字符串参数；`IllegalArgumentException` 的捕获 | `cjpm build success` |

最终探针保留上述能力，可以在干净的同版本环境重新构建。增量之间只修改探针源码，没有把探针标记为正式产品。

## API 结论

| 能力 | 实际写法或类型 | 状态 | `cjdu` 决定 |
|---|---|---|---|
| CLI 入口 | `main(args: Array<String>): Int64` | 已编译、已运行 | 正式入口候选 |
| stdout/stderr | `println`、`eprintln` | 已编译、已分流运行 | 采用 |
| 参数解析 | `std.argopt.*`、`parseArguments`、`ArgumentParseException` | 已编译、已运行正常项、`--` 和未知项 | 可以采用，但先拒绝空字符串参数 |
| 路径 | `Path(String)`、`normalize()`、`join(String)` | 已编译、已运行 | 按需采用；不自动 canonicalize 用户输入 |
| 存在检查 | `exists(Path): Bool` | 已编译、已运行 | 不作为正式扫描的安全前置条件 |
| 元数据 | `FileInfo(Path)` | 已编译、已运行 | 采用；直接处理调用时异常 |
| 类型判断 | `isRegular()`、`isDirectory()`、`isSymbolicLink()` | 已编译；普通文件、目录和 Windows 目录联接已运行 | 采用；普通文件符号链接仍待验证 |
| 目录枚举 | `Directory.readFrom(Path): Array<FileInfo>` | 已编译、已运行 | 采用同步递归；该函数只枚举直接子项 |
| 文件元数据大小 | `FileInfo.size: Int64` | 已编译、已运行普通与稀疏文件 | Windows 正式实现候选，仅用于普通文件 |
| 打开文件后的长度 | `File.length: Int64` | 已编译、已运行 | 作为语义对照，不作为默认扫描实现 |
| 资源关闭 | `File.close()`、`File.isClosed()`、`finally` | 已编译、已运行 | 需要打开文件的后续功能采用相同所有权原则 |
| 文件系统异常 | `FSException`、`e.message` | 已编译、缺失路径已运行 | 采用；在操作位置补充对象和阶段 |
| 非法参数异常 | `IllegalArgumentException` | 已编译、空 Path 的 `join` 已运行 | 采用 |
| 溢出边界 | `Int64.Max` 和 `next <= Int64.Max - total` | 已编译、已运行 | 累加前检查，拒绝负数和越界 |
| 默认整数溢出 | `ArithmeticException` | 已编译、已运行 | 观察到会抛异常，但正式代码仍主动检查 |
| 临时测试目录 | `Directory.createTemp(".")` | 已在正式单元测试编译、运行 | 仅用于测试夹具 |
| 测试文件创建 | `File(Path, Write)`、`close()` | 已在正式单元测试编译、运行 | 仅用于测试夹具 |
| 清理测试对象 | `remove(Path)`、`remove(Path, recursive: true)` | 已在正式单元测试编译、运行 | 仅用于限定临时目录的清理 |

## 运行结果

### 普通文件与目录

| 场景 | 输入 | 观察结果 |
|---|---|---|
| 普通文件 | 11 字节 | `isRegular=true`；`FileInfo.size=11`；`File.length=11`；关闭后 `isClosed=true`；退出 0 |
| 空目录 | 无子项 | `isDirectory=true`；`FileInfo.size=0`；`child-count=0`；退出 0 |
| 多级目录 | 顶层 3 字节，子目录中 7 字节 | 目录 `FileInfo.size=10`；`Directory.readFrom` 只返回顶层文件和子目录两个项目；退出 0 |
| 不存在路径 | 缺失路径 | `exists=false`；`FileInfo` 抛 `FSException`；探针把原因写 stderr 并退出 1 |
| ASCII 空格路径 | `space file.txt`，4 字节 | 元数据和文件长度均读取成功；退出 0 |

多级目录结果确认 `Directory.readFrom` 是非递归枚举，也确认不能在自行递归的同时累计目录的 `FileInfo.size`，否则会重复计算。

### 稀疏文件与大小语义

测试创建一个逻辑长度为 1 MiB 的 Windows 稀疏文件，并调用：

```powershell
fsutil sparse setflag <FILE>
fsutil sparse setrange <FILE> 0 1048576
fsutil sparse queryrange <FILE>
```

`setflag` 和 `setrange` 成功，`queryrange` 没有报告已分配范围；`fsutil file queryextents` 因当前权限返回 `Access is denied`。探针结果为：

```text
metadata-size=1048576
file-length=1048576
```

因此在当前 Windows/SDK 组合中，`FileInfo.size` 对该稀疏文件返回逻辑长度，而不是已分配块数量。正式 Windows 实现选择只对普通文件读取 `FileInfo.size`：它满足当前 apparent-size 契约，也避免为了读取元数据而打开每个文件。Linux 声明支持前必须重复该实验；不能把这一平台结果直接外推。

### 参数边界

| 场景 | 结果 |
|---|---|
| `-h <PATH>` | 解析出一个选项和一个路径，退出 0 |
| `-- <PATH>` | 路径作为非选项处理，退出 0 |
| `--unknown` | `ArgumentParseException`，stderr 显示 `Unknown option`，退出 2 |
| 空字符串参数，未加保护 | `std.argopt` 内部触发 `IndexOutOfBoundsException`，没有转换为 `ArgumentParseException` |
| 空字符串参数，加入口保护 | stderr 显示明确参数错误，退出 2 |
| 内部构造空 `Path` 后调用 `join` | 抛 `IllegalArgumentException`，被探针捕获，退出 1 |

结论：正式 CLI 在调用 `parseArguments` 前检查每个原始参数是否为空。不能假定 `std.argopt` 1.0.5 会把所有非法输入统一转换为 `ArgumentParseException`。

### Windows 非 ASCII 路径

结果分成两种：

1. 把中文路径直接作为 argv 传入 Windows 可执行文件时，程序在正常探针输出前退出 1，stderr 为 `IllegalArgumentException: Invalid unicode scalar value`。
2. 把 ASCII 父目录作为 argv，父目录中包含中文文件名时，`Directory.readFrom` 成功返回并输出中文子路径。

这说明本次失败集中在当前 Windows 进程参数进入仓颉程序的路径，不表示 `std.fs` 无法枚举中文文件名。没有找到能够支持当前版本确定结论的官方说明，也没有在本阶段引入平台 FFI 绕过。

当前处理：

- Windows 1.0.5 的“直接传入非 ASCII 路径参数”标记为已复现限制，不宣称支持。
- ASCII 路径中的非 ASCII 子项可以由文件系统枚举读取，但仍需在正式递归实现中再次测试。
- Linux Docker 环境必须单独测试 UTF-8 argv 和文件名。

### 符号链接与目录联接

`FileInfo.isSymbolicLink()` 已编译。当前 Windows 会话创建普通测试符号链接时返回“此操作需要管理员权限”，因此没有获得文件符号链接的运行结果。

后续正式测试成功创建了一个无需管理员权限的 Windows 目录联接（junction）。探针和正式程序均观察到 `isSymbolicLink=true`；正式扫描跳过该联接，未累计联接目标中的 100 字节测试文件。该结果证明当前 Windows/SDK 组合的目录联接路径不会被递归跟随，但不能自动外推到所有平台和所有链接类型。

当前处理：Windows 目录联接的“不跟随”行为标记为已运行验证；普通文件符号链接和 Linux 符号链接仍待对应环境验证。

## Phase 3～8 正式实现复验

Phase 2 之后，正式 `cjdu` 使用同一 SDK 完成了再次验证：

| 项目 | 实际结果 |
|---|---|
| `cjpm build -o cjdu` | 成功，生成 `target/release/bin/cjdu.exe` |
| `ParsedArguments.options.keys()` | 已编译并用于识别 `h`、`human-readable`、`help`、`version` |
| `std.unittest` | `cjpm test` 5/5 通过，包含枚举后删除文件的竞态回归 |
| 目录递归 | 空目录、多级目录、隐藏文件、中文子文件名均通过 |
| 局部权限失败 | 继续扫描其余子项，部分结果写 stdout，诊断写 stderr，退出 1 |
| Windows 目录联接 | `isSymbolicLink=true`，未跟随，退出 0 |
| 进程级 CLI 契约 | 44 项通过、0 失败、2 项因非 ASCII argv 和符号链接权限边界跳过 |
| 压力检查 | 80 层目录和 5000 个文件均得到准确合计 |
| 缺少 SDK 运行时 | 分发产物退出 `0xC0000135`，程序入口未执行 |
| 枚举后删除 | 旧 `FileInfo` 访问抛 `FSException`；正式局部失败测试通过 |
| stdout 读端提前关闭 | Windows 1.0.5 `println` 探针五次均退出 0；其他平台待验证 |

曾尝试用 `ArgumentSpec` 回调捕获并修改局部变量，1.0.5 编译器报 `lambda capturing mutable variables needs to be called directly`。正式代码因此改读 `ParsedArguments.options`；失败写法未进入产品源码。

## 已失败或未采用的方案

| 方案 | 结果 | 调整 |
|---|---|---|
| 把所有非法 argv 交给 `std.argopt` 统一处理 | 空字符串触发未分类的下标异常 | 入口先拒绝空字符串，其他解析错误仍捕获 `ArgumentParseException` |
| 根据官方文字直接认定 `FileInfo.size` 是 allocated blocks | Windows 稀疏文件实验与该解释不一致 | 把运行结果限定在 Windows；MVP 明确只提供 apparent size |
| 直接使用目录的 `FileInfo.size` | 本机返回整个目录树大小 | 自行递归时只累计普通文件，目录 size 不参与 |
| 当前 Windows 会话验证普通文件符号链接 | 普通权限和本次权限提升尝试均无法创建 | 保留编译证据，运行行为待 Linux/具备链接权限的 Windows 验证 |
| 宣称 Windows 支持所有 Unicode 路径参数 | 中文 argv 可重复触发无效 Unicode 标量异常 | 明确记录限制，不伪造跨平台支持 |

## 复现命令

构建探针：

```powershell
cd D:\ZSY\cangjie-cli-tool-research\cjdu\probes\fs-api
cjpm build
```

构建产物位于 `target/release/bin/main.exe`。探针接口为：

```text
main [OPTIONS] PATH
```

示例：

```powershell
target\release\bin\main.exe .
target\release\bin\main.exe -- .
target\release\bin\main.exe --unknown
```

探针输出是 API 诊断信息，不是未来 `cjdu` 的用户输出格式。测试夹具使用系统临时目录，运行结束后已清理。

补充失败路径探针：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ..\toctou\run.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ..\broken-pipe\run.ps1
```

前者应观察到旧 `FileInfo` 访问触发 `FSException`；后者只记录当前 Windows `println` 的实际表现，不把退出 0 解释为跨平台契约。

## 尚待验证

- Linux 下普通文件、稀疏文件、权限不足和符号链接行为。
- Windows 非 ASCII argv 是否有当前 SDK 支持的可靠解决方式。
- 超过已验证 80 层后的递归栈空间和平台路径行为。
- POSIX broken pipe 行为，以及 Windows 上非 `println` 输出 API 的行为。

这些内容属于后续平台或压力验证范围。正式 `cjdu` 已存在，但本文件中的 `probes/fs-api` 仍只作为证据探针，不作为产品实现。
