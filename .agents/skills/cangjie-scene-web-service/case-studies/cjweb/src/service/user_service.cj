package cjweb.service

import cjweb.domain.*
import cjweb.errors.*
import cjweb.store.*
import std.collection.*

/**
 * 服务层承载业务规则与错误语义，不接触 HttpContext、不构造 JSON。
 * 因此可以直接单测，也可以被 CLI、定时任务等其他入口复用。
 */
public class UserService {
    private let store: UserStore

    public init(store: UserStore) {
        this.store = store
    }

    public func create(name: String, email: String): User {
        let issues = validateNewUser(name, email)
        if (issues.size > 0) {
            throw validationFailed(issues)
        }
        match (store.create(name, email)) {
            case Some(u) => return u
            case None => throw alreadyExists("邮箱 ${email} 已被注册")
        }
    }

    public func get(id: Int64): User {
        match (store.get(id)) {
            case Some(u) => return u
            case None => throw notFound("用户 ${id} 不存在")
        }
    }

    public func list(limit: Int64, offset: Int64): Array<User> {
        if (limit <= 0 || limit > 100) {
            throw invalidArgument("limit 必须在 1..100 之间")
        }
        if (offset < 0) {
            throw invalidArgument("offset 不能为负数")
        }
        return store.list(limit, offset)
    }

    public func remove(id: Int64): Unit {
        if (!store.remove(id)) {
            throw notFound("用户 ${id} 不存在")
        }
    }

    public func total(): Int64 {
        return store.count()
    }
}
