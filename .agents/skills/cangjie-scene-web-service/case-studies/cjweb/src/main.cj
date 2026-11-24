package cjweb

import cjweb.config.*
import stdx.log.*

main(): Int64 {
    // 配置错误在启动期一次性报出并以非零码退出，不带着半截配置跑起来。
    let cfg = try {
        loadConfig(EnvSource())
    } catch (e: ConfigException) {
        eprintln("[FATAL] ${e.message}")
        return 78 // EX_CONFIG
    }

    let logger = newLogger(cfg)
    setGlobalLogger(logger)
    logger.info("starting", ("config", redactedSummary(cfg)), ("version", APP_VERSION))

    let app = buildApp(cfg, logger)
    app.server.afterBind({
        =>
        app.readiness.markReady()
        logger.info("listening", ("addr", "${cfg.host}:${app.server.port}"))
    })
    app.server.onShutdown({=> logger.info("stopped")})

    // serve() 阻塞当前线程直到服务关闭。
    app.server.serve()
    return 0
}
