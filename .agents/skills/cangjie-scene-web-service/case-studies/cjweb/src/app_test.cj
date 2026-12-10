package cjweb

import cjweb.config.*
import std.collection.*
import std.io.StringReader
import std.sync.SyncCounter
import stdx.encoding.json.*
import stdx.net.http.*

/**
 * 端到端测试：真起服务器、真发 HTTP 请求。
 * 端口固定为 0 由系统分配，避免并行测试抢端口。
 */
class ServerFixture {
    let app: App
    let client: Client
    let base: String

    init() {
        let map = HashMap<String, String>()
        map.add("APP_PORT", "0")
        map.add("APP_ENV", "test")
        map.add("APP_LOG_LEVEL", "error")
        map.add("APP_MAX_BODY_BYTES", "256")
        let cfg = loadConfig(MapSource(map))
        let built = buildApp(cfg, newLogger(cfg))

        // 端口 0 由系统分配，必须等 afterBind 回调后才能读到真实端口。
        let ready = SyncCounter(1)
        built.server.afterBind({
            =>
            built.readiness.markReady()
            ready.dec()
        })
        spawn {built.server.serve()}
        ready.waitUntilZero()

        this.app = built
        this.base = "http://127.0.0.1:${built.server.port}"
        this.client = ClientBuilder().noProxy().build()
    }

    func close(): Unit {
        client.close()
        app.server.close()
    }

    func get(path: String): (Int64, String) {
        let resp = client.get("${base}${path}")
        return (Int64(resp.status), StringReader(resp.body).readToEnd())
    }

    func postResponse(path: String, body: String): HttpResponse {
        return client.post("${base}${path}", body)
    }

    func post(path: String, body: String): (Int64, String) {
        let resp = postResponse(path, body)
        return (Int64(resp.status), StringReader(resp.body).readToEnd())
    }

    func send(method: String, path: String): HttpResponse {
        let req = HttpRequestBuilder().method(method).url("${base}${path}").build()
        return client.send(req)
    }
}

func errorCodeOf(body: String): String {
    return JsonValue.fromStr(body).asObject()["error"].asObject()["code"].asString().getValue()
}

@Test
class ApiEndToEndTests {
    var fx = Option<ServerFixture>.None

    @BeforeAll
    func setUp(): Unit {
        fx = ServerFixture()
    }

    @AfterAll
    func tearDown(): Unit {
        if (let Some(f) <- fx) {
            f.close()
        }
    }

    func server(): ServerFixture {
        return fx.getOrThrow()
    }

    @TestCase
    func healthzIsAlwaysOk() {
        let (status, body) = server().get("/healthz")
        @Expect(status, 200)
        @Expect(JsonValue.fromStr(body).asObject()["status"].asString().getValue(), "ok")
    }

    @TestCase
    func readyzReflectsReadiness() {
        let (status, _) = server().get("/readyz")
        @Expect(status, 200)
    }

    @TestCase
    func createReturns201WithLocation() {
        let resp = server().postResponse("/api/v1/users", ##"{"name":"Alice","email":"alice@example.com"}"##)
        let status = Int64(resp.status)
        let location = resp.headers.getFirst("Location") ?? ""
        let body = StringReader(resp.body).readToEnd()
        resp.close()

        @Expect(status, 201)
        let obj = JsonValue.fromStr(body).asObject()
        let id = obj["id"].asInt().getValue()
        @Expect(obj["name"].asString().getValue(), "Alice")
        @Expect(id > 0)
        @Expect(location, "/api/v1/users/${id}")
    }

    @TestCase
    func createRejectsMalformedJson() {
        let (status, body) = server().post("/api/v1/users", "{not json")
        @Expect(status, 400)
        @Expect(errorCodeOf(body), "INVALID_ARGUMENT")
    }

    @TestCase
    func createRejectsMissingFieldsWithDetails() {
        let (status, body) = server().post("/api/v1/users", ##"{"name":"NoEmail"}"##)
        @Expect(status, 400)
        let err = JsonValue.fromStr(body).asObject()["error"].asObject()
        @Expect(err["code"].asString().getValue(), "INVALID_ARGUMENT")
        @Expect(err["details"].asArray()[0].asObject()["field"].asString().getValue(), "email")
    }

    /** 超限请求体也要走统一错误体，而不是引擎那句纯文本 413。 */
    @TestCase
    func oversizedBodyReturnsUnifiedError() {
        let sb = StringBuilder()
        for (_ in 0..400) {
            sb.append("x")
        }
        let (status, body) = server().post("/api/v1/users", ##"{"name":"##  + sb.toString() + ##","email":"a@b.c"}"##)
        @Expect(status, 413)
        @Expect(errorCodeOf(body), "PAYLOAD_TOO_LARGE")
    }

    @TestCase
    func duplicateEmailReturns409() {
        server().post("/api/v1/users", ##"{"name":"Dup","email":"dup@example.com"}"##)
        let (status, body) = server().post("/api/v1/users", ##"{"name":"Dup2","email":"dup@example.com"}"##)
        @Expect(status, 409)
        @Expect(errorCodeOf(body), "ALREADY_EXISTS")
    }

    @TestCase
    func unknownPathReturnsUnifiedErrorEnvelope() {
        let (status, body) = server().get("/definitely/missing")
        @Expect(status, 404)
        @Expect(errorCodeOf(body), "NOT_FOUND")
        @Expect(JsonValue.fromStr(body).asObject()["error"].asObject()["request_id"].asString().getValue().size > 0)
    }

    @TestCase
    func wrongMethodReturns405() {
        let resp = server().send("DELETE", "/api/v1/users")
        let status = Int64(resp.status)
        let allow = resp.headers.getFirst("Allow") ?? ""
        let body = StringReader(resp.body).readToEnd()
        resp.close()

        @Expect(status, 405)
        @Expect(allow == "GET, POST" || allow == "POST, GET")
        @Expect(errorCodeOf(body), "METHOD_NOT_ALLOWED")
    }

    @TestCase
    func invalidPathParamIsClientError() {
        let (status, body) = server().get("/api/v1/users/abc")
        @Expect(status, 400)
        @Expect(errorCodeOf(body), "INVALID_ARGUMENT")
    }

    @TestCase
    func missingUserReturns404() {
        let (status, body) = server().get("/api/v1/users/99999")
        @Expect(status, 404)
        @Expect(errorCodeOf(body), "NOT_FOUND")
    }

    @TestCase
    func invalidQueryParamIsClientError() {
        let (status, _) = server().get("/api/v1/users?limit=abc")
        @Expect(status, 400)
    }

    @TestCase
    func listSupportsPaginationQuery() {
        let (status, body) = server().get("/api/v1/users?limit=1&offset=0")
        @Expect(status, 200)
        let obj = JsonValue.fromStr(body).asObject()
        @Expect(obj["limit"].asInt().getValue(), 1)
        @Expect(obj["items"].asArray().size() <= 1)
    }

    @TestCase
    func metricsEndpointExposesCounters() {
        server().get("/healthz")
        let (status, body) = server().get("/metrics")
        @Expect(status, 200)
        @Expect(body.contains("cjweb_requests_total"))
        @Expect(body.contains("cjweb_responses_total"))
    }

    /** 客户端传入的 X-Request-Id 必须被沿用，便于跨服务串联链路。 */
    @TestCase
    func requestIdIsEchoedBack() {
        let req = HttpRequestBuilder().get().url("${server().base}/healthz").header("X-Request-Id", "trace-abc").build()
        let resp = server().client.send(req)
        @Expect(resp.headers.getFirst("X-Request-Id") ?? "", "trace-abc")
        resp.close()
    }

    @TestCase
    func securityHeadersArePresent() {
        let resp = server().client.get("${server().base}/healthz")
        @Expect(resp.headers.getFirst("X-Content-Type-Options") ?? "", "nosniff")
        resp.close()
    }
}
