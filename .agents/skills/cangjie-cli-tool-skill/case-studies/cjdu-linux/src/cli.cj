package cjdu

import std.argopt.*

public class CliOptions {
    public let valid: Bool
    public let errorMessage: String
    public let path: String
    public let humanReadable: Bool
    public let showHelp: Bool
    public let showVersion: Bool

    public init(valid: Bool, errorMessage: String, path: String, humanReadable: Bool,
        showHelp: Bool, showVersion: Bool) {
        this.valid = valid
        this.errorMessage = errorMessage
        this.path = path
        this.humanReadable = humanReadable
        this.showHelp = showHelp
        this.showVersion = showVersion
    }
}

func invalidOptions(message: String): CliOptions {
    return CliOptions(false, message, ".", false, false, false)
}

public func parseOptions(args: Array<String>): CliOptions {
    for (argument in args) {
        if (argument.isEmpty()) {
            return invalidOptions("empty arguments are not supported")
        }
    }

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
        for (name in parsed.options.keys()) {
            if (name == "h" || name == "human-readable") {
                humanReadable = true
            } else if (name == "help") {
                showHelp = true
            } else if (name == "version") {
                showVersion = true
            }
        }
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

        var path = "."
        if (parsed.nonOptions.size == 1) {
            path = parsed.nonOptions[0]
        }
        return CliOptions(true, "", path, humanReadable, showHelp, showVersion)
    } catch (e: ArgumentParseException) {
        return invalidOptions(e.message)
    }
}

public func formatSize(size: Int64, humanReadable: Bool): String {
    if (!humanReadable) {
        return "${size}"
    }
    let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    var unitIndex: Int64 = 0
    var divisor: Int64 = 1
    while (unitIndex < 5 && size >= divisor * 1024) {
        divisor = divisor * 1024
        unitIndex = unitIndex + 1
    }
    if (unitIndex == 0) {
        return "${size} B"
    }
    var whole = size / divisor
    var tenths = ((size % divisor) * 10 + divisor / 2) / divisor
    if (tenths == 10) {
        whole = whole + 1
        tenths = 0
    }
    if (tenths == 0) {
        return "${whole} ${units[unitIndex]}"
    }
    return "${whole}.${tenths} ${units[unitIndex]}"
}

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
