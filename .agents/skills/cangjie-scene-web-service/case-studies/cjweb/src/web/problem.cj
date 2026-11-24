package cjweb.web

import cjweb.errors.*
import std.collection.*
import stdx.encoding.json.*

/** 错误分类 → HTTP 状态码的唯一映射点。 */
public func statusOf(kind: ErrorKind): UInt16 {
    match (kind) {
        case InvalidArgument => 400
        case Unauthenticated => 401
        case PermissionDenied => 403
        case NotFound => 404
        case MethodNotAllowed => 405
        case AlreadyExists => 409
        case PayloadTooLarge => 413
        case Internal => 500
        case Unavailable => 503
    }
}

/** 错误分类 → 稳定错误码。客户端按它做分支，不解析文案。 */
public func codeOf(kind: ErrorKind): String {
    match (kind) {
        case InvalidArgument => "INVALID_ARGUMENT"
        case Unauthenticated => "UNAUTHENTICATED"
        case PermissionDenied => "PERMISSION_DENIED"
        case NotFound => "NOT_FOUND"
        case MethodNotAllowed => "METHOD_NOT_ALLOWED"
        case AlreadyExists => "ALREADY_EXISTS"
        case PayloadTooLarge => "PAYLOAD_TOO_LARGE"
        case Internal => "INTERNAL"
        case Unavailable => "UNAVAILABLE"
    }
}

/** 统一错误响应体：{"error":{"code","message","request_id","details":[...]}} */
public func errorBody(kind: ErrorKind, message: String, requestId: String,
    violations: ArrayList<FieldViolation>): JsonObject {
    let err = JsonObject()
    err.put("code", JsonString(codeOf(kind)))
    err.put("message", JsonString(message))
    err.put("request_id", JsonString(requestId))
    if (violations.size > 0) {
        let arr = JsonArray()
        for (v in violations) {
            let item = JsonObject()
            item.put("field", JsonString(v.field))
            item.put("issue", JsonString(v.issue))
            arr.add(item)
        }
        err.put("details", arr)
    }
    let root = JsonObject()
    root.put("error", err)
    return root
}
