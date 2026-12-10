package cjdu

// ============================================================================
// CLI 边界模块：argv → 结构化选项 + 大小格式化 + help/version 文本
// ============================================================================
// 设计要点：
//   • 解析层不直接写 stdout/stderr，返回带 valid/errorMessage 的结构，
//     由 main.cj 统一输出
//   • 业务扫描函数不读取原始 argv
//   • std.argopt 1.0.5 对空串 argv 会抛未分类的 IndexOutOfBoundsException，
//     进入解析器前必须先显式拒绝空串（见 docs/API_VERIFICATION.md）
// ============================================================================

import std.argopt.*

// 已解析选项的结构化结果。valid=false 时 main.cj 据 errorMessage 退出 2。
public class CliOptions {
    public let valid: Bool
    public let errorMessage: String
    public let path: String                // 用户输入的显示形式，不 canonicalize
    public let humanReadable: Bool
    public let showHelp: Bool
    public let showVersion: Bool

    public init(
        valid: Bool,
        errorMessage: String,
        path: String,
        humanReadable: Bool,
        showHelp: Bool,
        showVersion: Bool
    ) {
        this.valid = valid
        this.errorMessage = errorMessage
        this.path = path
        this.humanReadable = humanReadable
        this.showHelp = showHelp
        this.showVersion = showVersion
    }
}

// 构造一个"非法选项"结果。path 用 "." 占位——main.cj 在 showHelp/showVersion
// 分支前就 return，invalid 路径走的是退出 2 分支，path 不会被使用。
func invalidOptions(message: String): CliOptions {
    return CliOptions(false, message, ".", false, false, false)
}

// argv → CliOptions。
// 关键边界：std.argopt 1.0.5 对空串 argv 会抛未分类的 IndexOutOfBoundsException，
// 因此进入解析器前必须先显式拒绝空串参数。
public func parseOptions(args: Array<String>): CliOptions {
    for (argument in args) {
        // std.argopt 1.0.5 can throw an internal exception for an empty argv item.
        if (argument.isEmpty()) {
            return invalidOptions("empty arguments are not supported")
        }
    }

    // -h / --human-readable 用 Full 同时声明长短形式；help/version 仅长形式。
    // 曾尝试用 ArgumentSpec 的回调重载修改局部布尔变量，1.0.5 编译器报
    // "lambda capturing mutable variables needs to be called directly"，故改读 options.keys()。
    let specs = [
        ArgumentSpec.Full("human-readable", r'h', ArgumentMode.NoValue),
        ArgumentSpec.Long("help", ArgumentMode.NoValue),
        ArgumentSpec.Long("version", ArgumentMode.NoValue)
    ]

    try {
        let parsed = parseArguments(args, specs)
        var humanReadable = false
        var showHelp = false
        var showVersion = false
        // 遍历实际出现的选项名，构造布尔标志。
        for (name in parsed.options.keys()) {
            if (name == "h" || name == "human-readable") {
                humanReadable = true
            } else if (name == "help") {
                showHelp = true
            } else if (name == "version") {
                showVersion = true
            }
        }
        // 使用规则冲突检测，全部归为退出 2 的参数错误。
        if (parsed.nonOptions.size > 1) {
            return invalidOptions("expected at most one PATH")
        }
        if (showHelp && showVersion) {
            return invalidOptions("--help and --version cannot be used together")
        }
        if ((showHelp || showVersion) && humanReadable) {
            return invalidOptions("--human-readable cannot be combined with --help or --version")
        }
        if ((showHelp || showVersion) && parsed.nonOptions.size > 0) {
            return invalidOptions("PATH cannot be combined with --help or --version")
        }

        // 默认路径 "."；否则取第一个非选项操作数。
        var path = "."
        if (parsed.nonOptions.size == 1) {
            path = parsed.nonOptions[0]
        }
        return CliOptions(true, "", path, humanReadable, showHelp, showVersion)
    } catch (e: ArgumentParseException) {
        return invalidOptions(e.message)    // 未知选项、缺值等
    }
}

// 字节数 → 字符串。非人类可读为纯十进制；人类可读用 1024 进制 B/KiB/MiB/GiB/TiB/PiB。
// 一位小数，不保留无意义的 .0；用有边界的整数运算实现，不引入未经核验的格式化 API。
public func formatSize(size: Int64, humanReadable: Bool): String {
    if (!humanReadable) {
        return "${size}"
    }

    let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    var unitIndex: Int64 = 0
    var divisor: Int64 = 1
    // 选到能表示且不超过 PiB 的最大单位。
    while (unitIndex < 5 && size >= divisor * 1024) {
        divisor = divisor * 1024
        unitIndex = unitIndex + 1
    }

    if (unitIndex == 0) {
        return "${size} B"               // 不足 1 KiB，直接用 B
    }

    var whole = size / divisor
    // 四舍五入到一位小数：余数 *10 + 除数/2 再整除除数。
    var tenths = ((size % divisor) * 10 + divisor / 2) / divisor
    if (tenths == 10) {                  // 进位到下一整数
        whole = whole + 1
        tenths = 0
    }
    if (tenths == 0) {
        return "${whole} ${units[unitIndex]}"     // 不保留 .0
    }
    return "${whole}.${tenths} ${units[unitIndex]}"
}

// help 文本写 stdout（由 main.cj 在退出 0 前调用）。
public func printHelp(): Unit {
    println("Usage: cjdu [OPTIONS] [PATH]")
    println("")
    println("Sum the apparent size of regular files under PATH.")
    println("PATH defaults to the current directory. Symbolic links are not followed.")
    println("")
    println("Options:")
    println("  -h, --human-readable  Print sizes using powers of 1024")
    println("      --help            Show this help and exit")
    println("      --version         Show version and exit")
}

public func printVersion(): Unit {
    println("cjdu 0.1.0")
}
