---
name: cangjie-dfx
description: "提供仓颉语言Agentic Coding典型DFX场景处理文档，包括cjc/cjpm编译报错诊断与修复/高性能编码与性能优化/运行时异常定位与修复/OOM/RSS增长取证/堆增长与内存泄漏分析/资源释放与内存优化/基准测试/CPU热点/延迟与吞吐/跨平台证据分析/问题修复与验证等"
---

请按需查询当前目录下的仓颉 DFX 场景文档：

[编译修复](./compile_errors/README.md)：cjc/cjpm 编译失败的诊断与修复，包括类型转换与 Option、语法/声明/表达式、函数/Lambda/重载、class/struct/interface、match 模式匹配、包/导入/可见性、宏展开、CFFI/链接/目标架构、cjpm 配置/依赖/构建上下文，以及编译器崩溃和 SDK 版本回归等。

[性能优化](./performance/README.md)：高性能仓颉编码与可比测量，包括算法复杂度、集合访问模式、StringBuilder 与 Unicode、热点临时分配与复制、Lambda/闭包热路径、缓存与预计算、spawn/Future 与同步、I/O 批处理、CFFI 跨语言边界、class/struct 与 Any 数据表示、背压和协作取消，以及 cjprof 路由等。

[运行时异常](./runtime_exceptions/README.md)：运行时异常与执行故障的定位和修复，包括 Option 缺省、输入与状态契约、数值/Range/集合边界、异常传播、Future 生命周期、同步与并发、Resource/文件/流、CFFI/unsafe 原生故障，以及 Error、崩溃和平台边界等。

[内存优化](./memory/README.md)：释放或 GC 后仍跨轮持续增长的内存问题，包括 OOM、仓颉堆与 RSS 趋势、缓存和集合无界增长、长期强引用、WeakRef、闭包/回调、Future/ThreadLocal，以及句柄和 CFFI 原生内存等。
