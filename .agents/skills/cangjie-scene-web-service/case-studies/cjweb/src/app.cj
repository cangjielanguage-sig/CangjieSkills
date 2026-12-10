package cjweb

import cjweb.api.*
import cjweb.config.*
import cjweb.service.*
import cjweb.store.*
import cjweb.web.*
import std.env.*
import stdx.log.*
import stdx.logger.*
import stdx.net.http.*

public let APP_VERSION = "0.1.0"

/** 组装好的应用：依赖在这里一次性接线，其余各层只接收已构造的依赖。 */
public class App {
    public let server: Server
    public let router: Router
    public let metrics: Metrics
    public let readiness: Readiness
    public let service: UserService

    public init(server: Server, router: Router, metrics: Metrics, readiness: Readiness, service: UserService) {
        this.server = server
        this.router = router
        this.metrics = metrics
        this.readiness = readiness
        this.service = service
    }
}

public func logLevelOf(name: String): LogLevel {
    match (name) {
        case "trace" => LogLevel.TRACE
        case "debug" => LogLevel.DEBUG
        case "warn" => LogLevel.WARN
        case "error" => LogLevel.ERROR
        case _ => LogLevel.INFO
    }
}

/** 开发期用人眼友好的行格式，其余环境用一行一条 JSON，方便日志系统直接摄取。 */
public func newLogger(cfg: AppConfig): Logger {
    let logger: Logger = if (cfg.appEnv == "dev") {
        SimpleLogger(getStdOut())
    } else {
        JsonLogger(getStdOut())
    }
    logger.level = logLevelOf(cfg.logLevel)
    return logger
}

/**
 * 服务器引擎日志与应用日志分开。
 * 引擎会把「客户端提前断开」记成 WARN（ConnectionException: Socket is closed），
 * 这在公网服务上是常态噪声，共用同一个 logger 会把访问日志淹掉。
 */
public func newEngineLogger(cfg: AppConfig): Logger {
    let logger: Logger = if (cfg.appEnv == "dev") {
        SimpleLogger(getStdOut())
    } else {
        JsonLogger(getStdOut())
    }
    logger.level = if (cfg.appEnv == "dev") {
        LogLevel.WARN
    } else {
        LogLevel.ERROR
    }
    return logger
}

/**
 * 组合根：唯一知道「谁依赖谁」的地方。
 * 中间件顺序即请求处理顺序，最先 use 的最外层。
 */
public func buildApp(cfg: AppConfig, logger: Logger): App {
    let metrics = Metrics()
    let readiness = Readiness()
    let store = UserStore()
    let service = UserService(store)

    let router = Router(logger, "node-${getProcessId()}", cfg.maxBodyBytes)
    router.use(accessLog())
    router.use(metricsCollector(metrics))
    router.use(securityHeaders())
    router.use(errorMapper(metrics))

    UserApi(service).mount(router)
    SystemApi(metrics, readiness, APP_VERSION, cfg.appEnv).mount(router)

    let server = ServerBuilder()
        .addr(cfg.host)
        .port(cfg.port)
        .distributor(router)
        .logger(newEngineLogger(cfg))
        .readHeaderTimeout(Duration.millisecond * cfg.readHeaderTimeoutMs)
        .writeTimeout(Duration.millisecond * cfg.writeTimeoutMs)
        // 引擎上限只作硬兜底（对外承诺上限的 8 倍）：超过它引擎会直接返回
        // 纯文本 413，绕过中间件；真正的业务上限在 Ctx.bodyString 中判断。
        .maxRequestBodySize(cfg.maxBodyBytes * 8)
        .build()

    return App(server, router, metrics, readiness, service)
}
