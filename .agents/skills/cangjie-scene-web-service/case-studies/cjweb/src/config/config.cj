package cjweb.config

import std.collection.*
import std.convert.*
import std.env.*

public class ConfigException <: Exception {
    public init(message: String) {
        super(message)
    }
}

/**
 * 配置来源抽象：进程环境是其中一种实现。
 * 测试通过 MapSource 注入，不污染进程环境。
 */
public interface ConfigSource {
    func get(key: String): ?String
}

public class EnvSource <: ConfigSource {
    public func get(key: String): ?String {
        return getVariable(key)
    }
}

public class MapSource <: ConfigSource {
    private let data: HashMap<String, String>

    public init(data: HashMap<String, String>) {
        this.data = data
    }

    public func get(key: String): ?String {
        return data.get(key)
    }
}

public struct AppConfig {
    public let appEnv: String
    public let host: String
    public let port: UInt16
    public let logLevel: String
    public let readHeaderTimeoutMs: Int64
    public let writeTimeoutMs: Int64
    public let maxBodyBytes: Int64

    public init(
        appEnv!: String,
        host!: String,
        port!: UInt16,
        logLevel!: String,
        readHeaderTimeoutMs!: Int64,
        writeTimeoutMs!: Int64,
        maxBodyBytes!: Int64
    ) {
        this.appEnv = appEnv
        this.host = host
        this.port = port
        this.logLevel = logLevel
        this.readHeaderTimeoutMs = readHeaderTimeoutMs
        this.writeTimeoutMs = writeTimeoutMs
        this.maxBodyBytes = maxBodyBytes
    }
}

func readString(src: ConfigSource, key: String, fallback: String): String {
    match (src.get(key)) {
        case Some(v) where v.trimAscii().size > 0 => v.trimAscii()
        case _ => fallback
    }
}

func readInt(src: ConfigSource, key: String, fallback: Int64, errors: ArrayList<String>): Int64 {
    match (src.get(key)) {
        case Some(v) =>
            match (Int64.tryParse(v.trimAscii())) {
                case Some(n) => n
                case None =>
                    errors.add("${key}: 不是合法整数（实际值 \"${v}\"）")
                    fallback
            }
        case None => fallback
    }
}

func joinLines(items: ArrayList<String>): String {
    let sb = StringBuilder()
    var first = true
    for (it in items) {
        if (!first) {
            sb.append("; ")
        }
        sb.append(it)
        first = false
    }
    return sb.toString()
}

/**
 * 一次性加载并校验全部配置：所有错误一起报出，不是遇到第一个就退出。
 * 启动期失败优于运行期失败。
 */
public func loadConfig(src: ConfigSource): AppConfig {
    let errors = ArrayList<String>()

    let appEnv = readString(src, "APP_ENV", "dev")
    if (appEnv != "dev" && appEnv != "test" && appEnv != "prod") {
        errors.add("APP_ENV: 只能是 dev/test/prod（实际值 \"${appEnv}\"）")
    }

    let host = readString(src, "APP_HOST", "127.0.0.1")

    let portRaw = readInt(src, "APP_PORT", 8080, errors)
    if (portRaw < 0 || portRaw > 65535) {
        errors.add("APP_PORT: 必须在 0..65535 之间（实际值 ${portRaw}）")
    }

    let logLevel = readString(src, "APP_LOG_LEVEL", "info").toAsciiLower()
    if (logLevel != "trace" && logLevel != "debug" && logLevel != "info" && logLevel != "warn" &&
        logLevel != "error") {
        errors.add("APP_LOG_LEVEL: 未知级别 \"${logLevel}\"")
    }

    let readHeaderTimeoutMs = readInt(src, "APP_READ_HEADER_TIMEOUT_MS", 5000, errors)
    if (readHeaderTimeoutMs <= 0) {
        errors.add("APP_READ_HEADER_TIMEOUT_MS: 必须为正数")
    }

    let writeTimeoutMs = readInt(src, "APP_WRITE_TIMEOUT_MS", 10000, errors)
    if (writeTimeoutMs <= 0) {
        errors.add("APP_WRITE_TIMEOUT_MS: 必须为正数")
    }

    let maxBodyBytes = readInt(src, "APP_MAX_BODY_BYTES", 1048576, errors)
    if (maxBodyBytes <= 0) {
        errors.add("APP_MAX_BODY_BYTES: 必须为正数")
    }

    if (errors.size > 0) {
        throw ConfigException("配置校验失败: ${joinLines(errors)}")
    }

    return AppConfig(
        appEnv: appEnv,
        host: host,
        port: UInt16(portRaw),
        logLevel: logLevel,
        readHeaderTimeoutMs: readHeaderTimeoutMs,
        writeTimeoutMs: writeTimeoutMs,
        maxBodyBytes: maxBodyBytes
    )
}

/** 配置摘要用于启动日志；此处集中做脱敏，禁止直接打印整个环境。 */
public func redactedSummary(cfg: AppConfig): String {
    return "env=${cfg.appEnv} addr=${cfg.host}:${cfg.port} log=${cfg.logLevel} maxBody=${cfg.maxBodyBytes}"
}
