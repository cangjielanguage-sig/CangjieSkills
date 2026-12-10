# 资料来源与使用原则

本文件说明这份指南依据哪些资料，以及这些资料能支持到什么程度。它不是通用书目，也不把“找到一个网页”当成 API 已经可用的证明。

原始官方资料核对日期为 2026 年 8 月 6 日；2026 年 9 月 3 日补入下述 Linux 案例的历史实验来源，不表示本次重新核对外部网页或重跑案例。目标工具链和本地实验范围见 [兼容性说明](compatibility.md)，具体调用与行为证据见下方示例和案例记录。

## 优先使用哪些资料

判断仓颉 API、工具行为和版本兼容性时，按以下顺序取证：

1. 目标版本的仓颉官方文档，以及随 SDK 安装的工具和接口；
2. 官方仓库中与目标版本对应的发布分支、标签或固定提交；
3. 与目标 SDK 兼容、并且已经固定版本或提交的 stdx；
4. Git、curl、ripgrep、Cobra 等项目的一手文档和源码，但只用于借鉴通用 CLI 工程经验；
5. 社区 README、awesome 列表和博客，只用于发现线索。

后一类资料不能替代前一类资料证明仓颉 API。其他语言里存在同名类型或相似写法，也不能据此补全仓颉代码。

## 怎样使用一条来源

引用资料时至少说明：

- 对应的仓颉、cjpm 或 stdx 版本；
- 具体页面、章节、类型或函数；
- 这条资料支持什么结论；
- 尚未覆盖哪些平台行为或失败情况；
- 本项目是否实际编译或运行过；
- 最后核对日期。

内部专题文档可以互相链接，不能通过互相引用来证明一个事实。仓颉特有结论最终要回到官方文档、官方源码或本地可复现实验。

如果只能找到官方仓库的 `main` 页面，可以把它作为调查入口，但不能据此承诺当前 1.0.5 环境具有相同接口。准备实现或发布时，应记录固定提交，并核对它与目标 SDK 的兼容关系。

## 当前使用的仓颉官方资料

### 标准库范围

- [std.core 包概览 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/core/core_package_overview.html)：用于确认核心异常、基础输入输出以及 `Option` 相关能力的归属。精确调用仍需结合具体类型页面和编译实验。

### 命令行参数

- [std.argopt 包概览 1.0.5](https://docs.cangjie-lang.cn/docs/1.0.5/libs/std/argopt/argopt_package_overview.html)：用于确认 `ArgumentSpec`、`ArgumentMode`、`parseArguments`、`ParsedArguments`、`ArgumentParseException` 以及 `--` 的解析行为。

本项目在 Cangjie/cjpm 1.0.5、Windows x64 环境中构建和运行过最小 `argopt-cli`，覆盖普通参数、`--`、未知选项和缺值；Linux 参数解析证据来自下方的 cjtop、cjdu-linux 案例。官方页面说明接口，本地实验说明列出的示例或案例确实可运行；两者不能相互替代。

### 文件系统与案例接口

具体文件读取、枚举、元数据和异常处理的官方来源，与相应代码和实测结果一起保存在下方各案例的 API 记录中。引用时同时保留 SDK、平台和测试输入范围。

## 本地实际验证

当前本地证据包括：

- 运行 `cjc -v` 和 `cjpm --version`，确认本机工具链版本；
- 在独立最小项目中执行 `cjpm build`、`cjpm run` 和参数失败场景。
- 在 Linux 案例中执行构建、单元测试、进程级 smoke、文件系统探针及交付检查。

Windows 最小示例 `hello-cli`、`argopt-cli` 已于 2026-08-06 在交付目录中重新构建和运行，命令、输出与退出码见 [兼容性说明](compatibility.md)。Linux 案例的证据如下：

| 案例与验证日期 | 原始证据 | 支持范围 |
|---|---|---|
| cjtop，2026-08-13 | [环境](../../case-studies/cjtop/docs/ENVIRONMENT.md)、[API 与一手来源](../../case-studies/cjtop/docs/API_VERIFICATION.md)、[验证报告](../../case-studies/cjtop/docs/VERIFICATION_REPORT.md) | Cangjie/cjpm 1.0.5，Ubuntu 26.04 WSL2；`/proc` 文本读取、PID 枚举、解析/采样/输出，11 项单测与 18 项 smoke |
| cjdu-linux，API 2026-08-14、交付 2026-08-17 | [环境](../../case-studies/cjdu-linux/docs/ENVIRONMENT.md)、[API 与官方来源](../../case-studies/cjdu-linux/docs/API_VERIFICATION.md)、[验证报告](../../case-studies/cjdu-linux/docs/VERIFICATION_REPORT.md) | 同版本与平台；元数据、目录枚举、链接/稀疏文件/权限/TOCTOU，5 项单测、12 项文件系统探针、28 项 smoke 及所列交付检查 |

案例 API 记录保留 1.0.5 `std.fs`、`std.argopt`、`std.core`、`std.unittest` 的官方调查入口，以及 Linux procfs 的一手格式资料。API 运行状态以对应源码、测试和平台记录为依据，不因找到资料就升级整个包。

本地实验只能证明列出的工具链、目标平台和测试输入。它不能证明其他操作系统、其他 SDK 版本或未测试失败路径具有相同行为。

## 跨生态约定

- [NO_COLOR](https://no-color.org/)：可作为“禁用颜色”的兼容输入，属于跨生态约定。

## 跨语言研究怎样进入指南

C/C++、Go 和 Rust 项目可以帮助发现成熟的 CLI 工程问题，例如稳定输出、配置优先级、取消、进程测试和分发校验。但这类资料只支持工程推论：

- 可以说明某个风险值得处理；
- 可以提供方案比较和测试思路；
- 不能证明仓颉存在同名 API；
- 不能把某个项目的选择写成所有仓颉 CLI 的硬性要求。

具体跨语言资料和推论会保留在 `research/`，不与本文件中的仓颉官方来源混为一类。
