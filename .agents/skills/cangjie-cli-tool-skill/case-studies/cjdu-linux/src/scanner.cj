package cjdu

import std.collection.*
import std.fs.*

public class ScanFailure {
    public let path: String
    public let operation: String
    public let cause: String

    public init(path: String, operation: String, cause: String) {
        this.path = path
        this.operation = operation
        this.cause = cause
    }
}

public class ScanResult {
    public var totalSize: Int64
    public let failures: ArrayList<ScanFailure>

    public init() {
        totalSize = 0
        failures = ArrayList<ScanFailure>()
    }

    public func addSize(size: Int64, path: String): Unit {
        if (size < 0) {
            failures.add(ScanFailure(path, "measure", "the file size is negative"))
            return
        }
        if (size > Int64.Max - totalSize) {
            failures.add(ScanFailure(path, "sum", "the apparent-size total exceeds Int64.Max"))
            return
        }
        totalSize = totalSize + size
    }
}

func scanEntry(info: FileInfo, result: ScanResult): Unit {
    if (info.isSymbolicLink()) {
        return
    }
    if (info.isRegular()) {
        result.addSize(info.size, info.path.toString())
        return
    }
    if (info.isDirectory()) {
        let children: Array<FileInfo> = Directory.readFrom(info.path)
        for (child in children) {
            scanChild(child, result)
        }
        return
    }
    result.failures.add(
        ScanFailure(
            info.path.toString(),
            "inspect",
            "the filesystem object is not a regular file, directory, or symbolic link"
        )
    )
}

func scanChild(info: FileInfo, result: ScanResult): Unit {
    let childPath = info.path.toString()
    try {
        scanEntry(info, result)
    } catch (e: FSException) {
        result.failures.add(ScanFailure(childPath, "scan", e.message))
    } catch (e: IllegalArgumentException) {
        result.failures.add(ScanFailure(childPath, "scan", e.message))
    }
}

public func scanPath(rawPath: String): ScanResult {
    let root = FileInfo(Path(rawPath))
    if (!root.isRegular() && !root.isDirectory() && !root.isSymbolicLink()) {
        throw IllegalArgumentException("the root object is not a regular file, directory, or symbolic link")
    }
    let result = ScanResult()
    scanEntry(root, result)
    return result
}
