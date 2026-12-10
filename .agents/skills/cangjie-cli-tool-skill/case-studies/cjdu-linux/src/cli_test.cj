package cjdu

import std.fs.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
func formatsByteCounts(): Unit {
    @Assert(formatSize(0, false), "0")
    @Assert(formatSize(0, true), "0 B")
    @Assert(formatSize(1023, true), "1023 B")
    @Assert(formatSize(1024, true), "1 KiB")
    @Assert(formatSize(1536, true), "1.5 KiB")
    @Assert(formatSize(1048576, true), "1 MiB")
}

@Test
func parsesSupportedOptions(): Unit {
    let defaults = parseOptions([])
    @Assert(defaults.valid)
    @Assert(defaults.path, ".")
    @Assert(!defaults.humanReadable)
    let human = parseOptions(["-h", "sample.txt"])
    @Assert(human.valid)
    @Assert(human.humanReadable)
    @Assert(human.path, "sample.txt")
    let longHuman = parseOptions(["--human-readable"])
    @Assert(longHuman.valid)
    @Assert(longHuman.humanReadable)
    @Assert(longHuman.path, ".")
    let dashedPath = parseOptions(["--", "-sample.txt"])
    @Assert(dashedPath.valid)
    @Assert(dashedPath.path, "-sample.txt")
}

@Test
func rejectsInvalidArguments(): Unit {
    @Assert(!parseOptions(["--unknown"]).valid)
    @Assert(!parseOptions(["first", "second"]).valid)
    @Assert(!parseOptions(["--help", "--version"]).valid)
    @Assert(!parseOptions(["--help", "path"]).valid)
    @Assert(!parseOptions(["-h", "--version"]).valid)
    @Assert(!parseOptions([""]).valid)
}

@Test
func preventsSizeOverflow(): Unit {
    let result = ScanResult()
    result.addSize(Int64.Max, "first")
    result.addSize(1, "second")
    @Assert(result.totalSize, Int64.Max)
    @Assert(result.failures.size, 1)
}

@Test
func recordsEntryThatDisappearsAfterEnumeration(): Unit {
    let tempDirectory = Directory.createTemp(".")
    let filePath = tempDirectory.join("vanish.bin")
    let file = File(filePath, Write)
    file.close()
    try {
        let entries = Directory.readFrom(tempDirectory)
        @Assert(entries.size, 1)
        remove(filePath)
        let result = ScanResult()
        scanChild(entries[0], result)
        @Assert(result.totalSize, 0)
        @Assert(result.failures.size, 1)
        @Assert(result.failures[0].path, filePath.toString())
        @Assert(result.failures[0].operation, "scan")
    } finally {
        if (exists(tempDirectory)) {
            remove(tempDirectory, recursive: true)
        }
    }
}
