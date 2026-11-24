package cjdu

// ============================================================================
// cjdu 单元测试集 —— 由 `cjpm test` 运行
// ============================================================================
// 机制：std.unittest 扫描本 package 内所有 @Test 函数并执行，每条
// @Assert(实际值, 期望值) 不匹配即记一次失败。共 5 个 @Test、30 条 @Assert。
//
// 覆盖范围：四个内部函数的纯逻辑与边界值——
//   • formatSize        （cli.cj）    大小格式化
//   • parseOptions      （cli.cj）    argv 解析
//   • ScanResult.addSize（scanner.cj）累加溢出保护
//   • scanChild         （scanner.cj）枚举后文件消失的局部失败
//
// 不覆盖（由 tests/smoke.ps1 启动真实 cjdu.exe 子进程断言 stdout/stderr/exit）：
//   • 真实 stdout/stderr 字节与分流
//   • 退出码 0/1/2 的最终映射（main.cj 的逻辑）
//   • 真实 argv 编码（Windows 非 ASCII argv 在 main 之前就失败，单元测试到不了）
//   • 工作目录、目录递归、ACL 权限失败、目录联接、硬链接
// ============================================================================

import std.fs.*
import std.unittest.*
import std.unittest.testmacro.*

// ── 测试 1：大小格式化 ──────────────────────────────────────────────────────
// 被测：cli.cj 的 formatSize(size, humanReadable)
// 验证 1024 进制人类可读格式：进位、单位选择、一位小数、不保留无意义的 .0。
@Test
func formatsByteCounts(): Unit {
    @Assert(formatSize(0, false), "0")            // 非人类可读：纯十进制
    @Assert(formatSize(0, true), "0 B")            // 0 字节也带单位
    @Assert(formatSize(1023, true), "1023 B")      // 不够 1 KiB 保持 B
    @Assert(formatSize(1024, true), "1 KiB")        // 刚好进位
    @Assert(formatSize(1536, true), "1.5 KiB")     // 一位小数
    @Assert(formatSize(1048576, true), "1 MiB")
}

// ── 测试 2：argv 正常解析 ───────────────────────────────────────────────────
// 被测：cli.cj 的 parseOptions(args)
// 验证 ArgumentSpec.Full + parsed.options.keys() 能正确识别 -h/--human-readable
// 与路径操作数，并把默认路径补成 "."。
@Test
func parsesSupportedOptions(): Unit {
    let defaults = parseOptions([])
    @Assert(defaults.valid)                        // 无参数 → 合法
    @Assert(defaults.path, ".")                    // 默认路径
    @Assert(!defaults.humanReadable)               // 默认不开人类可读

    let human = parseOptions(["-h", "sample.txt"])
    @Assert(human.valid)
    @Assert(human.humanReadable)                   // 短选项 -h 生效
    @Assert(human.path, "sample.txt")              // 路径操作数

    let longHuman = parseOptions(["--human-readable"])
    @Assert(longHuman.valid)
    @Assert(longHuman.humanReadable)               // 长选项 --human-readable 生效
    @Assert(longHuman.path, ".")                   // 无路径时回退默认

    let dashedPath = parseOptions(["--", "-sample.txt"])
    @Assert(dashedPath.valid)
    @Assert(dashedPath.path, "-sample.txt")        // -- 后以 - 开头的内容当路径，不当选项
}

// ── 测试 3：argv 错误拒绝 ───────────────────────────────────────────────────
// 被测：cli.cj 的 parseOptions(args)
// 每种错误路径都应返回 valid=false；main.cj 据此写 stderr 并退出 2。
@Test
func rejectsInvalidArguments(): Unit {
    @Assert(!parseOptions(["--unknown"]).valid)            // 未知选项
    @Assert(!parseOptions(["first", "second"]).valid)     // 多于一个路径
    @Assert(!parseOptions(["--help", "--version"]).valid)  // help/version 冲突
    @Assert(!parseOptions(["--help", "path"]).valid)       // help 不能配路径
    @Assert(!parseOptions(["-h", "--version"]).valid)      // human 不能配 version
    @Assert(!parseOptions([""]).valid)                     // 空串：std.argopt 1.0.5 需入口预拦截
}

// ── 测试 4：累加溢出保护 ───────────────────────────────────────────────────
// 被测：scanner.cj 的 ScanResult.addSize(size, path)
// 验证绝不产生负数或环绕值；溢出转成 ScanFailure，不污染 totalSize。
@Test
func preventsSizeOverflow(): Unit {
    let result = ScanResult()
    result.addSize(Int64.Max, "first")             // 加到上限
    result.addSize(1, "second")                   // 再加 1 应触发守卫
    @Assert(result.totalSize, Int64.Max)           // 总量保持 Int64.Max，未环绕
    @Assert(result.failures.size, 1)               // 第二次加被记为失败项
}

// ── 测试 5：TOCTOU 文件消失竞态 ────────────────────────────────────────────
// 被测：scanner.cj 的 scanChild(info, result)
// 用真实文件系统复现"枚举后文件消失"：probes/toctou 探针发现 1.0.5 Windows 下
// 访问陈旧 FileInfo 会抛 FSException。本测试验证 scanChild 把它记为局部失败而非崩溃，
// 兄弟子项可继续处理——这是同步递归扫描的关键不变量。
@Test
func recordsEntryThatDisappearsAfterEnumeration(): Unit {
    let tempDirectory = Directory.createTemp(".")
    let filePath = tempDirectory.join("vanish.bin")
    let file = File(filePath, Write)
    file.close()

    try {
        let entries = Directory.readFrom(tempDirectory)
        @Assert(entries.size, 1)                  // 枚举时文件还在
        remove(filePath)                          // 删除文件，制造陈旧 FileInfo

        let result = ScanResult()
        scanChild(entries[0], result)             // 对陈旧 entry 调扫描

        @Assert(result.totalSize, 0)              // 没累计到任何字节
        @Assert(result.failures.size, 1)          // 记下 1 个失败项
        @Assert(result.failures[0].path, filePath.toString())   // 失败对象正确
        @Assert(result.failures[0].operation, "scan")           // 失败阶段标记为 scan
    } finally {
        if (exists(tempDirectory)) {
            remove(tempDirectory, recursive: true)   // 清理临时目录
        }
    }
}
