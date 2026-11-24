package cjweb.domain

import std.collection.*

/**
 * 领域层不依赖 HTTP、不依赖 JSON、不依赖 stdx：
 * 这样领域规则可以脱离服务器单测，也不会被传输层形状绑架。
 */
public struct User {
    public let id: Int64
    public let name: String
    public let email: String

    public init(id: Int64, name: String, email: String) {
        this.id = id
        this.name = name
        this.email = email
    }
}

/** 返回 (字段, 问题) 列表；空列表表示通过。HTTP 状态码由上层决定。 */
public func validateNewUser(name: String, email: String): ArrayList<(String, String)> {
    let issues = ArrayList<(String, String)>()
    let n = name.trimAscii()
    if (n.size == 0) {
        issues.add(("name", "不能为空"))
    } else if (n.size > 64) {
        issues.add(("name", "长度不能超过 64 字节"))
    }
    let e = email.trimAscii()
    if (e.size == 0) {
        issues.add(("email", "不能为空"))
    } else if (!e.contains("@") || e.startsWith("@") || e.endsWith("@")) {
        issues.add(("email", "必须是合法邮箱地址"))
    }
    return issues
}
