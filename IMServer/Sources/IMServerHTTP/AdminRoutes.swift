import Foundation
import HTTPTypes
import IMServerApplication
import IMServerContracts
import Vapor

/// 仅由管理进程挂载。Cookie、Origin 与自定义请求头共同限定浏览器访问边界。
public struct AdminRoutes: Sendable {
    private let service: AdminService
    private let monitoring: (any AdminMonitoring)?
    private let origin: String
    private let secureCookies: Bool
    let complianceGate: OperatorReplayBearerAuthenticator?
    let localCompliance: Bool
    public init(service: AdminService, origin: String, monitoring: (any AdminMonitoring)? = nil,
                complianceGateBase64: String? = nil, localCompliance: Bool = false) throws {
        guard let url = URL(string: origin), let host = url.host,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil, url.path.isEmpty,
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "[::1]"].contains(host)) else {
            throw AdminError.invalidInput
        }
        guard !localCompliance || url.scheme == "http" else { throw AdminError.invalidInput }
        self.localCompliance = localCompliance
        self.complianceGate = try complianceGateBase64.map { try OperatorReplayBearerAuthenticator(base64EncodedBearerToken: $0) }
        self.service = service; self.monitoring = monitoring; self.origin = origin; secureCookies = url.scheme == "https"
    }
    public var cookieName: String { secureCookies ? "__Host-im_admin" : "im_admin_local" }

    public func register(on routes: RoutesBuilder) {
        let api = routes.grouped("admin", "api")
        if complianceGate != nil || localCompliance { registerCompliance(on: api, service: service) }
        api.on(.post, "login", maxBodySize: "4kb") { request async throws -> Response in
            try await handle(request, write: true) {
                let input = try await request.content.decode(Login.self)
                let result = try await service.login(username: input.username, password: input.password, replacing: token(request))
                var response = try json(result.identity)
                response.headers[.setCookie] = cookie(result.token, maxAge: Int(service.sessionLifetime))
                return response
            }
        }
        api.get("overview") { request async throws -> Response in
            try await handle(request) { try await json(service.overview(token: token(request))) }
        }
        api.get("devices") { request async throws -> Response in
            try await handle(request) {
                let query = try request.query.decode(DeviceQuery.self)
                return try await json(service.devices(token: token(request), userID: uuid(query.userID), query: query.q ?? "",
                    status: query.status, after: query.after, limit: query.limit ?? 25))
            }
        }
        api.get("monitoring") { request async throws -> Response in
            try await handle(request) {
                _ = try await service.generalIdentity(token: token(request))
                guard let monitoring else { throw AdminError.unavailable }
                return try await json(monitoring.snapshot())
            }
        }
        api.get("session") { request async throws -> Response in
            try await handle(request) { try await json(service.identity(token: token(request))) }
        }
        api.on(.post, "logout", maxBodySize: "1kb") { request async throws -> Response in
            try await handle(request, write: true) {
                try await service.logout(token: token(request))
                var response = Response(status: .noContent)
                response.headers[.setCookie] = cookie("", maxAge: 0)
                return response
            }
        }
        api.get("users") { request async throws -> Response in
            try await handle(request) {
                let query = try request.query.decode(UserQuery.self)
                let after = try uuid(query.after)
                return try await json(service.users(token: token(request), query: query.q ?? "", state: query.state, kind: query.kind, after: after, limit: query.limit ?? 25))
            }
        }
        api.get("users", ":userID") { request async throws -> Response in
            try await handle(request) {
                guard let id = try uuid(request.parameters.get("userID")) else { throw AdminError.invalidInput }
                return try await json(service.user(token: token(request), id: id))
            }
        }
        api.on(.post, "users", ":userID", "disable", maxBodySize: "2kb") { request async throws -> Response in
            try await handle(request, write: true) {
                guard let id = try uuid(request.parameters.get("userID")) else { throw AdminError.invalidInput }
                let input = try await request.content.decode(Disable.self)
                return try await json(service.change(token: token(request), id: input.operationID, userID: id,
                    change: .disable(reason: input.reason, durationSeconds: input.durationSeconds)))
            }
        }
        api.on(.post, "users", ":userID", "restore", maxBodySize: "2kb") { request async throws -> Response in
            try await handle(request, write: true) {
                guard let id = try uuid(request.parameters.get("userID")) else { throw AdminError.invalidInput }
                let input = try await request.content.decode(Restore.self)
                return try await json(service.change(token: token(request), id: input.operationID, userID: id,
                    change: .restore(disableOperationID: input.disableOperationID)))
            }
        }
        api.on(.post, "users", ":userID", "devices", ":deviceID", "revoke", maxBodySize: "2kb") { request async throws -> Response in
            try await handle(request, write: true) {
                guard let user = try uuid(request.parameters.get("userID")),
                      let device = try uuid(request.parameters.get("deviceID")) else { throw AdminError.invalidInput }
                let input = try await request.content.decode(Revoke.self)
                return try await json(service.change(token: token(request), id: input.operationID, userID: user,
                    change: .revoke(deviceID: device, sessionVersion: input.sessionVersion)))
            }
        }
        api.get("audit") { request async throws -> Response in
            try await handle(request) {
                let query = try request.query.decode(AuditQuery.self)
                let before: Int64?
                if let value = query.before {
                    guard let parsed = Int64(value), parsed > 0 else { throw AdminError.invalidInput }; before = parsed
                } else { before = nil }
                let filter = try AdminAuditFilter(principal: query.principal, action: query.action, outcome: query.outcome,
                                                  from: timestamp(query.from), to: timestamp(query.to))
                return try await json(service.audits(token: token(request), before: before, target: uuid(query.userID),
                                                     filter: filter, limit: query.limit ?? 25))
            }
        }
        api.get("audit", ":operationID") { request async throws -> Response in
            try await handle(request) {
                guard let id = try uuid(request.parameters.get("operationID")) else { throw AdminError.invalidInput }
                return try await json(service.audit(token: token(request), id: id))
            }
        }
    }

    func handle(_ request: Request, write: Bool = false, operation: () async throws -> Response) async throws -> Response {
        var response: Response
        do {
            guard request.headers[HTTPField.Name("X-IM-Admin")!] == "1" else { throw AdminError.forbidden }
            if write {
                guard request.headers[.origin] == origin else { throw AdminError.forbidden }
            }
            response = try await operation()
        } catch {
            let status: HTTPResponse.Status
            let code: String
            switch error {
            case AdminError.unauthorized: status = .unauthorized; code = "unauthorized"
            case AdminError.forbidden: status = .forbidden; code = "forbidden"
            case AdminError.invalidInput, is DecodingError: status = .badRequest; code = "invalid_input"
            case AdminError.notFound: status = .notFound; code = "not_found"
            case AdminError.conflict, AccountDisableError.operationConflict: status = .conflict; code = "operation_conflict"
            case AdminError.rateLimited: status = .tooManyRequests; code = "rate_limited"
            default:
                if let abort = error as? any AbortError, abort.status.code < 500 { status = abort.status; code = "invalid_input" }
                else { status = .serviceUnavailable; code = "unavailable" }
            }
            response = try json(ErrorBody(code: code), status: status)
            if status == .tooManyRequests || status == .serviceUnavailable { response.headers[.retryAfter] = "60" }
        }
        response.headers[.cacheControl] = "no-store"
        response.headers[HTTPField.Name("X-Content-Type-Options")!] = "nosniff"
        return response
    }
    func token(_ request: Request) -> String? { request.cookies[cookieName]?.string }
    func cookie(_ token: String, maxAge: Int) -> String {
        "\(cookieName)=\(token); Path=/; Max-Age=\(maxAge); HttpOnly; SameSite=Strict" + (secureCookies ? "; Secure" : "")
    }
    func timestamp(_ value: String?) throws -> Date? {
        guard let value else { return nil }
        guard value.utf8.count <= 40,
              let date = (try? Date(value, strategy: .iso8601))
                  ?? (try? Date(value, strategy: .iso8601.time(includingFractionalSeconds: true)))
        else { throw AdminError.invalidInput }
        return date
    }
    private func uuid(_ value: String?) throws -> UUID? {
        guard let value else { return nil }; guard let id = UUID(uuidString: value) else { throw AdminError.invalidInput }; return id
    }
    func json<T: Encodable>(_ value: T, status: HTTPResponse.Status = .ok) throws -> Response {
        let encoder = ServerJSON.makeEncoder(); encoder.dateEncodingStrategy = .iso8601
        return Response(status: status, headers: [.contentType: "application/json; charset=utf-8"], body: .init(data: try encoder.encode(value)))
    }
}
private struct Login: Content { let username: String; let password: String }
private struct Disable: Content {
    let operationID: UUID
    let reason: AccountDisableReason
    let durationSeconds: Int?
}
private struct Restore: Content { let operationID: UUID; let disableOperationID: UUID }
private struct Revoke: Content { let operationID: UUID; let sessionVersion: String }
private struct UserQuery: Decodable {
    let q: String?
    let after: String?
    let limit: Int?
    let state: String?
    let kind: String?
}
private struct DeviceQuery: Decodable {
    let userID: String?
    let q: String?
    let after: String?
    let status: String?
    let limit: Int?
}
private struct AuditQuery: Decodable {
    let before: String?
    let userID: String?
    let limit: Int?
    let principal: String?
    let action: String?
    let outcome: String?
    let from: String?
    let to: String?
}
private struct ErrorBody: Encodable { let code: String }
