package cjdu

// ============================================================================
// 入口模块：协调 argv 解析、扫描、输出与退出码。本身不含业务逻辑。
// ============================================================================
// 设计要点（见 DESIGN.md）：
//   • 正常结果走 stdout，诊断走 stderr
//   • 退出码只保留三类稳定含义：
//       0 = 完整成功，或正常显示 help/version
//       1 = 根路径失败 / 扫描不完整 / 大小溢出 / 不支持的对象类型
//       2 = 未知选项、参数冲突、空参数或路径超过一个
//   • 根路径失败直接向 CLI 边界传播，避免输出"看似有效的 0"
//   • 部分失败：stdout 仍输出成功部分合计，stderr 逐项说明，退出 1
// ============================================================================

import std.fs.*

main(args: Array<String>): Int64 {
    // 1. argv → 结构化选项。parseOptions 已在内部拦截空串（std.argopt 1.0.5 的边界）。
    let options = parseOptions(args)
    if (!options.valid) {
        eprintln("cjdu: argument error: ${options.errorMessage}")
        eprintln("Try 'cjdu --help' for more information.")
        return 2                       // 参数使用错误，统一退出 2
    }

    // 2. help / version 优先派发，不进入扫描路径。
    if (options.showHelp) {
        printHelp()
        return 0
    }
    if (options.showVersion) {
        printVersion()
        return 0
    }

    // 3. 扫描。rawPath 保留用户输入的显示形式，不 canonicalize。
    let rawPath = options.path
    try {
        let result = scanPath(rawPath)

        // 正常结果：唯一一行 SIZE<TAB>PATH 写 stdout。
        println("${formatSize(result.totalSize, options.humanReadable)}\t${rawPath}")

        // 部分失败：逐项写 stderr，保留 操作 + 对象 + 原因，便于定位。
        for (failure in result.failures) {
            eprintln("cjdu: cannot ${failure.operation} '${failure.path}': ${failure.cause}")
        }
        if (result.failures.size > 0) {
            eprintln("cjdu: scan incomplete: ${result.failures.size} item(s) failed")
            return 1                   // 有失败项 → 非完整成功，调用方必须看退出码
        }
        return 0
    } catch (e: FSException) {
        // 根路径不存在/不可读：不输出大小，只写 stderr，退出 1。
        eprintln("cjdu: cannot inspect '${rawPath}': ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        // 根对象类型不被支持（非普通文件/目录/符号链接）。
        eprintln("cjdu: cannot inspect '${rawPath}': ${e.message}")
        return 1
    }
}
