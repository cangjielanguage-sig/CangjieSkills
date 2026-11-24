package cjweb.api

import cjweb.errors.*
import cjweb.web.*
import std.sync.AtomicBool
import stdx.encoding.json.*

/**
 * 存活与就绪分开：
 * - /healthz 只回答「进程还在吗」，不查依赖，否则依赖抖动会导致容器被杀重建；
 * - /readyz 回答「能接流量吗」，启动未完成或正在优雅下线时返回 503，让负载均衡先摘流量。
 */
public class Readiness {
    private let ready = AtomicBool(false)

    public func markReady(): Unit {
        ready.store(true)
    }

    public func markUnready(): Unit {
        ready.store(false)
    }

    public func isReady(): Bool {
        return ready.load()
    }
}

public class SystemApi {
    private let metrics: Metrics
    private let readiness: Readiness
    private let version: String
    private let appEnv: String

    public init(metrics: Metrics, readiness: Readiness, version: String, appEnv: String) {
        this.metrics = metrics
        this.readiness = readiness
        this.version = version
        this.appEnv = appEnv
    }

    public func mount(router: Router): Unit {
        router.get("/healthz", {ctx => this.health(ctx)})
        router.get("/readyz", {ctx => this.ready(ctx)})
        router.get("/metrics", {ctx => this.metricsText(ctx)})
        router.get("/version", {ctx => this.versionInfo(ctx)})
    }

    private func health(ctx: Ctx): Unit {
        let body = JsonObject()
        body.put("status", JsonString("ok"))
        ctx.json(200, body)
    }

    private func ready(ctx: Ctx): Unit {
        if (!readiness.isReady()) {
            throw AppException(Unavailable, "服务尚未就绪")
        }
        let body = JsonObject()
        body.put("status", JsonString("ready"))
        ctx.json(200, body)
    }

    private func metricsText(ctx: Ctx): Unit {
        ctx.text(200, metrics.render())
    }

    private func versionInfo(ctx: Ctx): Unit {
        let body = JsonObject()
        body.put("version", JsonString(version))
        body.put("env", JsonString(appEnv))
        ctx.json(200, body)
    }
}
