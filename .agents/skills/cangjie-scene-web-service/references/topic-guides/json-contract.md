# JSON 契约

> API 签名以 `cangjie-stdx` 的 json 专题为权威，本篇只讲 Web 服务场景下的选择与易错点。源码见 [`api/user_api.cj`](../../case-studies/cjweb/src/api/user_api.cj)、[`web/problem.cj`](../../case-studies/cjweb/src/web/problem.cj)。

## 两套 API 的选择

| 场景 | 选择 |
| --- | --- |
| 构建响应体、解析已知结构的小请求体 | `stdx.encoding.json`（`JsonObject` / `JsonValue.fromStr`） |
| 大数据量、流式、自定义类型互转 | `stdx.encoding.json.stream`（`JsonReader` / `JsonWriter`） |

参考实现在 API 层用数据层 API，因为请求体小、字段少，且需要「字段缺失 vs 类型不对」的精确错误——流式 API 拿这个区分要自己维护状态机。

## 解析外部输入一律用 `get()`

```cangjie
match (obj.get(field)) {
    case Some(v) =>
        match (v.kind()) {
            case JsString => v.asString().getValue()
            case _ => issues.add((field, "必须是字符串")); ""
        }
    case None => issues.add((field, "缺少必填字段")); ""
}
```

- `obj.get(k)` 返回 `Option`；`obj[k]` 键不存在直接抛异常。**解析用户输入永远用 `get`。**
- 用 `kind()` 区分「字段缺失」与「类型不对」。这两者对调用方是完全不同的问题：一个是漏传，一个是传错类型，合并成一句「参数错误」会让对方猜。
- `obj["k"]` 只在**自己刚构造的对象**或测试断言里用，那里键一定存在。

## 解析失败是 400，不是 500

```cangjie
public func bodyJson(): JsonObject {
    let raw = bodyString()
    if (raw.trimAscii().size == 0) { throw invalidArgument("请求体不能为空") }
    try {
        return JsonValue.fromStr(raw).asObject()
    } catch (e: Exception) {
        throw AppException(InvalidArgument, "请求体不是合法 JSON 对象", e.message)
    }
}
```

`JsonValue.fromStr` 与 `asObject()` 失败都抛 `JsonException`。让它冒泡就会被兜底分支变成 500 并计入 `panics_total`，把客户端的错误算成自己的故障。转换点收敛在 `Ctx.bodyJson()` 一处。

注意 `e.message` 进的是 `internalDetail`，不是 `publicMessage`——解析器的错误描述是内部信息。

## 手写映射，不做隐式绑定

DTO 与领域实体分开手写映射（`userToJson`），不把领域对象直接序列化。领域字段改名不应该悄悄改变对外 API；隐式绑定会让一次内部重构变成一次破坏性的接口变更。

代价是每个实体多写一个函数，收益是对外契约的每一次变化都是显式的一行代码修改。

## 易错点

- **`JsonArray.size()` 是方法不是属性。** 写 `.size` 会报 `invalid binary operator '<=' on type '() -> Int64'`——错误信息指向运算符，不指向真正的问题，容易卡住。
- `JsonInt`、`JsonString`、`JsonObject`、`JsonArray` 构造后用 `put` / `add` 装配；`toString()` 得到紧凑串。
- 响应体统一由 `Ctx.json(status, value)` 写出，它顺带设 Content-Type 与 `X-Request-Id`。

## 典型错误

| 错误 | 后果 |
| --- | --- |
| 直接序列化领域对象 | 改字段名就破坏 API |
| 用 `obj["k"]` 解析用户输入 | 缺字段变成 500 |
| 不区分缺字段与类型错 | 调用方只能靠猜 |
| `JsonException` 不转换 | 客户端错误被计成服务故障并触发告警 |
