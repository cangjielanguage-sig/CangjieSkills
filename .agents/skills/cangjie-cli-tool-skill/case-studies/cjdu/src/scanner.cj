package cjdu

// ============================================================================
// 扫描模块：std.fs 边界与同步递归。不创建仓颉线程，不直接写 stdout/stderr。
// ============================================================================
// 设计要点（见 DESIGN.md "扫描与失败策略"）：
//   • 同步遍历，枚举目录后递归处理普通子目录
//   • 符号链接不跟随，计为 0 字节（策略本身不算失败）
//   • 一个子项失败后继续处理其余独立子项，并记录"扫描不完整"
//   • 对象消失按局部读取失败处理（probes/toctou 验证）
//   • 累加前检查 Int64 溢出，不允许负数或环绕
//   • 失败由 ScanResult 汇总，交 CLI 边界统一显示
// ============================================================================

import std.collection.*
import std.fs.*

// 单项失败记录：分开保存 对象、操作、原因，由 CLI 边界拼成可读诊断。
public class ScanFailure {
    public let path: String
    public let operation: String       // measure / sum / scan / inspect
    public let cause: String

    public init(path: String, operation: String, cause: String) {
        this.path = path
        this.operation = operation
        this.cause = cause
    }
}

// 扫描结果：总量 + 失败列表。扫描层不直接写 stdout/stderr。
public class ScanResult {
    public var totalSize: Int64
    public let failures: ArrayList<ScanFailure>

    public init() {
        totalSize = 0
        failures = ArrayList<ScanFailure>()
    }

    // 累加一个文件大小，带溢出守卫。负值或越界转成 ScanFailure，不污染 totalSize。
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

// 单个条目的递归扫描。根据对象类型分流：
//   符号链接 → 跳过（计 0，不算失败）
//   普通文件 → 累加 FileInfo.size（apparent/logical size，仅 Windows 已验证）
//   目录     → 枚举直接子项并递归（Directory.readFrom 非递归，需自行递归）
//   其他     → 记为"不支持的对象类型"失败
func scanEntry(info: FileInfo, result: ScanResult): Unit {
    if (info.isSymbolicLink()) {
        return                          // 不跟随链接，计 0 字节
    }

    if (info.isRegular()) {
        result.addSize(info.size, info.path.toString())
        return
    }

    if (info.isDirectory()) {
        // 注意：不累计目录自身的 FileInfo.size——本机探针显示它返回目录树总量，
        // 若再自行递归会重复计算（见 docs/API_VERIFICATION.md）。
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

// A directory entry may disappear or change after Directory.readFrom returns.
// Keep the failure boundary around each child so one race does not abort siblings.
// 每个子项单独捕获 FSException/IllegalArgumentException；根路径失败继续向 CLI 传播，
// 因此不会输出看似有效的 0。probes/toctou 与单元测试 recordsEntryThatDisappearsAfterEnumeration
// 已验证该边界在文件消失时正确记录局部失败。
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

// 扫描入口：构造根 FileInfo，校验类型，然后进入递归。
// 根对象不属于普通文件/目录/符号链接时直接抛 IllegalArgumentException（→ 退出 1）。
public func scanPath(rawPath: String): ScanResult {
    let root = FileInfo(Path(rawPath))
    if (!root.isRegular() && !root.isDirectory() && !root.isSymbolicLink()) {
        throw IllegalArgumentException("the root object is not a regular file, directory, or symbolic link")
    }
    let result = ScanResult()
    scanEntry(root, result)
    return result
}
