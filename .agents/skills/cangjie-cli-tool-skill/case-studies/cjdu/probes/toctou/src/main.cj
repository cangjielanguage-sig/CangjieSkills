package cjdu_toctou_probe

import std.fs.*

main(args: Array<String>): Int64 {
    if (args.size != 1 || args[0].isEmpty()) {
        eprintln("usage: cjdu-toctou-probe DIRECTORY")
        return 2
    }

    try {
        let directory = Path(args[0])
        let children: Array<FileInfo> = Directory.readFrom(directory)
        if (children.size != 1) {
            eprintln("expected exactly one child, got ${children.size}")
            return 2
        }

        let child = children[0]
        println("before-regular=${child.isRegular()}")
        println("before-size=${child.size}")
        remove(child.path)
        println("exists-after-remove=${exists(child.path)}")

        try {
            println("after-regular=${child.isRegular()}")
            println("after-size=${child.size}")
            return 0
        } catch (e: FSException) {
            eprintln("post-remove filesystem error: ${e.message}")
            return 1
        }
    } catch (e: FSException) {
        eprintln("setup filesystem error: ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        eprintln("invalid path: ${e.message}")
        return 1
    }
}
