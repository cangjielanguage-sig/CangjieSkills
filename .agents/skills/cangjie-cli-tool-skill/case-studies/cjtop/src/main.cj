package cjtop

import std.fs.*

main(args: Array<String>): Int64 {
    let options = parseOptions(args)
    if (!options.valid) {
        eprintln("cjtop: argument error: ${options.errorMessage}")
        eprintln("Try 'cjtop --help' for more information.")
        return 2
    }
    if (options.showHelp) {
        printHelp()
        return 0
    }
    if (options.showVersion) {
        printVersion()
        return 0
    }

    try {
        let procRoot = Path("/proc")
        var previous = readSnapshot(procRoot, showCmdline: options.showCmdline)
        var index: Int64 = 1
        while (options.iterations == 0 || index <= options.iterations) {
            sleep(options.intervalMs * Duration.millisecond)
            let current = readSnapshot(procRoot, showCmdline: options.showCmdline)
            let sample = calculateSample(previous, current, options.sortField, options.limit)
            printSample(sample, index, options.iterations, options.showCmdline, options.noClear)
            if (sample.skipped > 0) {
                eprintln("cjtop: sample ${index}: skipped ${sample.skipped} process reading(s) that changed or could not be read")
            }
            previous = current
            index = index + 1
        }
        return 0
    } catch (e: FSException) {
        eprintln("cjtop: cannot read Linux procfs: ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        eprintln("cjtop: cannot parse Linux procfs: ${e.message}")
        return 1
    }
}
