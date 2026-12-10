# 路由与中间件

> 源码见 [`web/router.cj`](../../case-studies/cjweb/src/web/router.cj)、[`web/middleware.cj`](../../case-studies/cjweb/src/web/middleware.cj)、[`web/context.cj`](../../case-studies/cjweb/src/web/context.cj)。

## 为什么必须替换默认分发器

stdx 默认分发器只按**路径字符串**注册与查找，缺三样东西：

| 缺失 | 后果 |
| --- | --- |
| 方法不参与匹配 | 同一路径的 GET 与 POST 无法分开注册，405 无从谈起 |
| 无路径参数 | `/users/{id}` 只能退化成前缀匹配后自己切字符串 |
| 无中间件概念 | 日志、指标、错误映射要在每个 handler 里重复写 |

实现 `HttpRequestDistributor` 就能完全接管路由：

```cangjie
public class Router <: HttpRequestDistributor {
    /** 方法与路径参数匹配都在 dispatch 里做，因此这里对任何路径返回同一个分发入口。 */
    public func distribute(_: String): HttpRequestHandler {
        return FuncHandler({httpCtx => this.dispatch(httpCtx)})
    }
}
```

四个要点：

- `distribute(path)` 对所有路径返回同一个 `FuncHandler`，真正的匹配放在 `dispatch` 里——因为只有到了 `dispatch` 才拿得到 `HttpContext`，才能读到请求方法。
- 用 `FuncHandler(lambda)` 包 lambda，就不必自己实现 `HttpRequestHandler` 接口。
- 接口要求的两个 `register` 重载必须实现（签名分别接收 `HttpRequestHandler` 和 `(HttpContext) -> Unit`）。
- 默认分发器非线程安全，**只能在 `serve()` 之前注册路由**。自定义分发器如需运行期动态注册要自己加锁；参考实现的路由表启动期一次建好、运行期只读，因此无锁安全。

## 匹配算法

把纯匹配逻辑做成不依赖任何 HTTP 类型的自由函数，才能脱离服务器单测：

```cangjie
public func splitPath(path: String): Array<String>          // "/a/b/" → ["a","b"]
public func matchSegments(pattern: Array<String>, actual: Array<String>): ?HashMap<String, String>
```

`{name}` 为路径参数，其余按字面量比较，段数不等直接失败。查找结果必须区分三种情况：

```cangjie
public enum Lookup {
    | Found(Handler, HashMap<String, String>)
    | WrongMethod(ArrayList<String>)   // 路径存在但方法不对 → 405 + Allow
    | NoRoute                          // 路径不存在 → 404
}
```

**把 405 和 404 分开不是洁癖**：客户端据此判断「我调错了方法」还是「这个资源不存在」，运维据此判断是不是路由表配错。405 必须带 `Allow` 头。

## 中间件链

```cangjie
public type Handler = (Ctx) -> Unit
public type Middleware = (Handler) -> Handler
```

链从内往外包裹，**先 `use` 的在最外层**：

```cangjie
router.use(accessLog())              // 最外层：记录最终状态码
router.use(metricsCollector(metrics))
router.use(securityHeaders())
router.use(errorMapper(metrics))     // 最内层：贴着 handler 兜异常
```

顺序有讲究，不能随手排：

- `accessLog` 必须在 `errorMapper` **外面**。放里面的话 handler 抛异常时记到的是异常发生前的状态码，日志里全是 200 而实际返回 500。
- `errorMapper` 必须贴着 handler，兜住 handler 抛出的一切。
- `metricsCollector` 用 `try/finally` 保证 in-flight 计数一定减回去，否则一次异常就让 gauge 永久漂移。

## 404/405 也要走完整中间件链

`dispatch` 为未命中的情况**合成一个「抛异常」的 terminal handler**，而不是直接写响应：

```cangjie
case NoRoute =>
    let h: Handler = {ctx => throw notFound("找不到资源 ${ctx.path}")}
    (h, HashMap<String, String>())
```

这样命中与未命中的错误体格式、访问日志、指标是同一套。直接在 `dispatch` 里写 404 响应会绕过中间件，产生第二种错误格式，客户端要写两套解析。端到端用例 `unknownPathReturnsUnifiedErrorEnvelope` 断言 404 同时具备统一错误体和非空 `request_id`。

## 请求上下文

`Ctx` 包住 `HttpContext`，挂上路由参数、请求 ID、带请求维度属性的 logger、已写入状态码，并提供收敛的读写口径：

| 方法 | 说明 |
| --- | --- |
| `param(name)` | 路径参数；缺失视为**内部错误**（路由表与 handler 不一致），不是 400 |
| `query(name)` / `queryInt(name, fallback)` | 查询参数，来自 `request.form`；解析失败 → 400 |
| `header(name)` | `headers.getFirst`，返回 `?String` |
| `bodyString()` | 分块读取 + 应用层大小上限，见[错误契约](./error-contract.md) |
| `bodyJson()` | 解析失败转成 400，绝不让 `JsonException` 冒泡成 500 |
| `json` / `text` / `noContent` | 统一设置状态码、Content-Type、`X-Request-Id`，并记录 status 供日志与指标使用 |

**收敛出口是关键**：只要响应都从这三个方法出去，`X-Request-Id` 与 status 记录就不会漏。handler 直接操作 `responseBuilder` 写 body 会绕过记录，访问日志和指标就错了。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 用前缀匹配替代路径参数 | `/users/123/orders` 会误命中 `/users/` |
| `serve()` 之后注册路由 | 默认分发器非线程安全，行为未定义 |
| 404/405 直接写响应 | 两种错误格式，访问日志与指标缺失 |
| 错误映射放最外层 | 访问日志记录不到最终状态码 |
| 中间件里 catch 后不重抛也不响应 | 请求静默挂起，客户端等到超时 |
| handler 绕过 `Ctx` 直接写 `responseBuilder` | status 未记录，日志与指标失真 |

## 验证方式

- 路由匹配做成纯函数后直接单测：`lookupFindsRouteAndParams`、`lookupReportsWrongMethodWithAllowList`、`lookupReportsNoRoute`、`lookupIsMethodCaseInsensitive`，见 [`web/router_test.cj`](../../case-studies/cjweb/src/web/router_test.cj)。
- 端到端断言 405 + `Allow`、404 + 统一错误体 + `request_id`。
