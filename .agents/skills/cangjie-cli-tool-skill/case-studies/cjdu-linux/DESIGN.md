# cjdu Linux 0.1.0 设计

## 对齐目标

Linux 版与 Windows 版保持相同的用户功能：`cjdu [OPTIONS] [PATH]`、默认路径、human-readable、help/version、`--`、表观大小、链接策略、部分失败和退出码。源代码独立存放，但不引入 Linux 专属功能开关。

平台一致性按“相同输入语义得到相同结果”判断；CRLF/LF、底层异常原文和 Windows/Linux 特有对象不要求字节级相同。

## 扫描语义

- 同步递归，只累计 `isRegular()` 条目的 `FileInfo.size`。
- Linux 普通文件和零分配稀疏文件均验证 `FileInfo.size` 返回逻辑长度。
- 目录自身 size 不累计；隐藏文件与普通文件相同。
- `isSymbolicLink()` 优先于文件/目录判断，文件链接和目录链接均不跟随并计 0。
- 硬链接不按 inode 去重。
- FIFO、Unix socket 等其他对象不支持。
- 使用 `PID` 无关；不调用外部 `du/find/stat` 完成产品扫描。

每个子项在实际递归或测量位置捕获文件系统异常，记录 operation、path、cause 并继续其他子项。根对象无法读取则直接失败；累计前检查 `Int64.Max`。

## CLI 契约

扫描层不读取 argv，也不直接输出。main 负责把解析结果交给扫描器、把正常结果写 stdout、把诊断写 stderr并映射退出码 0/1/2。用户输入路径原样用于显示，不自动 canonicalize。

本版不实现 allocated blocks、硬链接去重、多路径、逐目录输出、深度选项、配置、并发、stdx 或 GNU `du` 完整兼容。

## 验证要求

- 每次文件系统结论必须有 Cangjie build/run 或完整 CLI 实跑证据。
- 可移植场景同时运行 Windows 发行物和 Linux 构建物，比较归一化换行后的 stdout/stderr 与退出码。
- 平台专属链接、权限、FIFO/socket、ELF 依赖分别验证，不伪造成跨平台共同事实。
