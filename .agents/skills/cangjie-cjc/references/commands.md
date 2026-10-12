# 基础编译与选项

以下命令用于已完成 SDK 环境配置的终端。选项以当前版本 `cjc --help` 和仓库[原始编译选项](../../cangjie-original-docs/kernel/source_zh_cn/Appendix/compile_options.md)为准。

## 单文件首次编译运行

在空目录创建 `main.cj`，不需要 cjpm 配置或显式 package：

```cangjie
main() {
    println("Hello, World!")
}
```

Linux/macOS：

```bash
cjc main.cj -o hello && ./hello
```

Windows PowerShell：

```powershell
cjc main.cj -o hello.exe
if ($LASTEXITCODE -eq 0) { .\hello.exe }
```

预期打印 `Hello, World!`，运行退出码为 0。先检查目标文件是否存在，保留已有内容，不能覆盖用户源码。默认输出名随平台不同，示例显式命名以避免歧义。

## 常用选项

| 目的 | 选项 | 使用要点 |
| --- | --- | --- |
| 输出文件 | `-o <file>` | 含空格的路径用当前 shell 的引号 |
| 输出目录 | `--output-dir <dir>` | 与 `-o` 一起使用时 `-o` 必须为相对路径，最终产物位于该目录下 |
| 编译同一包 | `-p <dir>` | 目录内 `.cj` 属于同一包；不是递归构建整个 cjpm 工程 |
| 产物类型 | `--output-type=exe/staticlib/dylib` | 三者择一；可执行入口需要 main，库按平台确定文件名/扩展名 |
| 调试 | `-g -O0` | 原始手册要求调试配合 O0；不用高优化结果诊断源码断点 |
| 优化 | `-O0`、`-O1`、`-O2`、`-Os`、`-Oz` | 按版本支持选择；优化等级不修复语法或类型错误 |
| AST 导入 | `--import-path <dir>` | 查找 `.cjo`；与 `CANGJIE_PATH` 对应，显式选项优先 |
| 库搜索目录 | `-L <dir>` | 查找 native 静态/动态库；不会替代 `.cjo` 导入路径 |
| 链接库 | `-l <name>` | 对 `libfoo.a/libfoo.so` 等库用 `foo`，不是完整文件路径 |
| 动态仓颉库 | `--dy-std`，以及目标版本需要的 `--dy-libs` | 旧版手册要求同时指定；若目标 SDK 将 `--dy-libs` 标为废弃，核对该版本语义后调整，并验证消费端运行及动态依赖 |
| 条件编译 | `--cfg <value>` | 核对项目条件定义；不能拿条件屏蔽代替缺失 API 迁移 |
| 详细日志 | `-V` / `--verbose` | 大写 V 为日志，小写 v 为版本 |
| 诊断格式 | `--diagnostic-format=noColor/json` | 检查当前版本支持；cjpm 日志不一定整段都是 JSON |
| 错误上限 | `--error-count-limit all` | 默认可能截断错误，用于补充完整诊断 |
| 中间文件 | `--save-temps <dir>` | 先创建目录；确有链接/后端问题时保留，不作为默认构建选项 |

## 包与库示例

`log/printer.cj` 声明 `package log` 和公开函数，`main.cj` 通过 `import log.*` 使用。先编译库，再编译消费端：

```bash
cjc -p log --output-type=staticlib -o liblog.a && cjc main.cj liblog.a -o hello
```

两个步骤分别检查退出码。复杂模块应分别保留 `.cjo` 和匹配的库产物；调整模块名或输出目录后重新核对实际目录结构。不要把 `.cjo` 当成链接库，也不要只提供 `.a/.so/.dll` 就认定仓颉 import 能解析。

需要 `import testmodule.log.*` 时，先核对库源码的完整 package 声明及实际 `.cjo` 位置，再设置 `--import-path`。维护使用 `--module-name` 的旧命令时，查目标 SDK 对该选项的支持与语义；若诊断标为 deprecated，依据该版本说明迁移，并用消费端重建验证，不能假定它会自动补全包名前缀。

`--static-std` 与 `--dy-libs`、`--dy-std` 与 `--static-libs` 不能混用；具体组合核对原始手册。`--static`、LTO、运行时 rpath 等有平台限制，不把某平台的配置复制到所有平台。

链接期 `-L` 不配置运行期加载路径。SDK 环境脚本通常只配置 SDK 自身运行库，项目生成的动态库目录也需可被加载器找到。Linux/macOS 分别使用 `LD_LIBRARY_PATH`/`DYLD_LIBRARY_PATH` 或项目 rpath，Windows 使用 PATH；保留已有运行库配置。例如在 Linux 当前目录存放消费程序和动态库时，可仅为本次运行补充搜索目录：

```bash
LD_LIBRARY_PATH="$PWD${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ./hello
```

替换为实际项目库目录，只在编译成功后执行。构建机绝对 rpath 不适合作为跨机器部署路径。
