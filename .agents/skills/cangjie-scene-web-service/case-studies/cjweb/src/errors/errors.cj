package cjweb.errors

import std.collection.*

/**
 * 与传输协议无关的错误分类。领域层、服务层只认识它，
 * 「哪个 kind 对应哪个 HTTP 状态码」由 web 层单独决定。
 */
public enum ErrorKind {
    | InvalidArgument
    | Unauthenticated
    | PermissionDenied
    | NotFound
    | MethodNotAllowed
    | AlreadyExists
    | PayloadTooLarge
    | Internal
    | Unavailable
}

/** 字段级错误，用于告诉调用方到底哪个字段不合法。 */
public struct FieldViolation {
    public let field: String
    public let issue: String

    public init(field: String, issue: String) {
        this.field = field
        this.issue = issue
    }
}

/**
 * publicMessage 会返回给调用方；internalDetail 只进日志。
 * 分开是为了避免把内部实现细节泄露到响应体。
 */
public class AppException <: Exception {
    public let kind: ErrorKind
    public let publicMessage: String
    public let internalDetail: String
    public let violations: ArrayList<FieldViolation>

    public init(kind: ErrorKind, publicMessage: String) {
        this(kind, publicMessage, "", ArrayList<FieldViolation>())
    }

    public init(kind: ErrorKind, publicMessage: String, internalDetail: String) {
        this(kind, publicMessage, internalDetail, ArrayList<FieldViolation>())
    }

    public init(kind: ErrorKind, publicMessage: String, internalDetail: String,
        violations: ArrayList<FieldViolation>) {
        super(publicMessage)
        this.kind = kind
        this.publicMessage = publicMessage
        this.internalDetail = internalDetail
        this.violations = violations
    }
}

public func invalidArgument(message: String): AppException {
    return AppException(InvalidArgument, message)
}

public func notFound(message: String): AppException {
    return AppException(NotFound, message)
}

public func alreadyExists(message: String): AppException {
    return AppException(AlreadyExists, message)
}

public func internalError(publicMessage: String, detail: String): AppException {
    return AppException(Internal, publicMessage, detail)
}

public func validationFailed(issues: ArrayList<(String, String)>): AppException {
    let violations = ArrayList<FieldViolation>()
    for ((field, issue) in issues) {
        violations.add(FieldViolation(field, issue))
    }
    return AppException(InvalidArgument, "请求参数校验失败", "", violations)
}
