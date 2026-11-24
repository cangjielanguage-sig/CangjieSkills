# 案例：cjweb —— 分层 REST 服务

一个包含 43 个测试的仓颉分层 REST 服务，展示路由、中间件、错误契约、配置和日志等工程做法。

**需要具体写法时直接读源码**，专题文档只解释「为什么这么写」。

## 跑起来

准备 Cangjie SDK 1.0.5 与 Linux x86_64 的 stdx 1.0.5.1。从本案例目录执行以下命令，路径按实际安装位置填写。

```bash
source /path/to/cangjie/envsetup.sh
export CJWEB_STDX_DIR=/path/to/stdx/dynamic/stdx

cjpm build
cjpm test
cjpm run
```

默认监听 `127.0.0.1:8080`。测试通过时显示 43 项通过，其中 16 项会启动本地 HTTP 服务。`cjpm run` 会为子进程配置动态库路径。独立运行时按[交付指南](../../references/topic-guides/delivery-and-runtime.md)配置仓颉运行时和 stdx 动态库路径。

## 试几个端点

```bash
curl -i -X POST localhost:8080/api/v1/users -d '{"name":"Alice","email":"alice@example.com"}'
curl localhost:8080/api/v1/users
curl -i localhost:8080/api/v1/users/999          # 404，统一错误体
curl -i -X DELETE localhost:8080/api/v1/users    # 405 + Allow
curl -X POST localhost:8080/api/v1/users -d '{}' # 400，两个字段问题一次报全
curl localhost:8080/healthz localhost:8080/readyz localhost:8080/metrics
```

## 结构

依赖严格向下，`domain` / `service` 不认识 HTTP、JSON、stdx，因此可以脱离服务器单测：

```text
main.cj → app.cj（组合根）→ api → service → store → domain
横切：web（路由/中间件/上下文/错误映射/指标）、errors（协议无关错误模型）、config
```

| 包 | 职责 | 单测 | 关键文件 |
| --- | --- | --- | --- |
| `cjweb.config` | 配置来源抽象、启动期聚合校验、脱敏 | 7 | [config.cj](./src/config/config.cj) |
| `cjweb.errors` | 协议无关的 `ErrorKind` / `AppException` | — | [errors.cj](./src/errors/errors.cj) |
| `cjweb.web` | 自定义分发器、路径参数、中间件链、错误→HTTP 映射、指标 | 11 | [router.cj](./src/web/router.cj) [middleware.cj](./src/web/middleware.cj) [problem.cj](./src/web/problem.cj) [context.cj](./src/web/context.cj) [metrics.cj](./src/web/metrics.cj) |
| `cjweb.domain` | 实体与领域校验 | — | [user.cj](./src/domain/user.cj) |
| `cjweb.store` | 内存仓储（Mutex 保护复合操作） | — | [user_store.cj](./src/store/user_store.cj) |
| `cjweb.service` | 业务规则与错误语义 | 9 | [user_service.cj](./src/service/user_service.cj) |
| `cjweb.api` | 入参解析、序列化、健康检查、指标端点 | — | [user_api.cj](./src/api/user_api.cj) [system_api.cj](./src/api/system_api.cj) |
| `cjweb`（root） | 组合根 + 端到端测试 | 16 | [app.cj](./src/app.cj) [main.cj](./src/main.cj) [app_test.cj](./src/app_test.cj) |

## 想看某个做法，读哪个文件

| 想看 | 文件 |
| --- | --- |
| 自定义分发器、路径参数、405 与 404 分离、中间件链装配 | [`src/web/router.cj`](./src/web/router.cj) |
| 中间件顺序语义、错误映射、访问日志、指标采集 | [`src/web/middleware.cj`](./src/web/middleware.cj) |
| 请求体分块读取与应用层上限、JSON 解析转 400、响应收敛出口 | [`src/web/context.cj`](./src/web/context.cj) |
| ErrorKind → 状态码 / 错误码 / 错误体 | [`src/web/problem.cj`](./src/web/problem.cj) |
| 配置来源抽象、聚合校验、脱敏摘要 | [`src/config/config.cj`](./src/config/config.cj) |
| 组合根接线、双 logger、引擎上限设成业务上限的 8 倍 | [`src/app.cj`](./src/app.cj) |
| 启动失败走 stderr + 退出码 78 | [`src/main.cj`](./src/main.cj) |
| 端到端夹具（端口 0 / afterBind / noProxy / 字段初始化顺序） | [`src/app_test.cj`](./src/app_test.cj) |
| 字段级校验一次报全 | [`src/api/user_api.cj`](./src/api/user_api.cj) 与 [`src/domain/user.cj`](./src/domain/user.cj) |
| 复合操作用 Mutex 而不是并发容器 | [`src/store/user_store.cj`](./src/store/user_store.cj) |

## 示例环境

| 项 | 值 |
| --- | --- |
| SDK / cjpm | 1.0.5（cjnative） |
| 目标平台 | `x86_64-unknown-linux-gnu` |
| stdx | 1.0.5.1，动态库 |
| OpenSSL | 3.0.13 |
| 构建 | `cjpm build` 成功，0 warning |
| 测试 | `cjpm test` 43/43 通过 |
| 首次验证 / 最近复验 | 2026-08-25 / 2026-11-24 |

最近复验还检查了动态库、独立启动、`/healthz`、`/readyz` 和 SIGTERM 行为。更换版本或平台后，重新执行这些检查。

## 功能范围

案例使用内存仓储，提供 REST API、应用层错误映射、结构化日志和基础指标。它没有接入数据库、认证鉴权、限流或 TLS，也没有实现信号驱动的应用关闭流程；指标采用毫秒累计值，不提供耗时分位数。应用上线所需功能与验收范围由目标项目另行确定。
