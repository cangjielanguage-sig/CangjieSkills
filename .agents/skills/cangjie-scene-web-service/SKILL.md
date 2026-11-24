---
name: cangjie-scene-web-service
description: "用于设计、实现、审阅或排障仓颉 stdx HTTP 服务端，涵盖分层、路由、中间件、错误契约、配置、可观测性、测试与交付。Use for Cangjie REST API and HTTP server engineering."
---

# 仓颉 Web 服务工程

## 职责与协作

- 本 Skill 负责 Web 服务端的**工程判断**：明确分层、对外契约、错误映射、可观测性、测试和下线策略。
- 本 Skill **不负责 API 签名**。`ServerBuilder`、`JsonObject`、`Logger` 的方法列表由 `cangjie-stdx` 权威给出；`std.*` 由 `cangjie-std`；语法、类初始化、闭包由 `cangjie-lang-features`；`cjpm.toml`、包声明与 import 可见性由 `cangjie-package-manage`。写 `.cj` 前按这些 Skill 各自的加载要求先加载它们。
- 鸿蒙客户端不在范围内，交给 `cangjie-hmos-*`。参考实现覆盖内存仓储的 REST 服务；其他协议、持久化与多租户场景需要按任务另行设计和测试。
- 示例环境见[参考实现](./case-studies/cjweb/README.md#示例环境)。涉及产物名、动态依赖、协议响应或下线行为时，以目标项目的 SDK、stdx 版本和平台实测结果为准。

## 主流水线

每步都有门禁，未达成不得进入下一步。审阅或排障任务从对应步骤切入即可，不必从头走。

| 步 | 动作 | 门禁（未达成则返工） |
| --- | --- | --- |
| 1 | 固定对外契约：路由表、状态码、稳定错误码、错误体形状、配置项清单 | 契约没写完不许写 handler |
| 2 | 建骨架：包划分与依赖方向，`cjpm build` 通过 | 出现反向依赖即返工；`cjpm.toml` 缺 `cjc-version` 直接构建失败 |
| 3 | 横切先行：配置校验 → 错误映射 → 中间件链 → 日志/指标 | 业务代码不得早于错误契约落地 |
| 4 | 业务纵切：domain → store → service → api，每层配单测 | service 层出现 HTTP/JSON/stdx 类型即返工 |
| 5 | 端到端：按契约矩阵逐条断言，每个对外承诺的错误码至少一条用例 | 只有 happy path 不算通过 |
| 6 | 交付验证：`ldd` + 干净环境实启动 + 容器探针 + 下线策略 | 未实启动不得声称可部署 |

步骤 2、4 扫 `src/**/*.cj` 的 `package` 与 `import`：内层不得出现 HTTP / JSON / stdx，依赖不得反向。步骤 5 对运行中的服务按契约矩阵逐条断言，每个对外承诺的错误码至少一条，并单独核对超限路径是否仍是统一 JSON（引擎级 413 会绕过中间件）。步骤 6 用 `ldd` 抓真实动态依赖，再在干净环境实启动并探测健康检查；「只用了标准库」或「静态链接了」都不是证据。

## 硬约束

1. 使用 stdx API 前先查对应版本文档；签名或行为不清楚时用最小工程确认，不猜接口。
2. 「能编过」≠「验证完成」。协议行为、运行时依赖、并发安全必须各自单独验证。
3. 领域层与服务层不得出现 HTTP / JSON / stdx 类型。
4. 业务代码不得直接决定 HTTP 状态码，只能抛携带错误分类的异常，映射点唯一。
5. 内部异常原文、配置全量、凭据一律不进响应体。
6. 声称「统一错误格式」时必须同时列出协议层例外（引擎 413 等，见[错误契约](./references/topic-guides/error-contract.md)）。
7. 声称「可部署」前必须做过 `ldd` 与干净环境实启动。
8. 平台相关结论按平台分别验证，不外推。当前证据只覆盖 Linux x86_64。
9. 端到端测试必须用端口 0 + 绑定回调，禁止固定端口与 `sleep`。

## 高频决策：错的写法 vs 对的写法

| 场景 | 错 | 对 | 依据 |
| --- | --- | --- | --- |
| 路由 | 用 stdx 默认分发器 + 前缀匹配切字符串 | 实现 `HttpRequestDistributor`，方法与路径参数在 `dispatch` 里匹配 | [路由与中间件](./references/topic-guides/routing-and-middleware.md) |
| 404 | 在 `distribute()` 里直接写 404 响应 | 合成一个抛异常的 terminal handler，走完整中间件链 | [路由与中间件](./references/topic-guides/routing-and-middleware.md) |
| 中间件顺序 | 错误映射放最外层 | 访问日志最外、错误映射贴着 handler | [路由与中间件](./references/topic-guides/routing-and-middleware.md) |
| 请求体上限 | `maxRequestBodySize(业务上限)` | 引擎设数倍硬兜底 + 应用层分块读取判断 | [错误契约](./references/topic-guides/error-contract.md) |
| 字段校验 | 遇到第一个缺失字段就抛 | 收集全部字段问题后一次抛 | [错误契约](./references/topic-guides/error-contract.md) |
| JSON 取值 | `obj["k"]` 解析用户输入 | `obj.get(k)` + `kind()` 区分缺字段与类型错 | [JSON 契约](./references/topic-guides/json-contract.md) |
| 日志 | 自研 JSON logger；引擎与应用共用 logger | 用 stdx 内置 `JsonLogger`；引擎单独 logger 且级别调高 | [日志](./references/topic-guides/logging.md) |
| 健康检查 | `/healthz` 里查数据库 | `/healthz` 只回进程存活，依赖检查放 `/readyz` | [可观测性](./references/topic-guides/observability.md) |
| 配置 | handler 里现读环境变量，遇到第一个错就退出 | 来源接口化 + 启动期聚合全部错误 + 非零退出码 | [配置](./references/topic-guides/configuration.md) |
| 交付 | 认为静态链接后可单文件分发 | `ldd` 核查 + 镜像带上仓颉运行时库 | [交付与运行时](./references/topic-guides/delivery-and-runtime.md) |
| 下线 | 以为 SIGTERM 会触发 `onShutdown` | 显式接入下线流程，按部署环境验证摘流量和在途请求 | [生命周期与下线](./references/topic-guides/lifecycle-and-shutdown.md) |

## 专题路由

| 触发内容 | 必读专题 |
| --- | --- |
| 新建项目、包划分、依赖方向、组合根 | [分层与项目骨架](./references/topic-guides/layering-and-project.md) |
| 路由表、路径参数、405/404、中间件链、请求上下文 | [路由与中间件](./references/topic-guides/routing-and-middleware.md) |
| 环境变量、启动校验、退出码、配置脱敏 | [配置](./references/topic-guides/configuration.md) |
| 错误码、状态码映射、错误体、413、协议层例外 | [错误契约](./references/topic-guides/error-contract.md) |
| 请求体解析、DTO 序列化、字段级校验 | [JSON 契约](./references/topic-guides/json-contract.md) |
| 结构化日志、请求 ID、引擎噪声、自定义 sink | [日志](./references/topic-guides/logging.md) |
| 指标、健康检查、就绪探针、链路追踪 | [可观测性](./references/topic-guides/observability.md) |
| 单测分层、端到端夹具、契约覆盖矩阵 | [测试](./references/topic-guides/testing.md) |
| 构建产物、动态/静态链接、Docker、探针配置 | [交付与运行时](./references/topic-guides/delivery-and-runtime.md) |
| `serve()`/`close()`/`closeGracefully()`、SIGTERM、滚动更新 | [生命周期与下线](./references/topic-guides/lifecycle-and-shutdown.md) |
| 安全响应头、超时、上限、脱敏、认证位置 | [安全基线](./references/topic-guides/security-baseline.md) |

## 参考实现

[`case-studies/cjweb`](./case-studies/cjweb/README.md) 提供分层 REST 服务及 43 个测试，展示本 Skill 的主要工程做法。需要具体写法时**直接读它的源码**，不要凭印象重述；专题文档只解释「为什么这么写」，源码是「怎么写」的唯一权威。

## 遇到没有证据的问题时

按本 Skill 自己的方法论处理，不要靠猜：

1. **写空实现让编译器报契约**。需要确认某个抽象类型要实现哪些成员时，写 `class X <: SomeInterface {}` 让编译器把未实现成员逐条列出，比翻文档更快更全。
2. **建最小探针工程验证行为**。协议层响应形状、信号行为、链接依赖这类问题只能实跑，不能从 API 文档推导。
3. **按实际结果实施**。只依赖目标环境中确认的行为；将复现命令、环境和结果保留在目标项目的测试或交付记录中。
