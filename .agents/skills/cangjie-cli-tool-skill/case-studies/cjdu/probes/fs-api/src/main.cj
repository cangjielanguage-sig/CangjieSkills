package cjdu_fs_api_probe

import std.argopt.*
import std.fs.*

func canAddSize(total: Int64, next: Int64): Bool {
    if (total < 0 || next < 0) {
        return false
    }
    return next <= Int64.Max - total
}

func defaultAdditionThrowsOnOverflow(): Bool {
    var value = Int64.Max
    let one: Int64 = 1
    try {
        value = value + one
        return false
    } catch (_: ArithmeticException) {
        return true
    }
}

main(args: Array<String>): Int64 {
    for (argument in args) {
        if (argument.isEmpty()) {
            eprintln("argument error: empty argument is rejected before std.argopt")
            return 2
        }
    }

    let specs = [
        ArgumentSpec.Short(r'h', ArgumentMode.NoValue),
        ArgumentSpec.Long("human-readable", ArgumentMode.NoValue),
        ArgumentSpec.Long("help", ArgumentMode.NoValue),
        ArgumentSpec.Long("version", ArgumentMode.NoValue)
    ]

    try {
        let parsed = parseArguments(args, specs)
        println("options=${parsed.options.size}")
        if (parsed.nonOptions.size != 1) {
            eprintln("probe usage: main [OPTIONS] PATH")
            return 2
        }

        let rawPath = parsed.nonOptions[0]
        var path = Path(rawPath)
        if (rawPath == "__probe_empty_path__") {
            path = Path("")
        }
        println("path=${path}")
        println("normalized=${path.normalize()}")
        println("joined=${path.join("probe-child")}")
        println("exists=${exists(path)}")
        println("overflow-guard-accepts=${canAddSize(Int64.Max - 1, 1)}")
        println("overflow-guard-rejects=${!canAddSize(Int64.Max, 1)}")
        println("default-overflow-throws=${defaultAdditionThrowsOnOverflow()}")

        let info = FileInfo(path)
        println("regular=${info.isRegular()}")
        println("directory=${info.isDirectory()}")
        println("symlink=${info.isSymbolicLink()}")
        println("metadata-size=${info.size}")

        if (info.isRegular()) {
            let file = File(path, Read)
            try {
                println("file-length=${file.length}")
            } finally {
                file.close()
            }
            println("file-closed=${file.isClosed()}")
        }

        if (info.isDirectory()) {
            let children: Array<FileInfo> = Directory.readFrom(path)
            println("child-count=${children.size}")
            for (child in children) {
                println("child=${child.path}")
            }
        }
        return 0
    } catch (e: ArgumentParseException) {
        eprintln("argument error: ${e.message}")
        return 2
    } catch (e: FSException) {
        eprintln("filesystem error: ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        eprintln("invalid path: ${e.message}")
        return 1
    }
}
