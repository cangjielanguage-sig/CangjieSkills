package cjweb.web

import cjweb.errors.*
import std.collection.*
import stdx.log.*

@Test
func splitPathIgnoresEmptySegments() {
    @Expect(splitPath("/").size, 0)
    @Expect(splitPath("/api/v1/users").size, 3)
    @Expect(splitPath("/api/v1/users/").size, 3)
    @Expect(splitPath("//api//v1//").size, 2)
}

@Test
func matchSegmentsExtractsParams() {
    let pattern = splitPath("/api/v1/users/{id}")
    match (matchSegments(pattern, splitPath("/api/v1/users/42"))) {
        case Some(params) => @Expect(params.get("id") ?? "", "42")
        case None => @Fail("应当匹配成功")
    }
}

@Test
func matchSegmentsRejectsLengthMismatch() {
    let pattern = splitPath("/api/v1/users/{id}")
    @Expect(matchSegments(pattern, splitPath("/api/v1/users")).isNone())
    @Expect(matchSegments(pattern, splitPath("/api/v1/users/42/roles")).isNone())
}

@Test
func matchSegmentsRejectsLiteralMismatch() {
    let pattern = splitPath("/api/v1/users/{id}")
    @Expect(matchSegments(pattern, splitPath("/api/v2/users/42")).isNone())
}

func newTestRouter(): Router {
    let router = Router(getGlobalLogger(), "test", 1024)
    router.get("/api/v1/users", {_ => ()})
    router.post("/api/v1/users", {_ => ()})
    router.get("/api/v1/users/{id}", {_ => ()})
    return router
}

@Test
func lookupFindsRouteAndParams() {
    match (newTestRouter().lookup("GET", "/api/v1/users/7")) {
        case Found(_, params) => @Expect(params.get("id") ?? "", "7")
        case _ => @Fail("应当命中路由")
    }
}

@Test
func lookupIsMethodCaseInsensitive() {
    match (newTestRouter().lookup("get", "/api/v1/users")) {
        case Found(_, _) => ()
        case _ => @Fail("方法名应当不区分大小写")
    }
}

/** 路径存在但方法不对必须是 405 而不是 404，且要能给出 Allow 列表。 */
@Test
func lookupReportsWrongMethodWithAllowList() {
    match (newTestRouter().lookup("DELETE", "/api/v1/users")) {
        case WrongMethod(allowed) =>
            @Expect(allowed.contains("GET"))
            @Expect(allowed.contains("POST"))
        case _ => @Fail("应当返回 WrongMethod")
    }
}

@Test
func lookupReportsNoRoute() {
    match (newTestRouter().lookup("GET", "/nope")) {
        case NoRoute => ()
        case _ => @Fail("应当返回 NoRoute")
    }
}

@Test
func errorBodyCarriesCodeAndDetails() {
    let violations = ArrayList<FieldViolation>()
    violations.add(FieldViolation("email", "必须是合法邮箱地址"))
    let body = errorBody(InvalidArgument, "请求参数校验失败", "req-1", violations)
    let err = body["error"].asObject()
    @Expect(err["code"].asString().getValue(), "INVALID_ARGUMENT")
    @Expect(err["request_id"].asString().getValue(), "req-1")
    @Expect(err["details"].asArray().size(), 1)
}

@Test
func statusMappingIsStable() {
    @Expect(Int64(statusOf(NotFound)), 404)
    @Expect(Int64(statusOf(MethodNotAllowed)), 405)
    @Expect(Int64(statusOf(AlreadyExists)), 409)
    @Expect(Int64(statusOf(Internal)), 500)
    @Expect(codeOf(Unavailable), "UNAVAILABLE")
}

@Test
func metricsCountByStatusClass() {
    let m = Metrics()
    m.record(200, 5)
    m.record(404, 3)
    m.record(500, 7)
    @Expect(m.value("requests_total"), 3)
    @Expect(m.value("responses_2xx"), 1)
    @Expect(m.value("responses_4xx"), 1)
    @Expect(m.value("responses_5xx"), 1)
    @Expect(m.value("request_duration_ms_sum"), 15)
}
