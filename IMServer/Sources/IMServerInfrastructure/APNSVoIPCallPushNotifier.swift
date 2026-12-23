import Foundation
import IMCore
import IMServerContracts

/// 按推送提供方列出活跃设备的窄协议，便于 `APNSVoIPCallPushNotifier` 单测。
public protocol CallPushEndpointProviderListing: Sendable {
    func activeEndpoints(for userID: UserID, provider: PushEndpointProvider, now: Date) async throws -> [PushDeviceEndpoint]
    func disable(_ endpoint: PushDeviceEndpoint, now: Date) async throws
}

/// 低延迟双模式 iOS 离线来电推送器：
/// - 已注册 `.apnsVoip` 的设备：发送 `apns-push-type: voip`（`apns-topic: <topic>.voip`、`apns-priority: 10`），唤醒 CallKit；
/// - 未注册 `.apnsVoip` 但有 `.apns` 的设备（如中国大陆 App Store 降级模式 / macOS）：发送 `interruption-level: time-sensitive` 高优来电通知。
public final class APNSVoIPCallPushNotifier: CallOfflinePushNotifier, Sendable {
    private let endpoints: any CallPushEndpointProviderListing
    private let authorizer: any APNSAuthorizer
    private let httpClient: any PushHTTPClient
    private let alertTopic: String
    private let voipTopic: String

    public init(
        endpoints: any CallPushEndpointProviderListing,
        authorizer: any APNSAuthorizer,
        httpClient: any PushHTTPClient = URLSessionPushHTTPClient(),
        alertTopic: String,
        voipTopic: String? = nil
    ) {
        self.endpoints = endpoints
        self.authorizer = authorizer
        self.httpClient = httpClient
        self.alertTopic = alertTopic
        self.voipTopic = voipTopic ?? "\(alertTopic).voip"
    }

    public func notifyIncomingCall(
        callID: CallID,
        roomID: RoomID,
        callerUserID: UserID,
        calleeUserID: UserID,
        kind: CallKind,
        ringDeadlineAt: Date,
        now: Date
    ) async {
        guard let auth = try? authorizer.authorizationValue(now: now) else { return }
        let voipEndpoints = (try? await endpoints.activeEndpoints(for: calleeUserID, provider: .apnsVoip, now: now)) ?? []
        let alertEndpoints = (try? await endpoints.activeEndpoints(for: calleeUserID, provider: .apns, now: now)) ?? []
        let voipDeviceIDs = Set(voipEndpoints.map(\.deviceID))
        let expiration = String(max(0, Int64(ringDeadlineAt.timeIntervalSince1970.rounded(.down))))
        let deadlineMs = Int64((ringDeadlineAt.timeIntervalSince1970 * 1_000).rounded())

        // 1. CallKit / PushKit VoIP 通道
        let voipBodyData = (try? JSONEncoder().encode(VoIPIncomingPayload(
            type: "call_incoming",
            call_id: callID.rawValue,
            room_id: roomID.rawValue,
            caller_user_id: callerUserID.rawValue,
            kind: kind == .video ? "video" : "audio",
            ring_deadline_ms: deadlineMs
        ))) ?? Data()

        for endpoint in voipEndpoints {
            await sendAPNS(
                endpoint: endpoint,
                pushType: "voip",
                topic: voipTopic,
                priority: "10",
                expiration: expiration,
                collapseID: "call-\(callID.rawValue)",
                authorization: auth,
                body: voipBodyData,
                now: now
            )
        }

        // 2. 国区降级 / 非 VoIP 设备：Time-Sensitive 通知
        let title = kind == .video ? "视频通话来电" : "语音通话来电"
        let alertBodyData = (try? JSONEncoder().encode(TimeSensitiveCallAlertPayload(
            aps: .init(
                alert: .init(title: title, body: "点击接听通话"),
                sound: "default",
                interruptionLevel: "time-sensitive",
                category: "IM_INCOMING_CALL"
            ),
            im_call_id: callID.rawValue,
            im_room_id: roomID.rawValue,
            im_caller_user_id: callerUserID.rawValue,
            im_call_kind: kind == .video ? "video" : "audio",
            im_ring_deadline_ms: deadlineMs
        ))) ?? Data()

        for endpoint in alertEndpoints where !voipDeviceIDs.contains(endpoint.deviceID) {
            await sendAPNS(
                endpoint: endpoint,
                pushType: "alert",
                topic: alertTopic,
                priority: "10",
                expiration: expiration,
                collapseID: "call-\(callID.rawValue)",
                authorization: auth,
                body: alertBodyData,
                now: now
            )
        }
    }

    public func notifyCallEnded(
        callID: CallID,
        roomID: RoomID,
        calleeUserID: UserID,
        reason: CallEndReason,
        now: Date
    ) async {
        // 仅在未接听阶段取消/超时时覆盖未读通知，避免已接通通话多余推送
        guard reason == .cancelled || reason == .missed else { return }
        guard let auth = try? authorizer.authorizationValue(now: now) else { return }
        let alertEndpoints = (try? await endpoints.activeEndpoints(for: calleeUserID, provider: .apns, now: now)) ?? []
        let bodyData = (try? JSONEncoder().encode(TimeSensitiveCallAlertPayload(
            aps: .init(
                alert: .init(title: "未接来电", body: reason == .cancelled ? "对方已取消通话" : "你有一通未接来电"),
                sound: nil,
                interruptionLevel: "active",
                category: "IM_MISSED_CALL"
            ),
            im_call_id: callID.rawValue,
            im_room_id: roomID.rawValue,
            im_caller_user_id: nil,
            im_call_kind: nil,
            im_ring_deadline_ms: nil
        ))) ?? Data()

        let expiration = String(Int64(now.addingTimeInterval(3600).timeIntervalSince1970.rounded(.down)))
        for endpoint in alertEndpoints {
            await sendAPNS(
                endpoint: endpoint,
                pushType: "alert",
                topic: alertTopic,
                priority: "5",
                expiration: expiration,
                collapseID: "call-\(callID.rawValue)",
                authorization: auth,
                body: bodyData,
                now: now
            )
        }
    }

    private func sendAPNS(
        endpoint: PushDeviceEndpoint,
        pushType: String,
        topic: String,
        priority: String,
        expiration: String,
        collapseID: String,
        authorization: String,
        body: Data,
        now: Date
    ) async {
        let host = endpoint.environment == .production ? "https://api.push.apple.com" : "https://api.sandbox.push.apple.com"
        guard let url = URL(string: "\(host)/3/device/\(endpoint.token)") else { return }
        let request = PushHTTPRequest(
            url: url,
            headers: [
                "authorization": authorization,
                "apns-topic": topic,
                "apns-push-type": pushType,
                "apns-priority": priority,
                "apns-expiration": expiration,
                "apns-collapse-id": collapseID,
                "content-type": "application/json",
            ],
            body: body
        )
        guard let response = try? await httpClient.execute(request) else { return }
        if response.statusCode == 410 || response.statusCode == 400 {
            if let reason = parseAPNSReason(response.body),
               reason == "BadDeviceToken" || reason == "Unregistered" || reason == "DeviceTokenNotForTopic" {
                try? await endpoints.disable(endpoint, now: now)
            }
        }
    }

    private func parseAPNSReason(_ body: Data) -> String? {
        struct ErrorDTO: Decodable { let reason: String? }
        return (try? JSONDecoder().decode(ErrorDTO.self, from: body))?.reason
    }
}

private struct VoIPIncomingPayload: Encodable {
    let type: String
    let call_id: String
    let room_id: String
    let caller_user_id: String
    let kind: String
    let ring_deadline_ms: Int64
}

private struct TimeSensitiveCallAlertPayload: Encodable {
    struct APS: Encodable {
        struct Alert: Encodable { let title: String; let body: String }
        let alert: Alert
        let sound: String?
        let interruptionLevel: String
        let category: String
        enum CodingKeys: String, CodingKey {
            case alert, sound, category
            case interruptionLevel = "interruption-level"
        }
    }
    let aps: APS
    let im_call_id: String
    let im_room_id: String
    let im_caller_user_id: String?
    let im_call_kind: String?
    let im_ring_deadline_ms: Int64?
}
