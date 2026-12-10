package cjweb.config

import std.collection.*

func source(pairs: Array<(String, String)>): MapSource {
    let map = HashMap<String, String>()
    for ((k, v) in pairs) {
        map.add(k, v)
    }
    return MapSource(map)
}

@Test
func defaultsApplyWhenNothingIsSet() {
    let cfg = loadConfig(source([]))
    @Expect(cfg.appEnv, "dev")
    @Expect(cfg.host, "127.0.0.1")
    @Expect(Int64(cfg.port), 8080)
    @Expect(cfg.logLevel, "info")
    @Expect(cfg.maxBodyBytes, 1048576)
}

@Test
func explicitValuesOverrideDefaults() {
    let cfg = loadConfig(source([("APP_ENV", "prod"), ("APP_HOST", "0.0.0.0"), ("APP_PORT", "9090"),
        ("APP_LOG_LEVEL", "WARN")]))
    @Expect(cfg.appEnv, "prod")
    @Expect(cfg.host, "0.0.0.0")
    @Expect(Int64(cfg.port), 9090)
    @Expect(cfg.logLevel, "warn")
}

@Test
func blankValueFallsBackToDefault() {
    let cfg = loadConfig(source([("APP_HOST", "   ")]))
    @Expect(cfg.host, "127.0.0.1")
}

@Test
func invalidPortIsRejectedAtStartup() {
    @ExpectThrows[ConfigException](loadConfig(source([("APP_PORT", "70000")])))
    @ExpectThrows[ConfigException](loadConfig(source([("APP_PORT", "abc")])))
}

@Test
func unknownEnumValuesAreRejected() {
    @ExpectThrows[ConfigException](loadConfig(source([("APP_ENV", "staging")])))
    @ExpectThrows[ConfigException](loadConfig(source([("APP_LOG_LEVEL", "verbose")])))
}

/** 多个错误必须一次性报出，不能只报第一个就退出。 */
@Test
func allErrorsAreReportedTogether() {
    try {
        loadConfig(source([("APP_ENV", "staging"), ("APP_PORT", "-1"), ("APP_MAX_BODY_BYTES", "0")]))
        @Fail("应当抛出 ConfigException")
    } catch (e: ConfigException) {
        @Expect(e.message.contains("APP_ENV"))
        @Expect(e.message.contains("APP_PORT"))
        @Expect(e.message.contains("APP_MAX_BODY_BYTES"))
    }
}

@Test
func summaryDoesNotLeakWholeEnvironment() {
    let cfg = loadConfig(source([("APP_PORT", "8081"), ("SECRET_TOKEN", "s3cr3t")]))
    let summary = redactedSummary(cfg)
    @Expect(summary.contains("8081"))
    @Expect(!summary.contains("s3cr3t"))
}
