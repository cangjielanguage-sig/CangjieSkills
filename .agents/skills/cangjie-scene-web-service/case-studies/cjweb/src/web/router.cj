package cjweb.web

import cjweb.errors.*
import std.collection.*
import std.sync.AtomicInt64
import stdx.log.*
import stdx.net.http.*

public type Handler = (Ctx) -> Unit

public type Middleware = (Handler) -> Handler

struct Route {
    let method: String
    let segments: Array<String>
    let handler: Handler

    init(method: String, pattern: String, handler: Handler) {
        this.method = method.toAsciiUpper()
        this.segments = splitPath(pattern)
        this.handler = handler
    }
}

public enum Lookup {
    | Found(Handler, HashMap<String, String>)
    | WrongMethod(ArrayList<String>)
    | NoRoute
}

/** "/api/v1/users/42/" -> ["api","v1","users","42"]，根路径得到空数组。 */
public func splitPath(path: String): Array<String> {
    let out = ArrayList<String>()
    for (seg in path.split("/")) {
        if (seg.size > 0) {
            out.add(seg)
        }
    }
    return out.toArray()
}

/**
 * 路径模板匹配：`{name}` 为路径参数，其余为字面量。
 * 纯函数、不碰 HTTP 类型，因此可以脱离服务器单测。
 */
public func matchSegments(pattern: Array<String>, actual: Array<String>): ?HashMap<String, String> {
    if (pattern.size != actual.size) {
        return None
    }
    let params = HashMap<String, String>()
    for (i in 0..pattern.size) {
        let p = pattern[i]
        if (p.size > 2 && p.startsWith("{") && p.endsWith("}")) {
            let name = p[1..p.size - 1]
            if (actual[i].size == 0) {
                return None
            }
            params.add(name, actual[i])
        } else if (p != actual[i]) {
            return None
        }
    }
    return params
}

/**
 * 路由表 + 中间件链。实现 HttpRequestDistributor，
 * 因此 stdx 的默认分发器被完全替换，方法匹配与路径参数由这里负责。
 */
public class Router <: HttpRequestDistributor {
    private let routes = ArrayList<Route>()
    private let middlewares = ArrayList<Middleware>()
    private let logger: Logger
    private let seq = AtomicInt64(0)
    private let nodeId: String
    private let bodyLimit: Int64

    public init(logger: Logger, nodeId: String, bodyLimit: Int64) {
        this.logger = logger
        this.nodeId = nodeId
        this.bodyLimit = bodyLimit
    }

    /** 先注册的中间件在最外层。 */
    public func use(mw: Middleware): Router {
        middlewares.add(mw)
        return this
    }

    public func add(method: String, pattern: String, handler: Handler): Router {
        routes.add(Route(method, pattern, handler))
        return this
    }

    public func get(pattern: String, handler: Handler): Router {
        return add("GET", pattern, handler)
    }

    public func post(pattern: String, handler: Handler): Router {
        return add("POST", pattern, handler)
    }

    public func put(pattern: String, handler: Handler): Router {
        return add("PUT", pattern, handler)
    }

    public func delete(pattern: String, handler: Handler): Router {
        return add("DELETE", pattern, handler)
    }

    /** 区分「路径不存在」和「路径存在但方法不对」，后者要返回 405 + Allow。 */
    public func lookup(method: String, path: String): Lookup {
        let actual = splitPath(path)
        let allowed = ArrayList<String>()
        let upper = method.toAsciiUpper()
        for (r in routes) {
            match (matchSegments(r.segments, actual)) {
                case Some(params) =>
                    if (r.method == upper) {
                        return Found(r.handler, params)
                    }
                    if (!allowed.contains(r.method)) {
                        allowed.add(r.method)
                    }
                case None => ()
            }
        }
        if (allowed.size > 0) {
            return WrongMethod(allowed)
        }
        return NoRoute
    }

    private func requestIdFor(httpCtx: HttpContext): String {
        match (httpCtx.request.headers.getFirst("X-Request-Id")) {
            case Some(v) where v.size > 0 && v.size <= 128 => v
            case _ => "${nodeId}-${seq.fetchAdd(1)}"
        }
    }

    private func wrap(terminal: Handler): Handler {
        var h = terminal
        var i = middlewares.size - 1
        while (i >= 0) {
            h = middlewares[i](h)
            i--
        }
        return h
    }

    /**
     * 404/405 也走完整中间件链，这样访问日志、指标和错误响应格式
     * 对「命中路由」和「未命中路由」是同一套，不会出现两种错误体。
     */
    func dispatch(httpCtx: HttpContext): Unit {
        let path = httpCtx.request.url.path
        let (terminal, params) = match (lookup(httpCtx.request.method, path)) {
            case Found(h, p) => (h, p)
            case WrongMethod(allowed) =>
                let allowHeader = joinWith(allowed, ", ")
                let h: Handler = {
                    ctx =>
                    ctx.http.responseBuilder.header("Allow", allowHeader)
                    throw AppException(MethodNotAllowed, "方法 ${ctx.method} 不被 ${ctx.path} 支持")
                }
                (h, HashMap<String, String>())
            case NoRoute =>
                let h: Handler = {ctx => throw notFound("找不到资源 ${ctx.path}")}
                (h, HashMap<String, String>())
        }

        let requestId = requestIdFor(httpCtx)
        let ctx = Ctx(httpCtx, params, requestId, logger.withAttrs(("request_id", requestId)), bodyLimit)
        wrap(terminal)(ctx)
    }

    // ---- HttpRequestDistributor ----

    public func register(path: String, handler: HttpRequestHandler): Unit {
        add("GET", path, {ctx => handler.handle(ctx.http)})
    }

    public func register(path: String, handler: (HttpContext) -> Unit): Unit {
        add("GET", path, {ctx => handler(ctx.http)})
    }

    /** 方法与路径参数匹配都在 dispatch 里做，因此这里对任何路径返回同一个分发入口。 */
    public func distribute(_: String): HttpRequestHandler {
        return FuncHandler({httpCtx => this.dispatch(httpCtx)})
    }
}

public func joinWith(items: ArrayList<String>, sep: String): String {
    let sb = StringBuilder()
    var first = true
    for (it in items) {
        if (!first) {
            sb.append(sep)
        }
        sb.append(it)
        first = false
    }
    return sb.toString()
}
