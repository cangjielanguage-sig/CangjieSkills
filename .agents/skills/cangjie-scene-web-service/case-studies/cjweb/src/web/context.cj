package cjweb.web

import cjweb.errors.*
import std.collection.*
import std.convert.*
import std.io.{ByteBuffer, readToEnd}
import std.time.MonoTime
import stdx.encoding.json.*
import stdx.log.*
import stdx.net.http.*

/**
 * 请求上下文：把 stdx 的 HttpContext 包一层，
 * 挂上路由参数、请求 ID、带请求维度属性的 logger 和已写入状态码。
 */
public class Ctx {
    public let http: HttpContext
    public let params: HashMap<String, String>
    public let requestId: String
    public let log: Logger
    public let startedAt: MonoTime
    public let bodyLimit: Int64
    public var responded: Bool = false
    public var status: UInt16 = 200

    public init(http: HttpContext, params: HashMap<String, String>, requestId: String, log: Logger,
        bodyLimit: Int64) {
        this.http = http
        this.params = params
        this.requestId = requestId
        this.log = log
        this.bodyLimit = bodyLimit
        this.startedAt = MonoTime.now()
    }

    public prop method: String {
        get() {
            this.http.request.method
        }
    }

    public prop path: String {
        get() {
            this.http.request.url.path
        }
    }

    /** 路由参数缺失属于路由表与 handler 不一致，是内部错误而不是客户端错误。 */
    public func param(name: String): String {
        match (params.get(name)) {
            case Some(v) => v
            case None => throw AppException(Internal, "服务器内部错误", "路由参数 ${name} 未在路径模板中声明")
        }
    }

    public func query(name: String): ?String {
        return this.http.request.form.get(name)
    }

    public func queryInt(name: String, fallback: Int64): Int64 {
        match (query(name)) {
            case Some(v) =>
                match (Int64.tryParse(v)) {
                    case Some(n) => n
                    case None => throw invalidArgument("查询参数 ${name} 不是合法整数")
                }
            case None => fallback
        }
    }

    public func header(name: String): ?String {
        return this.http.request.headers.getFirst(name)
    }

    /**
     * 分块读取并在应用层设限。
     *
     * 服务器自带的 maxRequestBodySize 会在引擎层直接返回纯文本 413，
     * 不经过任何中间件，错误体形状与业务错误不一致。因此把引擎上限设成
     * 硬性兜底（更大），真正对外承诺的上限在这里判断，才能返回统一错误体。
     */
    public func bodyString(): String {
        let chunk = Array<UInt8>(8192, repeat: 0)
        let acc = ByteBuffer()
        var total: Int64 = 0
        var n = this.http.request.body.read(chunk)
        while (n > 0) {
            total += n
            if (total > bodyLimit) {
                throw AppException(PayloadTooLarge, "请求体超过 ${bodyLimit} 字节上限")
            }
            acc.write(chunk[0..n])
            n = this.http.request.body.read(chunk)
        }
        return String.fromUtf8(readToEnd(acc))
    }

    /** 请求体解析失败是客户端错误，不能让 JsonException 冒泡成 500。 */
    public func bodyJson(): JsonObject {
        let raw = bodyString()
        if (raw.trimAscii().size == 0) {
            throw invalidArgument("请求体不能为空")
        }
        try {
            return JsonValue.fromStr(raw).asObject()
        } catch (e: Exception) {
            throw AppException(InvalidArgument, "请求体不是合法 JSON 对象", e.message)
        }
    }

    public func json(status: UInt16, value: JsonValue): Unit {
        this.status = status
        this.responded = true
        this.http.responseBuilder
            .status(status)
            .header("Content-Type", "application/json; charset=utf-8")
            .header("X-Request-Id", this.requestId)
            .body(value.toString())
    }

    public func text(status: UInt16, value: String): Unit {
        this.status = status
        this.responded = true
        this.http.responseBuilder
            .status(status)
            .header("Content-Type", "text/plain; charset=utf-8")
            .header("X-Request-Id", this.requestId)
            .body(value)
    }

    public func noContent(): Unit {
        this.status = 204
        this.responded = true
        this.http.responseBuilder.status(204).header("X-Request-Id", this.requestId)
    }

    public func elapsedMillis(): Int64 {
        return (MonoTime.now() - this.startedAt).toMilliseconds()
    }
}
