package cjweb.api

import cjweb.domain.*
import cjweb.errors.*
import cjweb.service.*
import cjweb.web.*
import std.collection.*
import std.convert.*
import stdx.encoding.json.*

/**
 * API 层只做三件事：解析入参、调用服务、把结果序列化成 JSON。
 * 任何业务判断都不写在这里，任何错误都直接抛给中间件统一成形。
 */
public class UserApi {
    private let service: UserService

    public init(service: UserService) {
        this.service = service
    }

    public func mount(router: Router): Unit {
        router.get("/api/v1/users", {ctx => this.list(ctx)})
        router.post("/api/v1/users", {ctx => this.create(ctx)})
        router.get("/api/v1/users/{id}", {ctx => this.getOne(ctx)})
        router.delete("/api/v1/users/{id}", {ctx => this.remove(ctx)})
    }

    private func list(ctx: Ctx): Unit {
        let limit = ctx.queryInt("limit", 20)
        let offset = ctx.queryInt("offset", 0)
        let users = service.list(limit, offset)
        let arr = JsonArray()
        for (u in users) {
            arr.add(userToJson(u))
        }
        let body = JsonObject()
        body.put("items", arr)
        body.put("total", JsonInt(service.total()))
        body.put("limit", JsonInt(limit))
        body.put("offset", JsonInt(offset))
        ctx.json(200, body)
    }

    private func create(ctx: Ctx): Unit {
        let obj = ctx.bodyJson()
        // 先把所有字段问题收集齐再抛，避免调用方改一个字段重试一次。
        let issues = ArrayList<(String, String)>()
        let name = requiredString(obj, "name", issues)
        let email = requiredString(obj, "email", issues)
        if (issues.size > 0) {
            throw validationFailed(issues)
        }
        let user = service.create(name, email)
        ctx.http.responseBuilder.header("Location", "/api/v1/users/${user.id}")
        ctx.json(201, userToJson(user))
    }

    private func getOne(ctx: Ctx): Unit {
        ctx.json(200, userToJson(service.get(pathId(ctx))))
    }

    private func remove(ctx: Ctx): Unit {
        service.remove(pathId(ctx))
        ctx.noContent()
    }
}

func pathId(ctx: Ctx): Int64 {
    let raw = ctx.param("id")
    match (Int64.tryParse(raw)) {
        case Some(v) where v > 0 => v
        case _ => throw invalidArgument("路径参数 id 必须是正整数（实际值 \"${raw}\"）")
    }
}

/** 缺字段与类型不对都记为字段级问题，由调用方决定何时抛出。 */
func requiredString(obj: JsonObject, field: String, issues: ArrayList<(String, String)>): String {
    match (obj.get(field)) {
        case Some(v) =>
            match (v.kind()) {
                case JsString => v.asString().getValue()
                case _ =>
                    issues.add((field, "必须是字符串"))
                    ""
            }
        case None =>
            issues.add((field, "缺少必填字段"))
            ""
    }
}

public func userToJson(u: User): JsonObject {
    let obj = JsonObject()
    obj.put("id", JsonInt(u.id))
    obj.put("name", JsonString(u.name))
    obj.put("email", JsonString(u.email))
    return obj
}
