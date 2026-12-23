import Foundation
import HTTPTypes
import IMServerApplication
import IMServerContracts
import Vapor

/// 只挂在本机网关的回环监听器上。未配置独立密钥时不注册路由，不复用管理员或运维密钥。
package enum GatewayAdminPresenceRoute {
    package static func register(
        on app: Application, secret: String?,
        snapshot: @escaping @Sendable ([UUID]) async -> AdminPresenceSnapshot
    ) {
        guard app.serverConfiguration.hostname == "127.0.0.1",
              let secret, Data(base64Encoded: secret)?.count == 32,
              let auth = try? OperatorReplayBearerAuthenticator(base64EncodedBearerToken: secret) else { return }
        app.on(.post, "internal", "admin", "presence", maxBodySize: "4kb") { request async throws -> Response in
            guard auth.isAuthorized(bearerToken: request.headers.bearerAuthorization?.token) else {
                return Response(status: .unauthorized, headers: [.cacheControl: "no-store"])
            }
            guard let input = try? await request.content.decode(AdminPresenceRequest.self),
                  input.deviceIDs.count <= AdminPresenceRequest.maximumDevices else {
                return Response(status: .badRequest, headers: [.cacheControl: "no-store"])
            }
            let reading = await snapshot(input.deviceIDs)
            return Response(status: .ok, headers: [.contentType: "application/json", .cacheControl: "no-store"],
                            body: .init(data: try ServerJSON.encode(reading)))
        }
    }
}
