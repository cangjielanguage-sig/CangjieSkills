package cjtop

import std.collection.*
import std.convert.*
import std.sort.*

public class ProcessView {
    public let pid: Int64
    public let command: String
    public let state: String
    public let cpuPercent: Float64
    public let memoryPercent: Float64
    public let rssKiB: Int64
    public let commandLine: String

    public init(pid: Int64, command: String, state: String, cpuPercent: Float64, memoryPercent: Float64, rssKiB: Int64, commandLine: String) {
        this.pid = pid
        this.command = command
        this.state = state
        this.cpuPercent = cpuPercent
        this.memoryPercent = memoryPercent
        this.rssKiB = rssKiB
        this.commandLine = commandLine
    }
}

public class SampleResult {
    public let views: ArrayList<ProcessView>
    public let skipped: Int64
    public let cpuUserPercent: Float64
    public let cpuSystemPercent: Float64
    public let cpuIdlePercent: Float64
    public let memory: MemoryReading
    public let running: Int64
    public let sleeping: Int64
    public let stopped: Int64
    public let zombie: Int64
    public let other: Int64

    public init(views: ArrayList<ProcessView>, skipped: Int64, cpuUserPercent: Float64,
        cpuSystemPercent: Float64, cpuIdlePercent: Float64, memory: MemoryReading,
        running: Int64, sleeping: Int64, stopped: Int64, zombie: Int64, other: Int64) {
        this.views = views
        this.skipped = skipped
        this.cpuUserPercent = cpuUserPercent
        this.cpuSystemPercent = cpuSystemPercent
        this.cpuIdlePercent = cpuIdlePercent
        this.memory = memory
        this.running = running
        this.sleeping = sleeping
        this.stopped = stopped
        this.zombie = zombie
        this.other = other
    }
}

func comparePid(left: ProcessView, right: ProcessView): Ordering {
    return left.pid.compare(right.pid)
}

func compareCpu(left: ProcessView, right: ProcessView): Ordering {
    let byCpu = right.cpuPercent.compare(left.cpuPercent)
    if (byCpu == Ordering.EQ) {
        return comparePid(left, right)
    }
    return byCpu
}

func compareMemory(left: ProcessView, right: ProcessView): Ordering {
    let byMemory = right.rssKiB.compare(left.rssKiB)
    if (byMemory == Ordering.EQ) {
        return comparePid(left, right)
    }
    return byMemory
}

public func calculateSample(previous: ProcSnapshot, current: ProcSnapshot, sortField: SortField, limit: Int64): SampleResult {
    if (current.cpu.total <= previous.cpu.total) {
        throw IllegalArgumentException("aggregate CPU ticks did not increase between samples")
    }
    let totalDelta = current.cpu.total - previous.cpu.total
    let previousByPid = HashMap<Int64, ProcessReading>()
    for (process in previous.processes) {
        previousByPid.add(process.pid, process)
    }

    let views = ArrayList<ProcessView>()
    var skipped = previous.skipped + current.skipped
    var running: Int64 = 0
    var sleeping: Int64 = 0
    var stopped: Int64 = 0
    var zombie: Int64 = 0
    var other: Int64 = 0
    for (process in current.processes) {
        if (process.state == "R") {
            running = running + 1
        } else if (process.state == "S" || process.state == "D" || process.state == "I") {
            sleeping = sleeping + 1
        } else if (process.state == "T" || process.state == "t") {
            stopped = stopped + 1
        } else if (process.state == "Z") {
            zombie = zombie + 1
        } else {
            other = other + 1
        }
        match (previousByPid.get(process.pid)) {
            case Some(old) =>
                if (old.startTime != process.startTime || process.cpuTicks < old.cpuTicks) {
                    skipped = skipped + 1
                    continue
                }
                let processDelta = process.cpuTicks - old.cpuTicks
                let cpuPercent = Float64(processDelta) * 100.0 / Float64(totalDelta)
                let memoryPercent = if (process.rssKiB >= 0) {
                    Float64(process.rssKiB) * 100.0 / Float64(current.memory.totalKiB)
                } else {
                    -1.0
                }
                views.add(ProcessView(process.pid, process.command, process.state, cpuPercent, memoryPercent, process.rssKiB, process.commandLine))
            case None => skipped = skipped + 1
        }
    }

    match (sortField) {
        case SortField.Cpu => sort(views, by: compareCpu, stable: true)
        case SortField.Memory => sort(views, by: compareMemory, stable: true)
        case SortField.Pid => sort(views, by: comparePid, stable: true)
    }
    while (views.size > limit) {
        views.remove(at: views.size - 1)
    }
    let userDelta = max(current.cpu.user - previous.cpu.user, 0)
    let systemDelta = max(current.cpu.system - previous.cpu.system, 0)
    let idleDelta = max(current.cpu.idle - previous.cpu.idle, 0)
    return SampleResult(
        views,
        skipped,
        Float64(userDelta) * 100.0 / Float64(totalDelta),
        Float64(systemDelta) * 100.0 / Float64(totalDelta),
        Float64(idleDelta) * 100.0 / Float64(totalDelta),
        current.memory,
        running, sleeping, stopped, zombie, other
    )
}

public func formatCpu(value: Float64): String {
    return value.format(".2")
}

public func formatOptionalPercent(value: Float64): String {
    return if (value >= 0.0) { formatCpu(value) } else { "-" }
}

public func formatOptionalKiB(value: Int64): String {
    return if (value >= 0) { value.toString() } else { "-" }
}

public func displayCommand(command: String): String {
    // Keep the table one-process-per-line even when a process changes comm to
    // contain control characters. This is display sanitization, not shell escaping.
    return command.replace("\n", "?").replace("\r", "?").replace("\t", "?")
        .replace("\u{1b}", "?").replace("\u{9b}", "?").replace("\u{8}", "?")
        .replace("\u{7}", "?").replace("\u{c}", "?").replace("\u{b}", "?")
}

public func printSample(sample: SampleResult, index: Int64, total: Int64, showCmdline: Bool, noClear: Bool): Unit {
    if (!noClear) {
        // A deliberately small display protocol: cursor home, then clear screen.
        // Users redirecting output should select --batch or --no-clear.
        // print/println are buffered when stdout is redirected. Flush the
        // frame marker so a live monitor remains observable before exit.
        print("\u{1b}[H\u{1b}[2J", flush: true)
        println("cjtop - refresh ${index}")
    } else if (total == 0) {
        if (index > 1) {
            println("")
        }
        println("Sample ${index}")
    } else if (total > 1) {
        if (index > 1) {
            println("")
        }
        println("Sample ${index}/${total}")
    }
    println("%Cpu(s): ${formatCpu(sample.cpuUserPercent)} us, ${formatCpu(sample.cpuSystemPercent)} sy, ${formatCpu(sample.cpuIdlePercent)} id")
    println("MiB Mem : ${formatCpu(Float64(sample.memory.totalKiB) / 1024.0)} total, ${formatCpu(Float64(sample.memory.freeKiB) / 1024.0)} free, ${formatCpu(Float64(sample.memory.usedKiB) / 1024.0)} used, ${formatCpu(Float64(sample.memory.buffCacheKiB) / 1024.0)} buff/cache, ${formatCpu(Float64(sample.memory.availableKiB) / 1024.0)} avail")
    let totalTasks = sample.running + sample.sleeping + sample.stopped + sample.zombie + sample.other
    println("Tasks: ${totalTasks} total, ${sample.running} running, ${sample.sleeping} sleeping, ${sample.stopped} stopped, ${sample.zombie} zombie, ${sample.other} other")
    println("PID S CPU% MEM% RSS_KiB COMMAND")
    for (process in sample.views) {
        let shownCommand = if (showCmdline) { process.commandLine } else { process.command }
        println("${process.pid} ${process.state} ${formatCpu(process.cpuPercent)} ${formatOptionalPercent(process.memoryPercent)} ${formatOptionalKiB(process.rssKiB)} ${displayCommand(shownCommand)}")
    }
    // Make the complete frame observable immediately, including when stdout
    // is redirected and the monitor is later stopped by an external signal.
    print("", flush: true)
}
