import Foundation
import HTTPTypes
import IMServerApplication
import IMServerContracts
import Vapor

extension AdminRoutes {
    // 独立入口连登录也必须经过受限代理，所有查询放在 POST 正文中。
    func registerCompliance(on routes: RoutesBuilder, service: AdminService) {
        routes.on(.post, "compliance", ":operation", maxBodySize: "4kb") { request async throws -> Response in
            try await handle(request, write: true) {
                guard localCompliance || complianceGate?.isAuthorized(
                    bearerToken: request.headers[HTTPField.Name("X-IM-Compliance-Gate")!]) == true
                else { throw AdminError.forbidden }
                let operation = request.parameters.get("operation")
                if operation == "login" {
                    let input = try await request.content.decode(ProtectedLogin.self)
                    let result = try await service.login(username: input.username, password: input.password,
                                                         otp: input.otp, replacing: token(request))
                    var response = try json(result.identity)
                    response.headers[.setCookie] = cookie(result.token, maxAge: Int(service.sessionLifetime))
                    return response
                }
                let action = try await complianceRequest(operation, request: request)
                let result = try await service.complianceAction(token: token(request), action: action)
                switch result {
                case .cases(let value): return try json(value)
                case .item(let value): return try json(value)
                case .messages(let value): return try json(value)
                case .holds(let value): return try json(value)
                case .hold(let value): return try json(value)
                case .audit(let value): return try json(value)
                }
            }
        }
    }

    private func complianceRequest(_ operation: String?, request: Request) async throws -> ComplianceAction {
        switch operation {
        case "cases", "audit":
            let input = try await request.content.decode(ListInput.self)
            if operation == "cases" { return .cases(caseID: input.caseID, before: input.before) }
            return .audit(caseID: input.caseID, before: input.before)
        case "submit":
            let input = try await request.content.decode(SubmitInput.self)
            guard let start = try timestamp(input.from), let end = try timestamp(input.to) else { throw AdminError.invalidInput }
            return .submit(.init(operationID: input.operationID, reference: input.reference, basis: input.basis,
                                 roomID: input.roomID, firstUserID: input.firstUserID, secondUserID: input.secondUserID,
                                 senderID: input.senderID, from: start, to: end, allowWithdrawn: input.allowWithdrawn,
                                 allowHistory: input.allowHistory, allowHold: input.allowHold, holdOnly: input.holdOnly ?? false))
        case "decide": return .decide(try await request.content.decode(ComplianceDecision.self))
        case "messages":
            let input = try await request.content.decode(MessageInput.self)
            return .messages(caseID: input.caseID, query: .init(messageID: input.messageID, senderID: input.senderID,
                keyword: input.keyword, status: input.status, before: input.before, around: input.around))
        case "holds": return .holds(caseID: try await request.content.decode(HoldListInput.self).caseID)
        case "hold": return .hold(try await request.content.decode(ComplianceHoldRequest.self))
        case "release": return .release(try await request.content.decode(ComplianceHoldRequest.self))
        default: throw AdminError.notFound
        }
    }
}

private struct ProtectedLogin: Decodable { let username: String; let password: String; let otp: String }
private struct ListInput: Decodable { let caseID: UUID?; let before: String? }
private struct HoldListInput: Decodable { let caseID: UUID }
private struct SubmitInput: Decodable {
    let operationID: UUID
    let reference: String
    let basis: String
    let roomID: UUID?
    let firstUserID: UUID?
    let secondUserID: UUID?
    let senderID: UUID?
    let from: String
    let to: String
    let allowWithdrawn: Bool
    let allowHistory: Bool
    let allowHold: Bool
    let holdOnly: Bool?
}
private struct MessageInput: Decodable {
    let caseID: UUID
    let messageID: UUID?
    let senderID: UUID?
    let keyword: String?
    let status: String?
    let before: String?
    let around: UUID?
}
