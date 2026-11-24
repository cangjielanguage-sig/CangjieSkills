package cjweb.web

import cjweb.errors.*
import std.collection.*

/**
 * 唯一的错误出口：handler 只管抛，状态码、错误码和响应体在这里成型。
 * 未知异常一律降级成 500 + 通用文案，异常原文只进日志。
 */
public func errorMapper(metrics: Metrics): Middleware {
    return {
        next => {
            ctx =>
            try {
                next(ctx)
            } catch (e: AppException) {
                let status = statusOf(e.kind)
                if (status >= 500) {
                    ctx.log.error(e.publicMessage, ("code", codeOf(e.kind)), ("detail", e.internalDetail),
                        ("path", ctx.path))
                } else {
                    ctx.log.warn(e.publicMessage, ("code", codeOf(e.kind)), ("detail", e.internalDetail),
                        ("path", ctx.path))
                }
                ctx.json(status, errorBody(e.kind, e.publicMessage, ctx.requestId, e.violations))
            } catch (e: Exception) {
                metrics.incBy("panics_total", 1)
                ctx.log.error("未处理异常", ("exception", e.toString()), ("path", ctx.path))
                ctx.json(500, errorBody(Internal, "服务器内部错误", ctx.requestId, ArrayList<FieldViolation>()))
            }
        }
    }
}

/** 访问日志放在最外层，才能记录到错误映射之后的最终状态码。 */
public func accessLog(): Middleware {
    return {
        next => {
            ctx =>
            next(ctx)
            ctx.log.info("access", ("method", ctx.method), ("path", ctx.path), ("status", Int64(ctx.status)),
                ("duration_ms", ctx.elapsedMillis()), ("remote", ctx.http.request.remoteAddr))
        }
    }
}

public func metricsCollector(metrics: Metrics): Middleware {
    return {
        next => {
            ctx =>
            metrics.enter()
            try {
                next(ctx)
            } finally {
                metrics.leave()
                metrics.record(ctx.status, ctx.elapsedMillis())
            }
        }
    }
}

public func securityHeaders(): Middleware {
    return {
        next => {
            ctx =>
            ctx.http.responseBuilder.header("X-Content-Type-Options", "nosniff")
            ctx.http.responseBuilder.header("Cache-Control", "no-store")
            next(ctx)
        }
    }
}
