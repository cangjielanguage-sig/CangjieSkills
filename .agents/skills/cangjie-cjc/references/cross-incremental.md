# 交叉与增量编译

依据：[cjc 编译选项](../../cangjie-original-docs/kernel/source_zh_cn/Appendix/compile_options.md)中的 `--target`、`--toolchain`、`--sysroot`、增量编译，以及 [cjpm 手册](../../cangjie-original-docs/tools/source_zh_cn/cmd-tools/cjpm_manual.md)的 `build`、`target`。通用手册中的平台支持表不能证明某 HarmonyOS SDK 支持同样的组合。

## 交叉编译

先列出宿主 OS/架构、目标 triple、输出类型、SDK 版本、目标标准库和运行时、sysroot、链接器以及第三方库的架构/ABI。SDK 必须能在宿主运行并提供所需目标支持；仅添加 `--target` 不会安装目标工具链。

以下是 **Bash 参数模板**，先用 SDK 文档/现有成功构建命令填入变量，再执行：

```bash
cjc main.cj --target "$targetTriple" --sysroot "$targetSysroot" -o "$targetOutput"
```

如果工具链目录不符合该 SDK 的 sysroot 搜索约定，依据实际布局显式指定：

```bash
cjc main.cj --target "$targetTriple" -B "$targetToolBin" -B "$targetCrtDir" -L "$targetLibDir" -o "$targetOutput"
```

`-B` 找工具和 C 运行时目标文件，`-L` 找链接库，`--import-path` 找目标仓颉包的 `.cjo`。这些路径不能互相替代。用 `-V` 核对实际调用的链接器与库，所有预编译依赖都必须匹配 target、ABI 和 SDK 兼容要求。

若链接器报告找不到 `crti.o/crtn.o` 或 libc，先从 `-V` 确认实际搜索路径。对于将目标 C 运行时存放在 `sysroot/usr/lib/<triple>` 的 SDK，可显式补充该目录；先检查目录和文件存在，再使用如下 PowerShell 参数模板：

```powershell
$targetLibDir = Join-Path $targetSysroot "usr/lib/$targetTriple"
cjc -p log --target $targetTriple --sysroot $targetSysroot -B $targetLibDir -L $targetLibDir --output-type=dylib -o liblog.so
```

其他 SDK 布局按其目标工具链说明配置，不直接套用这一路径。

对于 cjpm 工程，保留已有 `[target.<triple>]`、target 专用依赖和编译/链接配置，按该版本配置结构调整后执行 `cjpm build --target <triple> -V`，不要编造通用 TOML 键。对于 HAP/HAR，交给 `cangjie-hmos-build` 管理 DevEco/Hvigor 的目标配置，不在工程中硬塞宿主 SDK 路径。

构建成功后记录产物目标架构。只在兼容目标环境/设备上运行；不能在宿主直接运行交叉产物，动态库也不能直接执行。

## 两层增量编译

| 机制 | 启用方式 | 边界 |
| --- | --- | --- |
| cjpm 包级增量 | `cjpm build -i` | 原始手册说明基于源码分析；导入的二进制库变化时需要全量构建 |
| cjc 函数粒度增量 | `--incremental-compile --experimental` | 先确认目标版本支持及实验性要求；参考手册的缓存/日志位置为输出路径下 `.cached` |

不能把 `cjpm build -i` 描述为已启用 cjc 函数粒度增量。需要后者时，先检查当前 SDK 是否支持，再在已有 `compile-option` 中保留原选项并加入这两个参数，或直接调用 cjc：

```bash
cjc main.cj --incremental-compile --experimental -o hello
```

Windows 显式使用 `hello.exe`。首次运行建立缓存，之后保持输出路径、编译选项和环境一致再重建。检查该版本缓存日志中的复用/失效信息；修改一个函数后再次编译运行，确认输出反映新源码，再与全量结果比较。日志字段以 SDK 为准，缓存目录存在或第二次耗时缩短都不能单独证明增量结果正确。

SDK、target、ABI、导入库或关键选项变化后做全量对照：

1. 记录现有配置，检查命令行 `-i`、有效 `[profile.build] incremental` 以及 package/workspace/target 下透传的 `compile-option`、`override-compile-option`。取消包级增量，并暂时移除实际生效的 cjc `--incremental-compile`；`--experimental` 若被其他功能使用则保留。
2. 保持相同 SDK、target、条件编译和优化配置，在新建的独立输出目录编译，通过 `-V` 确认实际 cjc 命令没有增量选项。仅去掉 `-i` 或只换目录，不代表已经关闭两层增量。
3. 比较运行/测试结果，按任务需要恢复原增量配置，不覆盖期间的其他修改。

清理缓存前保留日志；`cjpm clean` 可删除 TOML 或 CLI 指定的工程外输出目录，还可能执行清理脚本。先解析实际输出目录的绝对路径、核对内容与归属、检查 `build.cj` 的清理行为；无法确认时用新目录对照，不执行清理。工作目录位于工程内不构成删除范围保证。
