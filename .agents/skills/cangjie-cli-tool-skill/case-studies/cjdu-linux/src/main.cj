package cjdu

import std.fs.*

main(args: Array<String>): Int64 {
    let options = parseOptions(args)
    if (!options.valid) {
        eprintln("cjdu: argument error: ${options.errorMessage}")
        eprintln("Try 'cjdu --help' for more information.")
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

    let rawPath = options.path
    try {
        let result = scanPath(rawPath)
        println("${formatSize(result.totalSize, options.humanReadable)}\t${rawPath}")
        for (failure in result.failures) {
            eprintln("cjdu: cannot ${failure.operation} '${failure.path}': ${failure.cause}")
        }
        if (result.failures.size > 0) {
            eprintln("cjdu: scan incomplete: ${result.failures.size} item(s) failed")
            return 1
        }
        return 0
    } catch (e: FSException) {
        eprintln("cjdu: cannot inspect '${rawPath}': ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        eprintln("cjdu: cannot inspect '${rawPath}': ${e.message}")
        return 1
    }
}
