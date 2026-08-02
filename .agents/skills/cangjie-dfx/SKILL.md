---
name: cangjie-dfx
description: "提供仓颉语言Agentic Coding典型DFX场景处理文档，包括cjc/cjpm编译报错诊断与修复/高性能编码与性能优化/运行时异常定位与修复/OOM/RSS增长取证/堆增长与内存泄漏分析/资源释放与内存优化/基准测试/CPU热点/延迟与吞吐/跨平台证据分析/问题修复与验证等"
---

请按需查询当前目录下的仓颉 DFX 场景文档：

[编译修复](./compile_errors/README.md)：cjc/cjpm 编译失败的诊断与修复，包括类型转换与 Option、语法/声明/表达式、函数/Lambda/重载、class/struct/interface、match 模式匹配、包/导入/可见性、宏展开、CFFI/链接/目标架构、cjpm 配置/依赖/构建上下文，以及编译器崩溃和 SDK 版本回归等。

[性能优化](./performance/README.md)：高性能仓颉编码与可比测量，包括算法复杂度、集合访问模式、StringBuilder 与 Unicode、分配与复制、Lambda/闭包热路径、缓存与预计算、spawn/Future 与同步、I/O 批处理、CFFI 跨语言边界、class/struct 与 Any 数据表示、背压和协作取消，以及 cjprof 路由等。

[运行时异常](./runtime_exceptions/README.md)：运行时异常与执行故障的定位和修复，包括 Option 缺省、输入与状态契约、数值/Range/集合边界、异常传播、Future 生命周期、同步与并发、Resource/文件/流、CFFI/unsafe 原生故障，以及 Error、崩溃和平台边界等。

[内存优化](./memory/README.md)：OOM、RSS、堆增长和资源持有的取证与优化，包括仓颉堆/GC/平台指标、临时分配、集合和缓冲容量、缓存与WeakRef、大对象和流式处理、对象图和长期强引用、闭包/回调、Future/ThreadLocal、Resource与句柄，以及CFFI原生内存等。

[场景索引](./scenario_index/README.md)：先按四个 DFX 方向和四十个问题族缩小范围，再按可观察症状在一百一十八个典型场景中选择对应的处理说明。

索引未命中时，不要强套相似场景。记录项目根目录、SDK、平台、原始命令、输入、期望和实际结果，未知项写明 `unknown`；先按编译、运行时异常、性能、托管内存或原生资源临时分类，只提出一个可证伪的根因假设，使用当前 SDK 的实际行为、工具 `--help` 和仓颉文档验证。修复时保持业务语义并采用最小改动，最后重跑原始命令和聚焦 DT；没有可比基线时不计算性能提升，只有 RSS 上升时不判断内存泄漏。
