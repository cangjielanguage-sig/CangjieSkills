# 统一错误契约

> 源码见 [`errors/errors.cj`](../../case-studies/cjweb/src/errors/errors.cj)、[`web/problem.cj`](../../case-studies/cjweb/src/web/problem.cj)、[`web/middleware.cj`](../../case-studies/cjweb/src/web/middleware.cj)。

## 错误模型

```cangjie
public enum ErrorKind {
    | InvalidArgument | Unauthenticated | PermissionDenied | NotFound
    | MethodNotAllowed | AlreadyExists | PayloadTooLarge | Internal | Unavailable
}

public class AppException <: Exception {
    public let kind: ErrorKind
    public let publicMessage: String       // 返回给调用方
    public let internalDetail: String      // 只进日志
    public let violations: ArrayList<FieldViolation>
}
```

**`publicMessage` 与 `internalDetail` 分开是这套模型的核心。** 内部细节（SQL 片段、上游返回、文件路径）只进日志；调用方只看到能指导他改请求的信息。二者合一必然导致其中一方被牺牲：要么日志缺细节没法查，要么响应体泄露实现。

`ErrorKind` 定义在 `errors` 包，**不认识 HTTP**。service 抛 `notFound(...)` 时不需要 import web 层。

## 映射表（唯一映射点）

映射独占在 `web/problem.cj`：

| ErrorKind | HTTP | code |
| --- | --- | --- |
| InvalidArgument | 400 | `INVALID_ARGUMENT` |
| Unauthenticated | 401 | `UNAUTHENTICATED` |
| PermissionDenied | 403 | `PERMISSION_DENIED` |
| NotFound | 404 | `NOT_FOUND` |
| MethodNotAllowed | 405 | `METHOD_NOT_ALLOWED` |
| AlreadyExists | 409 | `ALREADY_EXISTS` |
| PayloadTooLarge | 413 | `PAYLOAD_TOO_LARGE` |
| Internal | 500 | `INTERNAL` |
| Unavailable | 503 | `UNAVAILABLE` |

用 `match` 穷举而不是 `HashMap` 查表：新增一个 `ErrorKind` 时编译器会强制你补上映射，漏掉不会等到运行期。

## 统一响应体

```json
{
  "error": {
    "code": "INVALID_ARGUMENT",
    "message": "请求参数校验失败",
    "request_id": "node-204650-0",
    "details": [{"field": "email", "issue": "缺少必填字段"}]
  }
}
```

- `code` 是稳定契约，客户端按它分支；`message` 是给人看的，可以随时改文案。反过来做（让客户端解析 message）会导致文案不能动。
- `request_id` 一定出现在错误体里。用户报障时直接给这个值就能定位到日志。
- `details` 只在字段级校验失败时出现。

## 字段问题必须一次报全

早期实现遇到第一个缺失字段就抛，调用方补一个字段重试一次，来回三轮。改成先收集再抛：

```cangjie
let issues = ArrayList<(String, String)>()
let name = requiredString(obj, "name", issues)
let email = requiredString(obj, "email", issues)
if (issues.size > 0) { throw validationFailed(issues) }
```

`requiredString` 遇到问题时把 `(字段, 问题)` 追加进 `issues` 并返回空串，由调用方统一决定何时抛。领域层的 `validateNewUser` 同样返回列表而不是抛异常，这样领域规则不依赖异常模型。

## 协议层缺口：引擎 413 绕过中间件

> 这是本 Skill 最重要的一条行为事实。

把 `ServerBuilder.maxRequestBodySize` 设成业务上限后，超限请求得到的是：

```console
HTTP/1.1 413 Request Entity Too Large
connection: close
content-length: 22

The content too large.
```

纯文本、无 `X-Request-Id`、**没有任何访问日志**。因为这个 413 由 stdx 引擎在解析阶段直接产生，根本没进入 `HttpRequestDistributor`，中间件链一行都没跑。

**结论：引擎级限制无法纳入统一错误契约。** 方案是双层限制：

```cangjie
// 引擎上限只作硬兜底（对外承诺上限的 8 倍）
.maxRequestBodySize(cfg.maxBodyBytes * 8)
```

```cangjie
// 真正对外承诺的上限在应用层判断，分块读取、边读边计数
public func bodyString(): String {
    let chunk = Array<UInt8>(8192, repeat: 0)
    let acc = ByteBuffer()
    var total: Int64 = 0
    var n = this.http.request.body.read(chunk)
    while (n > 0) {
        total += n
        if (total > bodyLimit) {
            throw AppException(PayloadTooLarge, "请求体超过 ${bodyLimit} 字节上限")
        }
        acc.write(chunk[0..n])
        n = this.http.request.body.read(chunk)
    }
    return String.fromUtf8(readToEnd(acc))
}
```

这样超限得到的是带 `request_id` 的标准 JSON 413，且有访问日志。引擎上限仍然保留，防的是「体积大到应用层读都不该读」的攻击。端到端用例 `oversizedBodyReturnsUnifiedError` 断言了这一点。

**任何声称「全站统一错误格式」的方案，都必须同时列出协议层例外。** 应用层错误映射只能覆盖进入中间件链的请求。

## 兜底分支

`errorMapper` 的第二个 catch 处理一切非 `AppException`：

```cangjie
} catch (e: Exception) {
    metrics.incBy("panics_total", 1)
    ctx.log.error("未处理异常", ("exception", e.toString()), ("path", ctx.path))
    ctx.json(500, errorBody(Internal, "服务器内部错误", ctx.requestId, ArrayList<FieldViolation>()))
}
```

三点：计数 `panics_total`（告警首选项）、异常原文进日志、**对外只给通用文案**。异常原文永远不进响应体。

日志级别按状态码分：≥500 用 `error`，其余用 `warn`。400 是调用方的问题，刷 error 会让告警失真。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| `JsonException` 冒泡成 500 | 客户端发了坏 JSON 却看到「服务器错误」，还触发告警 |
| 业务层直接写 404 响应 | 错误格式分裂，且业务规则与 HTTP 焊死 |
| 异常 message 直接回给调用方 | 泄露内部实现，且文案不可控 |
| 用 `HashMap` 存状态码映射 | 新增 ErrorKind 时漏映射，运行期才发现 |
| 引擎上限直接设成业务上限 | 超限响应是纯文本，「统一错误格式」承诺不成立 |
| 400 和 500 用同一个日志级别 | 告警被客户端错误淹没 |
