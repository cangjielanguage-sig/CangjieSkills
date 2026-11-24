# 测试策略

> 源码见 [`app_test.cj`](../../case-studies/cjweb/src/app_test.cj)（端到端）、[`web/router_test.cj`](../../case-studies/cjweb/src/web/router_test.cj)、[`config/config_test.cj`](../../case-studies/cjweb/src/config/config_test.cj)、[`service/user_service_test.cj`](../../case-studies/cjweb/src/service/user_service_test.cj)。

## 分层与实际分布

| 层 | 位置 | 数量 | 是否起服务器 |
| --- | --- | --- | --- |
| 路由/错误/指标单测 | `web/router_test.cj` | 11 | 否 |
| 配置单测 | `config/config_test.cj` | 7 | 否 |
| 业务规则单测 | `service/user_service_test.cj` | 9 | 否 |
| 端到端 HTTP | `app_test.cj` | 16 | **是**，真起真发请求 |
| 合计 | | **43** | |

**分层的前提是依赖方向正确。** 因为 `domain`/`service`/`config`/路由匹配都不依赖 HTTP，它们才能被快速单测；只有真正需要验证协议行为的才付出起服务器的代价。如果分层错了，这个比例会反过来，测试变慢且脆弱。

## 端到端夹具的四个关键手法

```cangjie
let ready = SyncCounter(1)
built.server.afterBind({ => built.readiness.markReady(); ready.dec() })
spawn { built.server.serve() }
ready.waitUntilZero()                               // 必须等绑定完成
let base = "http://127.0.0.1:${built.server.port}"  // 端口 0 → 读取真实端口
let client = ClientBuilder().noProxy().build()      // 忽略环境代理
```

1. **端口用 0**，让系统分配，避免并行测试抢端口；绑定后用 `server.port` 读真实端口。写死端口的测试在 CI 上会随机失败。
2. **`serve()` 阻塞**，必须 `spawn`；且必须用 `afterBind` + `SyncCounter` 等绑定完成，**不能靠 `sleep` 猜**。sleep 短了偶发失败，长了拖慢整个测试套件。
3. **`noProxy()`**，否则环境里的 `http_proxy` 会把 localhost 请求也代理走，本地能过 CI 挂。
4. **字段初始化顺序**：仓颉不允许在所有成员变量初始化完成前访问 `this` 的字段。fixture 里必须先把 `buildApp` 结果存到局部变量，全部字段赋值放最后，否则报 `'app' is not allowed to be accessed before all member variables are initialized`。

```cangjie
let built = buildApp(cfg, newLogger(cfg))   // 先存局部变量
// … 用 built 做绑定与等待 …
this.app = built                            // 字段赋值放最后
this.base = "http://127.0.0.1:${built.server.port}"
this.client = ClientBuilder().noProxy().build()
```

配置也从 `MapSource` 注入而不是改进程环境，端到端里把 `APP_MAX_BODY_BYTES` 调成 256 就能低成本地测超限路径。

## 契约覆盖矩阵

契约层面必须逐条断言，不能只测 happy path。**每个错误码至少一条用例**：

| 用例 | 断言 |
| --- | --- |
| 创建成功 | 201 + `Location` 头 + 响应体字段 |
| 请求体非法 JSON | 400 + `INVALID_ARGUMENT` |
| 缺必填字段 | 400 + `details[0].field == "email"` |
| 请求体超限 | 413 + `PAYLOAD_TOO_LARGE`（统一错误体，非引擎纯文本） |
| 邮箱重复 | 409 + `ALREADY_EXISTS` |
| 路径不存在 | 404 + 统一错误体 + 非空 `request_id` |
| 方法不对 | 405 + `METHOD_NOT_ALLOWED` |
| 路径参数非法 | 400 |
| 查询参数非法 | 400 |
| 资源不存在 | 404 |
| 分页 | `limit` / `items` 长度 |
| 指标端点 | 含 `cjweb_requests_total` |
| 请求 ID 透传 | 响应头等于传入值 |
| 安全响应头 | `X-Content-Type-Options: nosniff` |

交付前对运行中的服务按矩阵再打一遍，作为独立复核：未知路径 404、方法不对 405 + `Allow`、非法 JSON 400、请求体超限 413、请求 ID 透传。每项都要求 `error.code` / `error.message` / `error.request_id` 非空。超限项是主要复核点：引擎级 413 会绕过中间件，返回纯文本 `The content too large.` 而不是统一 JSON。

## 测试约定

- 测试文件命名 `xxx_test.cj`，与被测源码同目录同包；测试模式下 `unittest` 自动导入。
- `@Assert` 快速失败、`@Expect` 软失败；`@ExpectThrows[T]` 断言异常类型。
- **枚举断言用 `match` 而不是 `@Expect`**，因为自定义枚举默认没实现 `Equatable`。
- 命令：`cjpm test`；按包过滤 `cjpm test src/web`。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 用固定端口 | 并行测试抢端口，CI 随机失败 |
| 用 `sleep` 等待启动 | 偶发失败或拖慢套件 |
| 不加 `noProxy()` | 有代理的环境里全部失败 |
| fixture 里提前访问 `this` 字段 | 编译不过，且报错信息容易被误读成别的问题 |
| 测试改进程环境变量 | 并行测试互相干扰 |
| 只测 happy path | 错误契约实际上没有任何保护 |
| 用 `@Expect` 断言枚举 | 编译不过（未实现 `Equatable`） |
