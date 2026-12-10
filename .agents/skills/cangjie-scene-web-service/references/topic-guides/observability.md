# 可观测性

> 源码见 [`web/metrics.cj`](../../case-studies/cjweb/src/web/metrics.cj)、[`api/system_api.cj`](../../case-studies/cjweb/src/api/system_api.cj)。

## 健康检查：存活与就绪必须分开

| 端点 | 语义 | 失败后果 |
| --- | --- | --- |
| `/healthz` | 进程还活着吗；**不查任何依赖** | 容器被杀掉重建 |
| `/readyz` | 能接流量吗；启动未完成或正在下线时 503 | 负载均衡摘流量，容器不重建 |

**把依赖检查放进 `/healthz` 是经典事故源**：下游数据库抖动 → 所有实例的存活探针同时失败 → 编排系统把整个集群连环重启 → 数据库被重连风暴打得更惨。存活探针只应该回答「这个进程还能响应吗」。

就绪状态用一个原子布尔表示，`afterBind` 回调里 `markReady()`，准备下线时 `markUnready()`：

```cangjie
public class Readiness {
    private let ready = AtomicBool(false)
    public func markReady(): Unit { ready.store(true) }
    public func markUnready(): Unit { ready.store(false) }
    public func isReady(): Bool { return ready.load() }
}
```

`/readyz` 未就绪时抛 `Unavailable` 而不是直接写 503——这样它也走统一错误体。

## 指标

指标集合在**构造期一次性建好**，运行期只做原子读写、不再插入键。这样 `HashMap` 本身是只读的，**不需要并发容器也没有竞态**：

```cangjie
public init() {
    for (name in ["requests_total", "responses_2xx", "responses_4xx", "responses_5xx",
        "request_duration_ms_sum", "panics_total"]) {
        counters.add(name, AtomicInt64(0))
    }
}
```

取不到的键抛内部错误——写错指标名会在第一次触发时炸出来，而不是静默丢数据。

| 指标 | 类型 | 说明 |
| --- | --- | --- |
| `cjweb_requests_total` | counter | 总请求数 |
| `cjweb_responses_total{class}` | counter | 按 2xx/4xx/5xx 分类 |
| `cjweb_request_duration_ms_sum` | counter | 耗时累计 |
| `cjweb_panics_total` | counter | 未处理异常数（**告警首选项**） |
| `cjweb_in_flight_requests` | gauge | 并发中请求数 |

`/metrics` 输出 Prometheus 文本格式，可直接抓取。

**`panics_total` 是最该配告警的指标**：它精确对应「代码里有 bug 导致未处理异常」，不像 5xx 那样会被下游超时之类的外部原因污染。

> **耗时指标的使用边界。** 参考实现按毫秒记录耗时，短请求可能记为 0；仅有累计和不能计算 P99。需要分位数时，应设计相应的采样或分桶指标，不能直接从此计数器推算。

## in-flight 计数必须用 try/finally

```cangjie
metrics.enter()
try { next(ctx) } finally { metrics.leave(); metrics.record(ctx.status, ctx.elapsedMillis()) }
```

漏掉 `finally` 的话，一次异常就让 gauge 永久偏高，最后这个指标彻底不可信。

## 请求 ID 三处贯穿

日志、响应头、错误体。任缺其一都会在排障时断链：

- 只有日志 → 用户报障时没有可给的值
- 只有响应头 → 错误场景下客户端不一定记录响应头
- 只有错误体 → 成功请求无法追踪

实现见[日志](./logging.md)。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| `/healthz` 里查数据库 | 依赖抖动引发集群连环重启 |
| 运行期动态插入指标键 | HashMap 并发写，数据竞争 |
| 不区分存活与就绪 | 要么滚动更新时打到未就绪实例，要么依赖故障时容器被杀 |
| in-flight 不用 finally | gauge 永久漂移 |
| 只统计 5xx 不统计 panics | 无法区分「下游挂了」和「自己有 bug」 |
