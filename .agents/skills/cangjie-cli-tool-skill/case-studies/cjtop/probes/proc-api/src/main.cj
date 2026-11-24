package cjtop_proc_api_probe

import std.convert.*
import std.collection.*
import std.fs.*

main(): Int64 {
    try {
        let bytes: Array<Byte> = File.readFrom(Path("/proc/self/stat"))
        let text = String.fromUtf8(bytes)
        let left = text.indexOf("(")
        let right = text.lastIndexOf(")")
        println("bytes=${bytes.size}")
        println("left=${left}")
        println("right=${right}")
        println("fields=${text.split(" ", removeEmpty: true).size}")
        println("parsed=${Int64.parse("123")}")
        match ((left, right)) {
            case (Some(l), Some(r)) => println("comm=${text[(l + 1)..r]}")
            case _ => println("comm=missing")
        }
        let sampleMap = HashMap<Int64, String>()
        sampleMap.add(123, "value")
        println("map-value=${sampleMap.get(123)}")
        let cmdline = String.fromUtf8(File.readFrom(Path("/proc/self/cmdline")))
        println("cmdline=${cmdline.replace("\u{0}", " ")}")
        let schedstat = String.fromUtf8(File.readFrom(Path("/proc/self/schedstat")))
        println("cpu-time-ns=${Int64.parse(schedstat.split(" ", removeEmpty: true)[0])}")
        print("ansi-probe=\u{1b}[H\u{1b}[2J")
        println("ok")
        sleep(10 * Duration.millisecond)

        let entries: Array<FileInfo> = Directory.readFrom(Path("/proc"))
        var numericDirectories: Int64 = 0
        for (entry in entries) {
            let name = entry.path.fileName
            if (entry.isDirectory() && !name.isEmpty()) {
                try {
                    Int64.parse(name)
                    numericDirectories = numericDirectories + 1
                } catch (_: IllegalArgumentException) {
                }
            }
        }
        println("numeric-pid-directories=${numericDirectories}")
        return 0
    } catch (e: FSException) {
        eprintln("filesystem error: ${e.message}")
        return 1
    } catch (e: IllegalArgumentException) {
        eprintln("parse error: ${e.message}")
        return 1
    }
}
