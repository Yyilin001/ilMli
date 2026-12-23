import Foundation
import IMCore
@testable import IMServerContracts
@testable import IMServerApplication
@testable import IMServerInfrastructure
import Testing

extension PostgresRoomWriteStoreIntegrationTests {
    @Test("block publication waits only for recipients with a committed projection", arguments: [false, true])
    func blockPublicationRecipients(pendingRequest: Bool) async throws {
        try await withSeededRoom { database, _ in
            let peer = UserID(uuid: memberTwoUUID)
            let delivery = SuccessfulProjectionDelivery()
            try await withFixturePolicyOwners(database: database, projectionDelivery: delivery) { owners in
                let social = PostgresSocialRelationshipStore(database: database, projectionDelivery: delivery, policyOwners: owners)
                if pendingRequest {
                    _ = try await social.executeSocialFixture(actorUserID: senderID, targetUserID: peer,
                        operation: .relationship(.init(uuid: UUID())), action: .relationship(.request), now: Date())
                }
                for action in [UserBlockAction.block, .unblock] {
                    let result = try await social.executeSocialFixture(actorUserID: peer, targetUserID: senderID,
                        operation: .userBlock(.init(uuid: UUID())), action: .userBlock(action), now: Date())
                    guard case .receipt(let receipt) = result, case .applied = receipt.outcome else { throw CancellationError() }
                }
            }
            let journal = PostgresPolicyAuthorizationJournal(database: database)
            let deliveryLog = BlockPublicationLog()
            let sink = PostgresPolicyCommittedEffectsPublisher(journal: journal, delivery: deliveryLog)
            let publisher = PostgresPolicyOutboxPublisher(journal: journal, ownsScope: { _ in true },
                deliver: { try await sink.publish($0) })
            for _ in 0..<(pendingRequest ? 3 : 2) {
                #expect(try await publisher.runOnce().published == 1)
            }
            #expect(try await journal.pendingPublicationHighWater() == nil)
            let actorKinds = await deliveryLog.kinds(for: peer)
            let targetKinds = await deliveryLog.kinds(for: senderID)
            if pendingRequest {
                #expect(actorKinds == [["relationship"], ["user_block", "relationship"], ["user_block"]])
                #expect(targetKinds == [["relationship"], ["relationship"]])
            } else {
                #expect(actorKinds == [["user_block"], ["user_block"]])
                #expect(targetKinds.isEmpty)
            }
            await publisher.shutdown()
        }
    }
}

private actor BlockPublicationLog: UserShardProjectionDelivering {
    private var log: [UserID: [Set<String>]] = [:]
    func kinds(for user: UserID) -> [Set<String>] { log[user] ?? [] }
    func deliverToCurrentShard(userID: UserID, sourceEventID: EventID, projectionKinds: Set<String>) async throws -> UInt64? {
        log[userID, default: []].append(projectionKinds)
        return 1
    }
}
