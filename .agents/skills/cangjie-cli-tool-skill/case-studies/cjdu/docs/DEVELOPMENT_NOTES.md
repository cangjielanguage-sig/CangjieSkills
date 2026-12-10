# cjdu 开发笔记

本文记录 `cjdu` 的实际开发过程，重点保留 API 证据、失败实验、工程取舍，以及后续可以补入 `BEST_PRACTICES.md` 的细节。它不是用户手册。

## 基线

- 开始正式实现：2026-08-09。
- 工具链：Cangjie/cjpm 1.0.5。
- 开发目标：Windows `x86_64-w64-mingw32`。
- 依赖：仓颉裸 SDK；`cjdu` 不需要 stdx。
- Phase 0～2 的证据见 [`API_VERIFICATION.md`](API_VERIFICATION.md)。

## 增量 1：单文件纵向切片

目标：只实现 `cjdu <single-file>`，先证明正式项目清单、入口、文件元数据和输出能够一起构建运行。

实现决定：

- 正式项目单独使用根目录 `cjpm.toml`，不复用探针项目。
- 扫描函数接收已经选定的路径字符串，不读取整个 argv。
- 只对 `FileInfo.isRegular()` 为真的对象读取 `FileInfo.size`。
- 参数数量或空字符串错误退出 2；文件系统和对象类型错误退出 1。
- 正常结果写 stdout，错误写 stderr。

实际结果：

- `cjpm build` 成功；
- 13 字节普通文件输出 `13<TAB>路径`，stdout 与 stderr 分离，退出 0；
- 目录在该增量尚未支持，清楚报“不是普通文件”并退出 1；
- 缺失路径保留 `FSException` 原因并退出 1；
- 无参数显示用法并退出 2。

## 增量 2：同步目录扫描

目标：递归累计普通文件，跳过符号链接，局部失败后继续扫描。

实现决定：

- `ScanResult` 保存总量和 `ArrayList<ScanFailure>`，扫描层不直接写 stdout/stderr。
- `ScanFailure` 分开保存对象、操作和底层原因，由 CLI 边界统一显示。
- 目录只使用 `Directory.readFrom` 枚举直接子项，不累计目录的 `FileInfo.size`。
- 每个子项单独捕获 `FSException` 与 `IllegalArgumentException`；根路径失败继续向 CLI 边界传播，因此不会输出看似有效的 0。
- 每次加法前检查负值和 `Int64.Max`，失败项进入汇总而不是产生环绕值。

实际结果：

- `cjpm build -o cjdu` 成功；
- 空目录输出 0，退出 0；
- 包含顶层、深层、隐藏文件和中文子文件名的目录得到预期合计，退出 0；
- 通过 Windows ACL 构造一个不可枚举子目录后，工具继续统计其余文件，stdout 输出部分合计，stderr 给出对象、操作、底层原因和“不完整”汇总，退出 1；
- Windows 目录联接被 `FileInfo.isSymbolicLink()` 识别，工具没有跟随到联接目标。

## 增量 3：正式 CLI 契约

目标：实现默认路径、`-h/--human-readable`、`--help`、`--version`、`--` 和稳定退出码。

第一次实现尝试使用 `ArgumentSpec` 回调修改外层局部布尔变量。编译器拒绝该写法：

```text
lambda capturing mutable variables needs to be called directly
```

调整方式：

- 保留无回调的 `ArgumentSpec.Full/Long`；
- 解析成功后遍历 `ParsedArguments.options.keys()`，根据实际选项名构造 `CliOptions`；
- 在调用 `std.argopt` 前拒绝空字符串 argv，避免 1.0.5 的内部下标异常；
- 参数解析函数返回带 `valid/errorMessage` 的结构化结果，不在解析层写 stdout/stderr；
- human-readable 使用有边界的整数运算实现一位小数，避免为了显示引入未经核验的格式化 API。

实际结果：

- 正式项目重新构建成功；
- help/version 写 stdout 并退出 0；
- 未知选项、多路径和冲突写 stderr 并退出 2；
- 短、长 human-readable 选项均产生预期结果；
- `--` 后以 `-` 开头的路径得到正确处理。

## 增量 4：两层测试

仓颉单元测试使用 SDK 自带 `std.unittest`，覆盖大小格式、参数解析、非法参数、累计溢出和“枚举后文件消失”的局部失败。`cjpm test` 实际 5/5 通过。

进程级测试由 `tests/smoke.ps1` 创建真实文件树并启动 `cjdu.exe`。它不调用内部函数，因此可以发现 stdout/stderr、退出码、argv 和工作目录边界问题。最终结果为 44 项通过、0 失败、2 项按已复现平台或权限边界跳过。

`tests/stress.ps1` 另外验证 80 层目录和 5000 个文件。它给出当前实现的已测下限，不把单机耗时变成固定性能门槛。

测试驱动器本身也暴露了两项 Windows 细节：

1. Windows PowerShell 5 在 `$ErrorActionPreference='Stop'` 时会把原生程序 stderr 当成终止错误。测试执行函数必须在调用原生 CLI 时临时使用 `Continue`，再依据 `$LASTEXITCODE` 判断结果。
2. PowerShell 5 的 `Remove-Item` 删除目录联接可能触发空引用。测试先验证目标位于限定临时目录且为 reparse point，再使用 `System.IO.Directory.Delete` 只删除联接本身，避免递归到目标。

这两点属于测试基础设施经验，不能反推仓颉 CLI 本身有同样问题。

## 增量 5：分发事实

`cjpm build` 默认把根可执行产物命名为 `main.exe`。本项目使用官方支持的 `cjpm build -o cjdu` 生成 `cjdu.exe`，并用：

```powershell
cjpm install --path . --root .\dist --name cjdu
```

形成安装目录。使用 SDK 内的 `llvm-objdump` 检查 PE 导入表，确认可执行文件动态依赖 `libcangjie-runtime.dll` 和 `libboundscheck.dll`。进一步把 `PATH` 缩减到 Windows 系统目录后，分发产物以 `0xC0000135` 退出，且仓颉入口没有执行。因此“裸 SDK 开发”不等于“生成无运行时依赖的单文件”，README 必须写清运行环境前提。

## 增量 6：失败路径加固

`probes/toctou` 先枚举文件、再删除文件、最后访问旧的 `FileInfo`。Cangjie 1.0.5 Windows 实测抛出 `FSException`，消息为 `Native function error.`。正式实现把每个子项的读取包在独立失败边界内，并增加确定性单元测试，避免依赖难以稳定安排时间点的进程级竞态。

`probes/broken-pipe` 连续输出足够多的数据，父进程立即关闭重定向 stdout 的读端。五次运行均退出 0 且 stderr 为空。这只能说明当前 Windows 运行时的 `println` 没有把该场景暴露给程序，不能据此推断 POSIX 行为，也不能编造固定异常类型。

普通文件符号链接在普通权限和权限提升尝试下都无法创建；因此只把 Windows 目录联接标记为已验证，文件符号链接仍明确跳过。

## 待回写最佳实践的观察

1. API 探针应与正式工程分开；探针成功只能解除某个调用的不确定性，不能代替产品级 CLI 测试。
2. 最小纵向切片最好跨过真实入口、系统 API、stdout 和退出码，而不是只写一个尚未调用的扫描函数。
3. `std.argopt` 1.0.5 对空字符串参数存在未分类异常，正式 CLI 在进入解析器前需要保护；该结论必须限定版本和平台。
4. Windows 非 ASCII argv 与 `std.fs` 枚举非 ASCII 文件名表现不同，输入边界和文件系统边界需要分开验证。
5. 参数解析库提供回调重载不代表任意闭包状态修改都符合仓颉捕获规则；先编译最小用法，再决定采用回调还是解析结果对象。
6. 单元测试适合纯函数和边界值，进程级测试才会覆盖真实 argv、工作目录、stdout/stderr 和退出码；两者不能互相替代。
7. “部分成功”必须同时由 stdout 数字、stderr 诊断和非零退出码构成契约，否则自动化调用方很容易把不完整数字当成完整结果。
8. 交付文档应区分“标准库随 SDK 提供”和“可执行文件不依赖 SDK 运行时”这两个不同判断。
9. 平台相关失败应尽量缩小到具体边界：当前证据支持“Windows 1.0.5 非 ASCII argv 失败”，不支持泛化为“仓颉文件系统不支持中文路径”。
10. 文件系统对象在 `exists()` 或枚举后仍可能变化；异常边界应围绕真正使用元数据的操作，而不是依赖前置检查。
11. broken pipe 的表现取决于平台、运行时和输出 API；尚未验证时应写成测试要求，而不是声称会抛某个固定异常。
12. 压力测试给出的深度和耗时是已测范围，不是跨机器性能承诺；是否改显式栈应由目标 workload 和更深测试决定。
