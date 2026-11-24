# cjdu 0.1.0 交付验证报告

验证日期：2026-08-11。

本报告记录当前 Windows 交付的实际构建、测试和运行结果。它不把尚未执行的 Linux/macOS 行为写成支持事实。

## 1. 实际环境

```text
Cangjie Compiler: 1.0.5 (cjnative)
Cangjie Package Manager: 1.0.5
Target: x86_64-w64-mingw32
Host: Microsoft Windows 10.0.26200, x64
SDK: D:\Software\Cangjie
stdx: 未使用
```

完整环境入口见 [`ENVIRONMENT.md`](ENVIRONMENT.md)。

## 2. 交付目录

```text
cjdu/
├── .gitignore
├── cjpm.toml
├── cjpm.lock
├── README.md
├── DESIGN.md
├── src/
│   ├── main.cj
│   ├── cli.cj
│   ├── scanner.cj
│   └── cli_test.cj
├── tests/
│   ├── smoke.ps1
│   ├── stress.ps1
│   └── runtime-prerequisite.ps1
├── docs/
│   ├── ENVIRONMENT.md
│   ├── API_VERIFICATION.md
│   ├── DEVELOPMENT_NOTES.md
│   ├── BEST_PRACTICES_FEEDBACK.md
│   └── VERIFICATION_REPORT.md
├── probes/
│   ├── fs-api/
│   ├── toctou/
│   └── broken-pipe/
└── dist/
    ├── README.md
    ├── SHA256SUMS.txt
    └── bin/cjdu.exe
```

`target/` 是可重新生成的构建目录，不属于必要交付内容。`probes/` 保存 API 证据，不参与正式 `cjdu` 的运行。

## 3. 关键工程决定

- MVP 只扫描一个路径，默认 `.`；没有复制 GNU `du` 的大量参数。
- 统计普通文件的 apparent/logical bytes，不声称统计 allocated blocks。
- 使用同步递归，不为每个文件创建仓颉线程，也不预建 worker pool。
- CLI 把 argv 转成 `CliOptions`；扫描函数不读取原始 argv，也不直接输出诊断。
- 目录自身的 `FileInfo.size` 不参与累计，避免与自行递归重复计算。
- 符号链接不跟随；硬链接暂不去重。
- 一个子项失败后继续扫描独立子项；部分结果写 stdout，原因写 stderr，最终退出 1。
- 大小相加前检查 `Int64.Max`，不允许环绕或负数结果。
- 正常输出与诊断分流，退出码只保留 0、1、2 三类稳定含义。

用户可见契约见 [`../DESIGN.md`](../DESIGN.md)。

## 4. 已验证仓颉 API

正式实现使用并完成本机编译/运行验证的接口包括：

- `main(args: Array<String>): Int64`；
- `std.argopt.parseArguments`、`ArgumentSpec`、`ArgumentMode`、`ArgumentParseException`；
- `ParsedArguments.options.keys()`、`ParsedArguments.nonOptions`；
- `std.fs.Path`、`FileInfo`、`Directory.readFrom`、`FSException`；
- `FileInfo.isRegular()`、`isDirectory()`、`isSymbolicLink()`、`size`；
- `std.collection.ArrayList`；
- `Int64.Max`；
- `println`、`eprintln`；
- `std.unittest` 和测试宏。

测试夹具还实际编译运行了 `Directory.createTemp`、`File(Path, Write)`、`File.close`、`remove(Path)` 和递归清理；这些 API 不进入产品扫描路径。

精确探针、官方 1.0.5 来源和平台实验见 [`API_VERIFICATION.md`](API_VERIFICATION.md)。

## 5. 失败实验和调整

| 原方案 | 实际失败 | 调整 |
|---|---|---|
| 由 `std.argopt` 处理所有非法 argv | 空字符串参数触发内部 `IndexOutOfBoundsException` | 进入解析器前显式拒绝空参数 |
| `ArgumentSpec` 回调修改外层局部布尔变量 | 编译器报 `lambda capturing mutable variables needs to be called directly` | 使用无回调规格，遍历 `ParsedArguments.options.keys()` |
| 按文档文字把 `FileInfo.size` 直接解释为 allocated blocks | Windows 稀疏文件返回逻辑长度，与 `File.length` 相同 | MVP 明确只承诺当前平台的 apparent size |
| 累计目录的 `FileInfo.size` | 当前平台目录 size 已包含目录树内容 | 只枚举目录并累计普通文件 |
| 宣称 Windows 支持任意 Unicode argv | 中文路径参数在进入 `main` 前触发 `Invalid unicode scalar value` | 写入明确平台限制；仅确认 ASCII 父路径中的中文子项可枚举 |
| 把裸 SDK 工具描述为无依赖单文件 | PE 导入表含仓颉运行时 DLL | 分发说明要求加载兼容 SDK 运行环境 |
| 依靠枚举时的 `FileInfo` 在稍后仍然有效 | 删除已枚举文件后再次读取元数据触发 `FSException` | 每个子项在实际读取处单独捕获并汇总失败 |
| 把 broken pipe 当成未经平台限定的固定异常 | Windows 1.0.5 的 `println` 探针在读端关闭后仍退出 0 | 只记录该环境观察，POSIX 和其他输出 API 保持待验证 |

## 6. 构建结果

执行：

```powershell
cjpm build -o cjdu
```

实际结果：

```text
cjpm build success
```

产物：`target\release\bin\cjdu.exe`。

## 7. 测试结果

执行仓颉单元测试：

```powershell
cjpm test
```

实际结果：5 个通过，0 个失败，`cjpm test success`。新增测试会在目录枚举后删除文件，验证正式扫描边界把该竞态记录为局部失败。

执行 Windows 进程级测试：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1
```

实际结果：

```text
Smoke summary: passed=44 failed=0 skipped=2
```

两个跳过项分别是当前 SDK 已复现的“直接非 ASCII argv”，以及当前会话无权创建的普通文件符号链接。脚本把它们作为已知边界报告，而不是伪装成成功。ASCII 父目录中的中文子文件名和 Windows 目录联接测试已经通过。

最终压力检查的实测结果为：80 层目录返回准确合计，约 262 ms；5000 个一字节文件返回准确合计，约 57 ms。时间只记录本机现象，不构成性能承诺。

运行时前提检查在只保留 Windows 系统目录的 `PATH` 下启动分发产物，复现退出状态 `0xC0000135`；说明缺少仓颉运行时 DLL 时，程序入口不会执行。

另外把 `cjpm.toml`、`cjpm.lock` 和 `src/` 复制到仓库内的全新临时目录，重新执行构建、5 个测试和 `--version`；三步均通过，随后删除该临时目录。这表明正式源码不依赖原工作区的 `target/` 缓存或探针产物。

## 8. 实际运行示例

```powershell
dist\bin\cjdu.exe D:\ZSY\cangjie-cli-tool-research\cjdu\src\main.cj
```

本次运行：

```text
1168<TAB>D:\ZSY\cangjie-cli-tool-research\cjdu\src\main.cj
exit=0
```

```powershell
dist\bin\cjdu.exe -h D:\ZSY\cangjie-cli-tool-research\cjdu\src
```

本次运行：

```text
9.6 KiB<TAB>D:\ZSY\cangjie-cli-tool-research\cjdu\src
exit=0
```

缺失路径不产生 stdout 数字，stderr 保留路径与底层原因，退出 1。

## 9. 已知限制

- 只完成 Windows x64 + Cangjie 1.0.5 交付验证。
- 直接非 ASCII argv 在当前 Windows 运行时失败；该异常发生在 `main` 之前。
- Windows 目录联接已验证不跟随；普通文件符号链接和 Linux 链接仍待验证。
- 不支持 allocated blocks、硬链接去重、多路径、深度限制、逐目录输出和完整 GNU 参数。
- 同步递归已验证到 80 层；更深目录的栈空间和平台路径上限仍未声明。
- 不提供目录快照；“枚举后删除”会形成可见的局部失败，并已纳入单元测试。

## 10. 干净环境复现

前提：Windows x64，安装 Cangjie SDK/cjpm 1.0.5，并加载 SDK 的 `envsetup.ps1`。

```powershell
cd <交付目录>\cjdu
cjc --version
cjpm --version
cjpm build -o cjdu
cjpm test
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\smoke.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\stress.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\runtime-prerequisite.ps1
.\target\release\bin\cjdu.exe --version
.\target\release\bin\cjdu.exe -h .
```

预期版本为 1.0.5，构建成功，单元测试 5/5 通过，smoke tests 为 44 通过、0 失败、2 个已知边界跳过，压力检查通过，version 输出 `cjdu 0.1.0`。

若只运行已构建产物，仍需让仓颉 1.0.5 的运行时 DLL 位于 `PATH`。原始发行包的 `dist\bin\cjdu.exe` 及其 `dist/SHA256SUMS.txt` 校验和文件不随本 skill 交付；本报告保留历史验证结果。重新构建发行包时，应为实际交付的二进制重新生成 SHA-256。
