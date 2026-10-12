# 日志采集与高频错误

## 保留失败退出码

PowerShell（以下为 cjpm 示例；cjc 可替换成原编译命令并加 `-V`）：

```powershell
cjpm build -V *> build-diagnose.log
$buildExit = $LASTEXITCODE
Get-Content build-diagnose.log
Write-Output "build exit code: $buildExit"
```

Bash：

```bash
if cjpm build -V > build-diagnose.log 2>&1; then
    build_exit=0
else
    build_exit=$?
fi
cat build-diagnose.log
printf 'build exit code: %s\n' "$build_exit"
```

在原命令中保留成员、target 和 profile。选择未使用的日志路径，避免覆盖用户证据。Bash 使用条件语句可在 `set -e` 下继续采集失败状态；自动化脚本完成日志处理后，应以保存的退出码退出。管道末尾 `tee` 的退出码不一定是编译器退出码；Bash 若使用管道要立即取 `PIPESTATUS[0]`，并处理 `errexit`/`pipefail`。cjc 支持时可选 `--diagnostic-format=noColor` 或 `json`，但 cjpm 前后可能夹杂文本，不把整份日志作为一个 JSON 文档解析。

检索 `error`、`warning`、`note`、`failed`、文件行列、`cjc`、`ld`、`lld`，保留多行诊断和相邻上下文。日志中出现 success 字样不能替代退出码与新产物检查。失败不能靠运行旧产物验证。

## 模式表

关键词是常见线索，不保证各 SDK 的原文完全一致。

| 阶段/线索 | 应检查的证据 | 修复与复验 |
| --- | --- | --- |
| 命令未找到 / unknown option | 当前 shell 的命令查找结果、PATH、版本、help | 命令缺失时修复环境；未知选项先按当前工具 help 修正参数，仅确认环境不一致时重新加载 SDK |
| 配置解析失败 | 首个 TOML 行列、重复字段、表作用域、该版本手册 | 修复具体键/作用域，保留已有选项和 workspace，不整份重写 |
| failed to run build script / pre-build / post-build | 主日志提示的实际 `script-log`、对应模块 `build.cj`、脚本编译诊断和外部命令退出码 | 读取重定向日志定位失败阶段；修复脚本或其依赖后通过原入口验证，不以 `--skip-script` 代替修复 |
| `no '.cj' file` | `src-dir`、当前包和父包目录是否直接有源码、日志所指目录 | 按包管理规则调整目录或补正确包声明，确认子包重新参与构建 |
| `cyclic dependency` | 报错包链与每条 import | 删除未使用导入或下移公共定义，不能添加反向依赖遮掩环 |
| `can not find dependencies` / package not found | 直接依赖、test/script 作用域、target 条件、锁文件、下载日志 | 修正可见性/路径/版本；网络认证失败先解决访问，不能把下载故障改成源码问题 |
| `.cjo` 不存在或版本不兼容 | `--import-path` 实际目录、包/模块名、产物 SDK 和 target | 在匹配 SDK 下重建依赖或修正路径；`-L` 不解决 `.cjo` 查找 |
| parser / unexpected token | 第一条语法诊断前后的完整声明，package/import 次序、括号和语法文档 | 先修语法根因后复编译，避免同时追逐后面的类型级联 |
| undeclared / inaccessible / ambiguous | 声明位置、import、可见性、重名、平台条件 | 明确正确符号和 import，按文档调整访问或别名 |
| type mismatch / cannot infer / no matching overload | 实参类型、候选签名、泛型约束、Option、尾表达式、所有 return 路径 | 采用文档支持的转换/分支/参数写法，不用强制转换掩盖不兼容 |
| deprecated / API removed | 目标版本告警、原 API 与迁移文档、平台限制 | 替换调用并验证行为；检查告警消失及替代接口结果，禁用警告不算迁移 |
| undefined reference / unresolved symbol / cannot find library | `-V` 中实际链接命令、库路径和顺序、导出符号、静态/动态配置 | 对齐声明/实现及库版本，补匹配的库；不要把链接错误当成缺少 import |
| incompatible / wrong format / architecture | 每个库的目标架构/ABI、SDK、链接器和 sysroot | 重建或选择正确目标库，不能混用宿主与设备二进制 |
| 运行时 DLL/shared library not found | 编译已成功、运行退出码、PATH/加载路径/rpath | 用匹配 SDK 环境和部署库再运行；`-L` 不影响运行期搜索 |
| illegal instruction / exec format | 产物 target、CPU 选项、运行设备架构 | 到匹配设备运行或重新编译，不能继续当作语法问题 |
| internal compiler error / crash | 最小源码、版本、完整命令、缓存对照、堆栈 | 在新输出目录复现并缩减；保留证据，不能声称重装即可解决 |

## 脚本日志与缓存对照

构建脚本可能先编译再执行 pre/post-build；其 stdout/stderr 可重定向到脚本缓存目录内的 `script-log`。以当前日志给出的路径为准，不能只检查项目根目录的日志文件，也不能假定依赖模块与主模块共用日志。读取脚本后检查生成文件、外部工具、工作目录和退出码。`--skip-script` 仅用于已确认不会破坏输入条件的临时定位，最终验证必须恢复正常脚本流程。

`script-log` 可能追加历史输出。重建前记录已知日志的大小与修改时间，重建后区分追加、截断或重新生成，只分析本轮对应内容；首次定位时结合命令、模块和时间核对归属。不能把修复前遗留的错误文字当成本轮失败，判定仍需结合本轮退出码与产物。

包依赖修改后若仍报告旧 import，先确认实际源码路径，并检查 CLI/profile 和透传参数是否仍开启增量。保留日志、使用新的输出目录并关闭两层增量进行对照，可避免先删除证据。

确需 `cjpm clean` 时，读取 manifest/workspace、原命令的 `--target-dir` 及当前版本 `clean --help`，解析实际清理目录为绝对路径。核对目录是否专用于此次构建、是否含需保留的内容以及 `build.cj` 的 pre-clean 行为，再按工具支持的方式指定已确认目录。TOML 中的 `target-dir` 可指向工程外；在工程内执行命令不能限制删除范围。不能确认归属时不执行 clean，继续在新目录验证。

## 替代写法与迁移记录

可用以下结构记录一项修复：旧符号/签名及报错 → 对应版本的替代符号/签名 → import 和调用变化 → 返回值/副作用/异常差异 → 本次重建和测试结果。没有版本文档依据时标注“待确认”，不生成看似确定的替代 API。

例如返回 `Option<T>` 的替代 API 不能直接赋给 `T`；应按仓库 Option 文档用 `match` 或合法的模式处理成功/缺失分支，并验证缺失值行为。返回 `Unit` 的原地操作不能替换成返回新集合的表达式而保持原赋值逻辑不变。具体代码以实际 API 签名为准。
