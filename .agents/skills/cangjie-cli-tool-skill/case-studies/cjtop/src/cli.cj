package cjtop

import std.argopt.*
import std.convert.*

public enum SortField {
    | Cpu
    | Memory
    | Pid
}

public func sortFieldName(field: SortField): String {
    match (field) {
        case SortField.Cpu => "cpu"
        case SortField.Memory => "memory"
        case SortField.Pid => "pid"
    }
}

public class CliOptions {
    public let valid: Bool
    public let errorMessage: String
    public let iterations: Int64
    public let intervalMs: Int64
    public let limit: Int64
    public let sortField: SortField
    public let showHelp: Bool
    public let showVersion: Bool
    public let showCmdline: Bool
    public let noClear: Bool

    public init(valid: Bool, errorMessage: String, iterations: Int64, intervalMs: Int64, limit: Int64,
        sortField: SortField, showHelp: Bool, showVersion: Bool, showCmdline: Bool, noClear: Bool) {
        this.valid = valid
        this.errorMessage = errorMessage
        this.iterations = iterations
        this.intervalMs = intervalMs
        this.limit = limit
        this.sortField = sortField
        this.showHelp = showHelp
        this.showVersion = showVersion
        this.showCmdline = showCmdline
        this.noClear = noClear
    }
}

func invalidOptions(message: String): CliOptions {
    return CliOptions(false, message, 0, 1000, 20, SortField.Cpu, false, false, false, false)
}

func parseBounded(name: String, raw: String, minimum: Int64, maximum: Int64): Int64 {
    try {
        let value = Int64.parse(raw)
        if (value < minimum || value > maximum) {
            throw IllegalArgumentException("--${name} must be between ${minimum} and ${maximum}")
        }
        return value
    } catch (e: IllegalArgumentException) {
        if (e.message.startsWith("--")) {
            throw e
        }
        throw IllegalArgumentException("--${name} requires an integer between ${minimum} and ${maximum}")
    }
}

func optionOccurrenceCount(args: Array<String>, name: String): Int64 {
    var count: Int64 = 0
    let exact = "--${name}"
    let assigned = "--${name}="
    for (argument in args) {
        if (argument == exact || argument.startsWith(assigned)) {
            count = count + 1
        }
    }
    return count
}

public func parseOptions(args: Array<String>): CliOptions {
    for (argument in args) {
        if (argument.isEmpty()) {
            return invalidOptions("empty arguments are not supported")
        }
    }
    for (name in ["iterations", "interval-ms", "limit", "sort", "help", "version", "show-cmdline", "batch", "no-clear"]) {
        if (optionOccurrenceCount(args, name) > 1) {
            return invalidOptions("--${name} may be specified only once")
        }
    }
    let specs = [
        ArgumentSpec.Long("iterations", ArgumentMode.RequiredValue),
        ArgumentSpec.Long("interval-ms", ArgumentMode.RequiredValue),
        ArgumentSpec.Long("limit", ArgumentMode.RequiredValue),
        ArgumentSpec.Long("sort", ArgumentMode.RequiredValue),
        ArgumentSpec.Long("help", ArgumentMode.NoValue),
        ArgumentSpec.Long("version", ArgumentMode.NoValue),
        ArgumentSpec.Long("show-cmdline", ArgumentMode.NoValue),
        ArgumentSpec.Long("batch", ArgumentMode.NoValue),
        ArgumentSpec.Long("no-clear", ArgumentMode.NoValue)
    ]
    try {
        let parsed = parseArguments(args, specs)
        if (parsed.nonOptions.size > 0) {
            return invalidOptions("this command does not accept positional arguments")
        }
        // Zero is internal-only and means run until externally interrupted.
        var iterations: Int64 = 0
        var intervalMs: Int64 = 1000
        var limit: Int64 = 20
        var sortField = SortField.Cpu
        var showHelp = false
        var showVersion = false
        var showCmdline = false
        var noClear = false

        for ((name, value) in parsed.options) {
            if (name == "help") {
                showHelp = true
            } else if (name == "version") {
                showVersion = true
            } else if (name == "show-cmdline") {
                showCmdline = true
            } else if (name == "batch" || name == "no-clear") {
                noClear = true
            } else {
                if (name == "iterations") {
                    iterations = parseBounded(name, value, 1, 100)
                } else if (name == "interval-ms") {
                    intervalMs = parseBounded(name, value, 100, 60000)
                } else if (name == "limit") {
                    limit = parseBounded(name, value, 1, 1000)
                } else if (name == "sort") {
                    if (value == "cpu") {
                        sortField = SortField.Cpu
                    } else if (value == "memory") {
                        sortField = SortField.Memory
                    } else if (value == "pid") {
                        sortField = SortField.Pid
                    } else {
                        return invalidOptions("--sort must be cpu, memory, or pid")
                    }
                }
            }
        }
        if (showHelp && showVersion) {
            return invalidOptions("--help and --version cannot be used together")
        }
        if ((showHelp || showVersion) && parsed.options.size > 1) {
            return invalidOptions("--help and --version cannot be combined with sampling options")
        }
        return CliOptions(true, "", iterations, intervalMs, limit, sortField, showHelp, showVersion, showCmdline, noClear)
    } catch (e: ArgumentParseException) {
        return invalidOptions(e.message)
    } catch (e: IllegalArgumentException) {
        return invalidOptions(e.message)
    }
}

public func printHelp(): Unit {
    println("Usage: cjtop [OPTIONS]")
    println("")
    println("Continuously show Linux process snapshots from /proc.")
    println("CPU% is a share of total machine CPU time, not GNU top's per-core scale.")
    println("")
    println("Options:")
    println("  --iterations N       Stop after N snapshots (1..100); default continuous")
    println("  --interval-ms N      Sampling interval, default 1000 (100..60000)")
    println("  --limit N            Maximum rows per snapshot, default 20 (1..1000)")
    println("  --sort FIELD         cpu, memory, or pid; default cpu")
    println("  --show-cmdline       Show process argv instead of the short command name")
    println("  --batch              Append snapshots without ANSI screen clearing")
    println("  --no-clear           Same output mode as --batch")
    println("  --help               Show this help and exit")
    println("  --version            Show version and exit")
}

public func printVersion(): Unit {
    println("cjtop 0.2.0")
}
