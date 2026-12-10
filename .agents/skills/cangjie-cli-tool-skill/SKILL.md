---
name: cangjie-cli-tool-skill
description: "用于设计、实现、审阅或排障仓颉命令行工具，涵盖参数与退出码契约、stdout/stderr、文件操作、外部进程、取消、进程级测试与分发。Use for Cangjie CLI engineering and cross-platform command behavior."
---

# 仓颉命令行工具工程

本 Skill 负责 CLI 的用户可见行为和工程取舍。写仓颉源码时用 `cangjie-lang-features` 与 `cangjie-std` 核对语法和 API。涉及真实 cjpm 项目配置时用 `cangjie-package-manage`，涉及 HTTP 客户端、JSON 等扩展库时用 `cangjie-stdx`。HTTP 服务端工程任务交给 `cangjie-scene-web-service`。

## 开发与审阅流程

1. 写出成功、失败和部分成功的调用示例。明确参数、输出格式、诊断位置、退出码和配置优先级。
2. 用目标版本的接口实现一条最小可运行流程。对平台行为和未确认的 API 用小型案例验证。现有案例的版本与证据见[验证记录](references/compatibility-and-sources/compatibility.md)。
3. 分开验证参数解析和真实进程行为。进程级用例直接启动构建产物，分别断言 stdout、stderr、退出码和参数边界。路径、权限、管道和信号按目标平台复验。
4. 分发时检查实际动态依赖，在目标环境试跑 `--help`、`--version` 和一条核心操作。公开下载物使用实际产物生成校验和。

## 常用决策

| 场景 | 工程选择 | 参考 |
| --- | --- | --- |
| 参数与命令 | 业务逻辑接收已解析数据。测试未知选项、缺值、重复、空串、`--` 及 Unicode。 | [项目与命令设计](references/topic-guides/project-and-command-design.md) |
| 输入输出 | 数据走 stdout，诊断走 stderr。TTY 只影响装饰，结构化格式由选项控制。实时输出刷新缓冲，按平台验证下游关闭管道的行为。 | [输入输出](references/topic-guides/input-output.md) |
| 配置 | 写清来源优先级、字段级合并规则和诊断中的脱敏方式。 | [配置](references/topic-guides/configuration.md) |
| 文件系统 | 在实际读写或枚举处处理路径变化与权限错误。需要原子覆盖时核对目标平台和文件系统的操作语义。 | [文件系统](references/topic-guides/filesystem.md) |
| 外部进程 | 明确传递 argv、工作目录和环境。使用管道时同时消费 stdout 和 stderr，并为输出量、等待和清理设边界。 | [外部进程](references/topic-guides/external-process.md) |
| 网络 | 设置分阶段超时和总体时限，限制响应体，释放连接资源，只重试可安全重试的暂时性故障。 | [网络](references/topic-guides/networking.md) |
| 并发 | 从同步流程起步。有可测收益时再使用有上限的仓颉线程，并处理等待、取消和资源清理。 | [并发](references/topic-guides/concurrency.md) |
| 错误 | 在命令边界转成用户可理解的诊断和退出码。部分成功要能被调用脚本识别。保护环境变量、认证信息和其他进程的参数。 | [错误与资源清理](references/topic-guides/errors-and-cleanup.md) |
| 测试与分发 | 用真实进程验证契约和运行时依赖。记录工具链、平台、命令和结果。 | [测试与交付](references/topic-guides/testing-and-release.md) |

[最小示例](references/examples/README.md)可用于验证工具链与参数解析。文件扫描见 [Windows 案例](case-studies/cjdu/README.md)和 [Linux 案例](case-studies/cjdu-linux/README.md)，进程监视见 [cjtop](case-studies/cjtop/README.md)。[最佳实践总纲](references/best-practices.md)提供跨专题决策与案例背景。
