package cjtop

import std.collection.*
import std.convert.*
import std.fs.*

public class ProcessReading {
    public let pid: Int64
    public let command: String
    public let state: String
    public let cpuTicks: Int64
    public let startTime: Int64
    public let rssKiB: Int64
    public let commandLine: String

    public init(pid: Int64, command: String, state: String, cpuTicks: Int64, startTime: Int64, rssKiB: Int64, commandLine: String) {
        this.pid = pid
        this.command = command
        this.state = state
        this.cpuTicks = cpuTicks
        this.startTime = startTime
        this.rssKiB = rssKiB
        this.commandLine = commandLine
    }
}

func readOptionalCommandLine(path: Path, fallback: String): String {
    try {
        let value = readUtf8(path).replace("\u{0}", " ")
        if (value.isEmpty()) {
            return fallback
        }
        return value
    } catch (_: FSException) {
        return fallback
    } catch (_: IllegalArgumentException) {
        return fallback
    }
}

public class ProcSnapshot {
    public let cpu: CpuReading
    public let memory: MemoryReading
    public let processes: ArrayList<ProcessReading>
    public let skipped: Int64

    public init(cpu: CpuReading, memory: MemoryReading, processes: ArrayList<ProcessReading>, skipped: Int64) {
        this.cpu = cpu
        this.memory = memory
        this.processes = processes
        this.skipped = skipped
    }
}

public class MemoryReading {
    public let totalKiB: Int64
    public let freeKiB: Int64
    public let availableKiB: Int64
    public let usedKiB: Int64
    public let buffCacheKiB: Int64

    public init(totalKiB: Int64, freeKiB: Int64, availableKiB: Int64, buffCacheKiB: Int64) {
        if (totalKiB <= 0 || freeKiB < 0 || availableKiB < 0 || availableKiB > totalKiB || buffCacheKiB < 0) {
            throw IllegalArgumentException("meminfo contains invalid physical-memory values")
        }
        this.totalKiB = totalKiB
        this.freeKiB = freeKiB
        this.availableKiB = availableKiB
        this.usedKiB = totalKiB - availableKiB
        this.buffCacheKiB = buffCacheKiB
    }
}

public class CpuReading {
    public let user: Int64
    public let system: Int64
    public let idle: Int64
    public let total: Int64

    public init(user: Int64, system: Int64, idle: Int64, total: Int64) {
        this.user = user
        this.system = system
        this.idle = idle
        this.total = total
    }
}

func readUtf8(path: Path): String {
    return String.fromUtf8(File.readFrom(path))
}

func checkedAdd(total: Int64, value: Int64): Int64 {
    if (value < 0 || value > Int64.Max - total) {
        throw IllegalArgumentException("CPU tick total is invalid or exceeds Int64.Max")
    }
    return total + value
}

public func parseCpuReading(text: String): CpuReading {
    let lines = text.lines()
    match (lines.next()) {
        case Some(line) =>
            let fields = line.split(" ", removeEmpty: true)
            if (fields.size < 9 || fields[0] != "cpu") {
                throw IllegalArgumentException("/proc/stat does not start with the aggregate cpu fields")
            }
            let user = checkedAdd(Int64.parse(fields[1]), Int64.parse(fields[2]))
            let system = checkedAdd(Int64.parse(fields[3]), checkedAdd(Int64.parse(fields[6]), Int64.parse(fields[7])))
            let idle = checkedAdd(Int64.parse(fields[4]), Int64.parse(fields[5]))
            var total: Int64 = 0
            for (i in 1..9) {
                total = checkedAdd(total, Int64.parse(fields[i]))
            }
            return CpuReading(user, system, idle, total)
        case None => throw IllegalArgumentException("/proc/stat is empty")
    }
}

public func parseTotalCpuTicks(text: String): Int64 {
    return parseCpuReading(text).total
}

func meminfoValue(text: String, key: String): Int64 {
    for (line in text.lines()) {
        if (line.startsWith("${key}:")) {
            let fields = line.split(" ", removeEmpty: true)
            if (fields.size < 2 || (fields.size >= 3 && fields[2] != "kB")) {
                throw IllegalArgumentException("meminfo field ${key} has invalid syntax or unit")
            }
            return Int64.parse(fields[1])
        }
    }
    throw IllegalArgumentException("meminfo has no ${key} field")
}

public func parseMemoryReading(text: String): MemoryReading {
    let total = meminfoValue(text, "MemTotal")
    let free = meminfoValue(text, "MemFree")
    let available = meminfoValue(text, "MemAvailable")
    let buffers = meminfoValue(text, "Buffers")
    let cached = meminfoValue(text, "Cached")
    let reclaimable = meminfoValue(text, "SReclaimable")
    return MemoryReading(total, free, available, checkedAdd(buffers, checkedAdd(cached, reclaimable)))
}

public func parseProcessStat(text: String): (Int64, String, String, Int64, Int64) {
    let left = text.indexOf("(")
    let right = text.lastIndexOf(")")
    match ((left, right)) {
        case (Some(l), Some(r)) =>
            if (l <= 0 || r <= l || r + 2 >= text.size) {
                throw IllegalArgumentException("process stat has invalid command delimiters")
            }
            let pidFields = text[0..l].split(" ", removeEmpty: true)
            if (pidFields.size != 1) {
                throw IllegalArgumentException("process stat has an invalid PID field")
            }
            let pid = Int64.parse(pidFields[0])
            let command = text[(l + 1)..r]
            let tail = text[(r + 2)..text.size].split(" ", removeEmpty: true)
            // tail[0] is field 3 (state); offsets below follow proc_pid_stat(5).
            if (tail.size < 20) {
                throw IllegalArgumentException("process stat has fewer than 22 fields")
            }
            let state = tail[0]
            let utime = Int64.parse(tail[11])
            let stime = Int64.parse(tail[12])
            let startTime = Int64.parse(tail[19])
            return (pid, command, state, checkedAdd(utime, stime), startTime)
        case _ => throw IllegalArgumentException("process stat has no complete command field")
    }
}

public func parseVmRssKiB(text: String): Int64 {
    for (line in text.lines()) {
        if (line.startsWith("VmRSS:")) {
            let fields = line.split(" ", removeEmpty: true)
            if (fields.size < 2) {
                throw IllegalArgumentException("VmRSS has no numeric value")
            }
            let value = Int64.parse(fields[1])
            if (value < 0) {
                throw IllegalArgumentException("VmRSS is negative")
            }
            if (fields.size >= 3 && fields[2] != "kB") {
                throw IllegalArgumentException("VmRSS uses an unsupported unit")
            }
            return value
        }
    }
    throw IllegalArgumentException("process status has no VmRSS field")
}

func readOptionalVmRssKiB(path: Path): Int64 {
    try {
        return parseVmRssKiB(readUtf8(path))
    } catch (_: FSException) {
        return -1
    } catch (_: IllegalArgumentException) {
        return -1
    }
}

func readProcess(procRoot: Path, pid: Int64, showCmdline: Bool): ProcessReading {
    let pidDirectory = procRoot.join("${pid}")
    let (parsedPid, command, state, cpuTicks, startTime) = parseProcessStat(readUtf8(pidDirectory.join("stat")))
    if (parsedPid != pid) {
        throw IllegalArgumentException("PID directory and stat PID do not match")
    }
    // Zombies and rapidly exiting processes may not expose VmRSS. Keep the
    // process for task-state accounting and mark its memory as unavailable.
    let rssKiB = readOptionalVmRssKiB(pidDirectory.join("status"))
    let commandLine = if (showCmdline) {
        readOptionalCommandLine(pidDirectory.join("cmdline"), command)
    } else {
        command
    }
    return ProcessReading(pid, command, state, cpuTicks, startTime, rssKiB, commandLine)
}

public func readSnapshot(procRoot: Path, showCmdline!: Bool = false): ProcSnapshot {
    let cpu = parseCpuReading(readUtf8(procRoot.join("stat")))
    let memory = parseMemoryReading(readUtf8(procRoot.join("meminfo")))
    let processes = ArrayList<ProcessReading>()
    var skipped: Int64 = 0
    let entries: Array<FileInfo> = Directory.readFrom(procRoot)
    for (entry in entries) {
        try {
            if (!entry.isDirectory()) {
                continue
            }
            let name = entry.path.fileName
            let pid = Int64.parse(name)
            if (pid <= 0) {
                continue
            }
            try {
                processes.add(readProcess(procRoot, pid, showCmdline))
            } catch (_: FSException) {
                skipped = skipped + 1
            } catch (_: IllegalArgumentException) {
                skipped = skipped + 1
            }
        } catch (_: FSException) {
            skipped = skipped + 1
        } catch (_: IllegalArgumentException) {
            // Non-numeric entries such as /proc/sys are not process directories.
        }
    }
    return ProcSnapshot(cpu, memory, processes, skipped)
}
