package cjtop

import std.collection.*
import std.fs.*
import std.unittest.*
import std.unittest.testmacro.*

func reading(pid: Int64, ticks: Int64, startTime: Int64, rssKiB: Int64, state!: String = "S"): ProcessReading {
    return ProcessReading(pid, "p${pid}", state, ticks, startTime, rssKiB, "p${pid} --fixture")
}

func snapshot(total: Int64, readings: Array<ProcessReading>, skipped!: Int64 = 0): ProcSnapshot {
    return ProcSnapshot(CpuReading(total / 4, total / 4, total / 2, total), MemoryReading(1000, 100, 400, 300), ArrayList<ProcessReading>(readings), skipped)
}

@Test
func parsesMemorySummary(): Unit {
    let memory = parseMemoryReading("MemTotal: 10000 kB\nMemFree: 1000 kB\nMemAvailable: 4000 kB\nBuffers: 100 kB\nCached: 2000 kB\nSReclaimable: 300 kB\n")
    @Assert(memory.totalKiB, 10000)
    @Assert(memory.usedKiB, 6000)
    @Assert(memory.buffCacheKiB, 2400)
}

@Test
func parsesAggregateCpuWithoutGuestDoubleCount(): Unit {
    @Assert(parseTotalCpuTicks("cpu  10 20 30 40 50 60 70 80 900 1000\ncpu0 0 0 0 0"), 360)
    let cpu = parseCpuReading("cpu  10 20 30 40 50 60 70 80 900 1000")
    @Assert(cpu.user, 30)
    @Assert(cpu.system, 160)
    @Assert(cpu.idle, 90)
}

@Test
func parsesProcessStatWithSpacesAndRightParenthesis(): Unit {
    let text = "42 (worker ) name) R 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22"
    let (pid, command, state, ticks, startTime) = parseProcessStat(text)
    @Assert(pid, 42)
    @Assert(command, "worker ) name")
    @Assert(state, "R")
    @Assert(ticks, 23)
    @Assert(startTime, 19)
}

@Test
func parsesVmRssAndRejectsMissingValue(): Unit {
    @Assert(parseVmRssKiB("Name:\ttest\nVmRSS:\t  4096 kB\n"), 4096)
    var rejected = false
    try {
        parseVmRssKiB("Name:\ttest\n")
    } catch (_: IllegalArgumentException) {
        rejected = true
    }
    @Assert(rejected)
}

@Test
func parsesAndRejectsCliBoundaries(): Unit {
    let defaults = parseOptions([])
    @Assert(defaults.valid)
    @Assert(defaults.iterations, 0)
    @Assert(defaults.intervalMs, 1000)
    @Assert(defaults.limit, 20)

    let custom = parseOptions(["--iterations", "2", "--interval-ms=250", "--limit", "5", "--sort", "memory", "--show-cmdline", "--batch"])
    @Assert(custom.valid)
    @Assert(custom.iterations, 2)
    @Assert(custom.intervalMs, 250)
    @Assert(custom.limit, 5)
    @Assert(sortFieldName(custom.sortField), "memory")
    @Assert(custom.showCmdline)
    @Assert(custom.noClear)
    @Assert(parseOptions(["--no-clear"]).noClear)

    @Assert(!parseOptions(["--interval-ms", "99"]).valid)
    @Assert(!parseOptions(["--limit", "0"]).valid)
    @Assert(!parseOptions(["--sort", "unknown"]).valid)
    @Assert(!parseOptions(["--limit", "1", "--limit", "2"]).valid)
    @Assert(!parseOptions(["operand"]).valid)
    @Assert(!parseOptions(["--help", "--version"]).valid)
}

@Test
func calculatesCpuAndSortsWithPidTieBreak(): Unit {
    let before = snapshot(1000, [reading(10, 100, 50, 100), reading(20, 200, 60, 200), reading(30, 300, 70, 300)])
    let after = snapshot(1200, [reading(10, 110, 50, 100), reading(20, 220, 60, 200), reading(30, 320, 70, 300)])
    let result = calculateSample(before, after, SortField.Cpu, 2)
    @Assert(result.views.size, 2)
    @Assert(result.views[0].pid, 20)
    @Assert(result.views[1].pid, 30)
    @Assert(formatCpu(result.views[0].cpuPercent), "10.00")
}

@Test
func skipsPidReuseAndNewProcesses(): Unit {
    let before = snapshot(1000, [reading(10, 100, 50, 100)])
    let after = snapshot(1100, [reading(10, 120, 51, 100), reading(11, 5, 60, 100)])
    let result = calculateSample(before, after, SortField.Pid, 20)
    @Assert(result.views.size, 0)
    @Assert(result.skipped, 2)
}

@Test
func countsTaskStatesAndKeepsUnknownMemory(): Unit {
    let before = snapshot(1000, [
        reading(1, 10, 1, 10, state: "R"), reading(2, 10, 2, 10, state: "S"),
        reading(3, 10, 3, 10, state: "D"), reading(4, 10, 4, 10, state: "T"),
        reading(5, 10, 5, -1, state: "Z"), reading(6, 10, 6, 10, state: "X")
    ])
    let after = snapshot(1100, [
        reading(1, 11, 1, 10, state: "R"), reading(2, 11, 2, 10, state: "S"),
        reading(3, 11, 3, 10, state: "D"), reading(4, 11, 4, 10, state: "T"),
        reading(5, 11, 5, -1, state: "Z"), reading(6, 11, 6, 10, state: "X")
    ])
    let result = calculateSample(before, after, SortField.Pid, 20)
    @Assert(result.running, 1)
    @Assert(result.sleeping, 2)
    @Assert(result.stopped, 1)
    @Assert(result.zombie, 1)
    @Assert(result.other, 1)
    @Assert(result.views[4].rssKiB, -1)
    @Assert(formatOptionalPercent(result.views[4].memoryPercent), "-")
}

@Test
func rejectsNonIncreasingAggregateTicks(): Unit {
    var rejected = false
    try {
        calculateSample(snapshot(100, []), snapshot(100, []), SortField.Cpu, 20)
    } catch (_: IllegalArgumentException) {
        rejected = true
    }
    @Assert(rejected)
}

@Test
func rejectsMissingProcRoot(): Unit {
    var rejected = false
    try {
        readSnapshot(Path("/definitely-missing-cjtop-proc-root"))
    } catch (_: FSException) {
        rejected = true
    }
    @Assert(rejected)
}

@Test
func keepsCommandDisplayOnOneLine(): Unit {
    @Assert(displayCommand("worker\tline\nnext\rrow\u{1b}escape\u{7}bell"), "worker?line?next?row?escape?bell")
}
