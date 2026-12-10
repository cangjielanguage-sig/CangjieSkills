# 日志

> 源码见 [`app.cj`](../../case-studies/cjweb/src/app.cj)（logger 构造）、[`web/middleware.cj`](../../case-studies/cjweb/src/web/middleware.cj)（访问日志）。

## 直接用 stdx 内置的 `JsonLogger`，不要自研

`stdx.logger` 官方提供三个 `Logger` 实现：

| 实现 | 用途 |
| --- | --- |
| `SimpleLogger` | 传统文本格式，人眼友好，适合开发期 |
| `TextLogger` | 文本 KV 格式 |
| **`JsonLogger`** | 一行一条 JSON，直接可被日志系统摄取，生产首选 |

> **注意信息源的层次差异。** 速查层 `cangjie-stdx/log` 只提到 `SimpleLogger`，而 `cangjie-original-docs/libs_stdx/logger/` 三个类的签名、示例都是全的。调研中因为只读了速查层就自己实现了一版 JSON logger，编译通过后才因为 `error: ambiguous use of 'JsonLogger'` 发现与内置类重名。**速查层未提及 ≠ 不存在**，涉及「有没有现成实现」的判断要往下翻一层。

另有一个 `CommonLogger` 符号存在于 `libstdx.logger.so` 中，但**不在官方 API 列表内**（原始文档 0 处提及），应视为内部实现，不要使用。

按环境选实现：

```cangjie
let logger: Logger = if (cfg.appEnv == "dev") { SimpleLogger(getStdOut()) } else { JsonLogger(getStdOut()) }
logger.level = logLevelOf(cfg.logLevel)
```

生产实际输出：

```json
{"time":"2026-08-25T16:22:08+08:00","level":"INFO","msg":"access","request_id":"node-204650-1","method":"GET","path":"/healthz","status":200,"duration_ms":0,"remote":"127.0.0.1:52482"}
```

`status` 和 `duration_ms` 是**数字**不是字符串——属性类型被保留了，日志系统可以直接聚合。这是用 `Attr` 传属性而不是拼字符串的直接收益。

## 引擎日志必须与应用日志分离

把应用 logger 直接传给 `ServerBuilder.logger()` 后，每一次**正常的**客户端断开都会打一条：

```text
WARN [thread#2][conn#1] [HttpEngineConn1#readRequest] exception: ConnectionException: Socket is closed.
```

`curl` 发一个请求就产生一条。公网服务上这是常态噪声，会把访问日志彻底淹没。方案是给引擎单独一个 logger 并调高级别：

```cangjie
public func newEngineLogger(cfg: AppConfig): Logger   // prod: ERROR, dev: WARN
```

这不是「关掉引擎日志」——引擎真正的错误仍然要看到，只是把「客户端断开」这种被误分类为 WARN 的常态事件过滤掉。

## 请求 ID 贯穿

- 优先复用调用方传入的 `X-Request-Id`（长度 1..128 才接受，防止超长头污染日志），否则生成 `node-{pid}-{seq}`。
- 通过 `logger.withAttrs(("request_id", id))` 生成子 logger 挂到 `Ctx`，该请求内所有日志自动带上，handler 不需要每次手动传。
- 同时写入响应头和错误体。三处一致，用户报障给一个值就能串起来。

端到端用例 `requestIdIsEchoedBack` 断言透传行为。跨服务调用时把它继续往下传，就能串起完整链路。

## 需要自定义 Logger 时的契约

若要接 OTLP 之类的自定义 sink，必须实现：

```text
Logger:     mut prop level / func log(record: LogRecord) / func withAttrs(Array<Attr>): Logger
            + Resource 的 close() 与 isClosed()
LogWriter:  writeNone / writeInt / writeBool / writeFloat / writeString / writeDateTime
            / writeDuration / writeException / writeKey / writeValue
            / startArray / endArray / startObject / endObject
```

**关键点：`LogValue` 没有实现 `ToString`，无法直接字符串化。** 取值只能通过 `value.writeTo(logWriter)` 回调，所以自定义 sink 必须同时实现 `LogWriter`。

上面这份成员清单是用 `class X <: LogWriter {}` 让编译器把未实现成员逐条报出来得到的。**这个手法值得固化**：需要确认某个抽象类型的完整契约时，故意写一个空实现比翻文档更快、更全，且不会因为文档滞后而出错。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 拼 JSON 字符串当结构化日志 | 字段类型丢失，日志系统无法聚合；引号转义踩坑 |
| 引擎和应用共用 logger | 访问日志被断连 WARN 淹没 |
| 自研 JSON logger | 与内置 `JsonLogger` 重名，返工 |
| 把 secret 放进 attrs | 凭据进日志系统，且难以事后清除 |
| 每个 handler 手动传 request_id | 总有地方漏，日志串不起来 |
