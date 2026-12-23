import Foundation
import IMCore
import IMServerApplication
import IMServerContracts
@testable import IMServerInfrastructure
import SQLKit
import Testing

private actor TestAlertChannel: AccountNotificationChannel, AccountPushEndpointListing {
    nonisolated let provider = PushEndpointProvider.apns
    let endpoints = (0..<3).map { i in
        PushDeviceEndpoint(deviceID: .init(uuid: UUID()), provider: .apns, environment: .development,
                           token: String(repeating: String(i), count: 64), generation: UUID())
    }
    var counts = [0, 0, 0]
    var disabled: [UUID] = []

    func activeEndpoints(for userID: UserID, provider: PushEndpointProvider, now: Date) -> [PushDeviceEndpoint] {
        #expect(provider == .apns)
        return endpoints + [endpoints[0]]
    }
    func disable(_ endpoint: PushDeviceEndpoint, now: Date) { disabled.append(endpoint.generation) }
    func send(_ alert: AccountAlert, to endpoint: PushDeviceEndpoint) throws -> PushChannelResult {
        let i = try #require(endpoints.firstIndex(of: endpoint))
        counts[i] += 1
        #expect(alert.sequence == 1 && alert.isMention)
        if i == 2 { return .invalidEndpoint }
        return i == 1 && counts[i] == 1 ? .retry : .accepted
    }
}

extension PostgresRoomWriteStoreIntegrationTests {
    @Test("accountNotificationChannel retries one device and fences invalid endpoints")
    func accountNotificationChannel() async throws {
        try await withSeededRoom { database, sql in
            let now = Date(timeIntervalSince1970: 1_750_000_000)
            let service = try SendMessageService(store: PolicyAuthorizedTestWriteStore(
                database: database, controlDatabase: database,
                store: PostgresRoomWriteStore(database: database,
                    strangerMessagePolicy: .init(maximumMessagesPerWindow: 10, window: 86_400),
                    contentReviewMode: .disabled), shardID: "room-a", epoch: 0),
                capacityProfile: forwardImportTestProfile(), limits: .init(maxUTF8Bytes: 128), now: { now })
            let request = AuthenticatedSendMessage(roomID: roomID, actorUserID: senderID,
                clientMessageID: .init(uuid: UUID()), text: "private content")
            guard case .accepted(let message) = try await service.send(request) else { throw CancellationError() }
            let notification = AccountNotification(userID: .init(uuid: memberTwoUUID), eventID: UUID(),
                messageID: message.messageID, roomID: roomID, roomSequence: message.roomSequence,
                membershipRevision: 0, senderID: senderID, isMention: true, createdAt: now)
            let channel = TestAlertChannel()
            let router = try AccountNotificationDeliverer(database: database, endpointStore: channel,
                                                           channels: [channel], now: { now })
            #expect(throws: NotificationChannelError.self) {
                try AccountNotificationDeliverer(database: database, endpointStore: channel, channels: [channel, channel])
            }
            let absent = AccountNotification(userID: .init(uuid: memberTwoUUID), eventID: UUID(),
                messageID: .init(uuid: UUID()), roomID: roomID, roomSequence: message.roomSequence,
                membershipRevision: 0, senderID: senderID, isMention: true, createdAt: now)
            #expect(try await router.deliver(absent) == .suppressed)
            #expect(await channel.counts == [0, 0, 0])
            #expect(try await router.deliver(notification) == .retry)
            #expect(await channel.counts == [1, 1, 1])
            #expect(await channel.disabled == [channel.endpoints[2].generation])
            #expect(try await count("im.account_notification_deliveries WHERE status='suppressed'", on: sql) == 1)
            #expect(try await router.deliver(notification) == .accepted)
            #expect(try await router.deliver(notification) == .accepted)
            #expect(await channel.counts == [1, 2, 1])
            #expect(try await count("im.account_notification_deliveries WHERE status='sent'", on: sql) == 2)
        }
    }
}

private struct TestPushHTTP: PushHTTPClient, APNSAuthorizer {
    let status: Int
    func authorizationValue(now: Date) -> String { "bearer fixture" }
    func execute(_ request: PushHTTPRequest) throws -> PushHTTPResponse {
        #expect(request.headers["apns-push-type"] == "alert")
        #expect(request.headers["apns-topic"] == "local.test")
        #expect(request.url.host == "api.sandbox.push.apple.com")
        return .init(statusCode: status, body: Data(#"{"reason":"Unregistered"}"#.utf8))
    }
}

@Suite struct AccountNotificationChannelTests {
    @Test(arguments: [200, 410, 429, 500])
    func classifyProviderResponse(status: Int) async throws {
        let transport = TestPushHTTP(status: status)
        let channel = try APNSAccountNotificationChannel(httpClient: transport, authorizer: transport, topic: "local.test")
        let alert = AccountAlert(userID: UUID(), roomID: UUID(), messageID: UUID(), sequence: 3,
                                 isMention: false, badge: 2, now: Date())
        let endpoint = PushDeviceEndpoint(deviceID: .init(uuid: UUID()), provider: .apns, environment: .development,
                                          token: String(repeating: "a", count: 64), generation: UUID())
        let result = try await channel.send(alert, to: endpoint)
        #expect(result == (status == 200 ? .accepted : status == 410 ? .invalidEndpoint : .retry))
    }
}
