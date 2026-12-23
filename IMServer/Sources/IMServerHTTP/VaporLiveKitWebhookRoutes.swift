import Foundation
import HTTPTypes
import IMServerContracts
import Vapor

/// 内部 LiveKit Webhook 回调路由（由 LiveKit Server 发送 HS256 JWT + Body SHA-256 验签）。
public enum VaporLiveKitWebhookRoutes {
    public static func register(on app: Application, callControl: any CallControlHandling) {
        app.on(.post, "internal", "livekit", "webhook", maxBodySize: "256kb") { req async throws -> Response in
            guard let authHeader = req.headers[.authorization], !authHeader.isEmpty else {
                return Response(status: .unauthorized)
            }
            // 网络请求体按需读取，验签必须使用发送方计算摘要时的原始字节。
            guard let bodyData = try await req.body.collect(), !bodyData.isEmpty else {
                return Response(status: .badRequest)
            }
            do {
                try await callControl.handleLiveKitWebhook(authorizationHeader: authHeader, body: bodyData)
                return Response(status: .ok)
            } catch {
                return Response(status: .unauthorized)
            }
        }
    }
}
