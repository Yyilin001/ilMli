import Foundation
import FluentKit
import IMServerContracts

/// APNs formatting and rejection classification for ordinary message alerts.
public struct APNSAccountNotificationChannel: AccountNotificationChannel {
    public let provider = PushEndpointProvider.apns
    private let httpClient: any PushHTTPClient
    private let authorizer: any APNSAuthorizer
    private let topic: String

    public init(httpClient: any PushHTTPClient, authorizer: any APNSAuthorizer, topic: String) throws {
        let normalized = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty, normalized.utf8.count <= 255 else { throw APNSPushProviderError.invalidConfiguration }
        self.httpClient = httpClient
        self.authorizer = authorizer
        self.topic = normalized
    }

    public func send(_ alert: AccountAlert, to endpoint: PushDeviceEndpoint) async throws -> PushChannelResult {
        guard endpoint.provider == provider else { throw NotificationChannelError.invalidConfiguration }
        guard APNSAlertWireSupport.validAPNSToken(endpoint.token),
              let url = APNSAlertWireSupport.endpointURL(for: endpoint) else { return .invalidEndpoint }
        let room = alert.roomID.uuidString.lowercased()
        let message = alert.messageID.uuidString.lowercased()
        let request = try APNSAlertWireSupport.makeAlertRequest(
            url: url, authorization: authorizer.authorizationValue(now: alert.now), topic: topic,
            collapseID: message, threadID: room,
            fallbackBody: alert.isMention ? APNSAlertWireSupport.fallbackMentionBody : APNSAlertWireSupport.fallbackMessageBody,
            badge: alert.badge, metadata: [
                "v": 1, "user_id": alert.userID.uuidString.lowercased(), "room_id": room,
                "message_id": message, "room_sequence": alert.sequence, "is_mention": alert.isMention
            ])
        let response = try await httpClient.execute(request)
        if (200...299).contains(response.statusCode) { return .accepted }
        return APNSAlertWireSupport.isTerminalEndpointRejection(statusCode: response.statusCode, body: response.body)
            ? .invalidEndpoint : .retry
    }
}

public typealias APNSAccountNotificationDeliverer = AccountNotificationDeliverer

extension AccountNotificationDeliverer {
    public init(database: any Database, endpointStore: any AccountPushEndpointListing, httpClient: any PushHTTPClient,
                authorizer: any APNSAuthorizer, topic: String, sendTimeout: TimeInterval = 10,
                now: @escaping @Sendable () -> Date = Date.init) throws {
        let channel = try APNSAccountNotificationChannel(httpClient: httpClient, authorizer: authorizer, topic: topic)
        try self.init(database: database, endpointStore: endpointStore, channels: [channel], sendTimeout: sendTimeout, now: now)
    }
}
