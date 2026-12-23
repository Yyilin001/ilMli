@testable import IMServerApplication
@testable import IMServerContracts
@testable import IMServerInfrastructure
import FluentKit
import FluentPostgresDriver
import Foundation
import IMActorContracts
import IMCore
import SQLKit
import Testing

extension PostgresRoomWriteStoreIntegrationTests {
    @Test("临时封禁只接受有界时长，跨策略进程传输时保留全部操作身份")
    func accountRestorationContracts() throws {
        let id = UserID(uuid: UUID())
        let operationID = UUID()
        for invalid in [-1, 0, 59, 31_536_001] {
            #expect(throws: AccountDisableError.invalidDuration) {
                try AccountDisableCommand(userID: id, operationID: operationID, reason: .policyEnforcement, durationSeconds: invalid)
            }
        }
        #expect(throws: AccountDisableError.operationConflict) {
            try AccountRestoreCommand(userID: id, operationID: operationID, disableOperationID: operationID)
        }
        for duration in [nil, 60, 31_536_000] as [Int?] {
            let command = try AccountDisableCommand(userID: id, operationID: operationID,
                reason: .policyEnforcement, durationSeconds: duration)
            let mutation = DurablePolicyMutation.disable(try .init(command: command, operatorPrincipal: "admin:ops"))
            let reconstructed = try DurablePolicyMutation(wire: mutation.wire)
            #expect(try reconstructed.json == mutation.json)
            #expect(try reconstructed.fingerprint == mutation.fingerprint)
        }
        let restore = DurablePolicyMutation.restore(.init(userID: try #require(id.uuidValue),
            operationID: UUID(), disableOperationID: operationID, operatorPrincipal: "admin:ops"))
        let wire = try JSONDecoder().decode(PolicyMutationCommand.self, from: JSONEncoder().encode(restore.wire))
        let reconstructed = try DurablePolicyMutation(wire: wire)
        #expect(try reconstructed.json == restore.json)
        #expect(try reconstructed.fingerprint == restore.fingerprint)
    }

    @Test("到期解封会更新热授权状态，旧设备、旧令牌和迟到的停用操作均不可复活")
    func accountRestorationExpiryAndReplay() async throws {
        try await withRoomWriteSchema(maxConnectionsPerEventLoop: 3) { resources, sql in
            let database = resources.database(.psql)
            let user = UUID()
            let userID = UserID(uuid: user)
            let deviceID = DeviceID(uuid: UUID())
            let tokenKey = try AccessTokenHMACKey(rawBytes: Data(repeating: 0x61, count: 32))
            let issuer = try PostgresDeviceCredentialService(database: database, tokenHMACKey: tokenKey,
                replayEnvelopeKey: CredentialReplayEnvelopeKey(rawBytes: Data(repeating: 0x62, count: 32)))
            let gateway = PostgresGatewayAuthenticator(database: database, tokenKey: tokenKey, refreshInterval: .seconds(60))
            try await sql.raw("""
                INSERT INTO im.public_user_profiles(user_id, public_handle, display_name, created_at, updated_at)
                VALUES (\(bind: user), 'restore_case', '恢复', NOW(), NOW())
                """).run()
            let registration = TrustedDeviceRegistration(userID: userID, deviceID: deviceID, operationID: UUID())
            guard case .issued(let old) = try await issuer.register(registration) else {
                Issue.record("Failed to issue original credentials")
                return
            }
            _ = try await gateway.authenticateSession(accessToken: old.accessToken, deviceID: deviceID)
            await gateway.flushActivityForTesting()
            try await withFixturePolicyOwners(database: database, projectionDelivery: SuccessfulProjectionDelivery()) { owners in
                let service = try PostgresAccountDisableService(operatorPrincipal: "admin:ops", policyOwners: owners)
                let expiry = try PostgresAccountDisableService(operatorPrincipal: "admin:system.expiry", policyOwners: owners)
                let disable = try AccountDisableCommand(userID: userID, operationID: UUID(), reason: .policyEnforcement,
                    durationSeconds: 60)
                func active() async throws -> Bool {
                    let snapshot = try await owners.registrationSnapshots(scopes: [.account(user)])[0]
                    guard case .account(let account) = snapshot.facts else { throw AccountDisableError.unavailable }
                    return account.isActive
                }
                #expect(try await active())
                guard case .disabled(let at) = try await service.disable(disable) else {
                    Issue.record("Expected a new restriction")
                    return
                }
                #expect(try await active() == false)
                #expect(try await PostgresAccountDisableService.expiredDisables(database: database).isEmpty)
                #expect(try await count("im.account_disables WHERE expires_at = disabled_at + interval '60 seconds'", on: sql) == 1)
                await #expect(throws: GatewayAuthenticationError.unauthenticated) {
                    try await gateway.authenticateSession(accessToken: old.accessToken, deviceID: deviceID)
                }
                // 在封禁后才启动的网关没有此前的进程内通知，只能从数据库引导。
                let replica = PostgresGatewayAuthenticator(database: database, tokenKey: tokenKey, refreshInterval: .zero)
                await #expect(throws: GatewayAuthenticationError.unauthenticated) {
                    try await replica.authenticateSession(accessToken: old.accessToken, deviceID: deviceID)
                }
                let conflicting = try AccountDisableCommand(userID: userID, operationID: disable.operationID,
                    reason: .policyEnforcement, durationSeconds: 61)
                await #expect(throws: AccountDisableError.operationConflict) { try await service.disable(conflicting) }

                // 将测试数据回拨，不靠等待时钟推进触发扫描。
                try await sql.raw("""
                    UPDATE im.account_disables SET expires_at = CURRENT_TIMESTAMP,
                        disabled_at = CURRENT_TIMESTAMP - interval '60 seconds'
                    """).run()
                let first = try #require(try await PostgresAccountDisableService.expiredDisables(database: database).first)
                let next = try #require(try await PostgresAccountDisableService.expiredDisables(database: database).first)
                #expect(first.operationID == next.operationID)
                #expect(first.disableOperationID == disable.operationID)
                #expect(first.userID == user)
                let restore = try AccountRestoreCommand(userID: userID, operationID: first.operationID, disableOperationID: first.disableOperationID)
                #expect(try await expiry.restore(restore) == .restored)
                #expect(try await expiry.restore(restore) == .restored)
                #expect(try await active())
                #expect(try await count("im.account_disable_history", on: sql) == 1)
                #expect(try await count("im.public_user_profiles WHERE state='active' AND revision=3 AND visibility_revision=3", on: sql) == 1)
                #expect(try await count("im.public_profile_update_outbox", on: sql) == 2)
                #expect(try await count("im.account_disables", on: sql) == 0)
                #expect(try await issuer.register(registration) == .deviceUnavailable)
                let refresh = try DeviceCredentialRefresh(userID: userID, deviceID: deviceID,
                    refreshCredential: old.refreshCredential, revocationCredential: old.revocationCredential, operationID: UUID())
                #expect(try await issuer.refresh(refresh) == .terminalRejection)
                await #expect(throws: GatewayAuthenticationError.unauthenticated) {
                    try await gateway.authenticateSession(accessToken: old.accessToken, deviceID: deviceID)
                }
                let freshID = DeviceID(uuid: UUID())
                let freshRegistration = TrustedDeviceRegistration(userID: userID, deviceID: freshID, operationID: UUID())
                guard case .issued(let fresh) = try await issuer.register(freshRegistration) else {
                    Issue.record("A fresh login should succeed")
                    return
                }
                #expect(try await service.disable(disable) == .idempotent(disabledAt: at))
                _ = try await gateway.authenticateSession(accessToken: fresh.accessToken, deviceID: freshID)
                await gateway.flushActivityForTesting()
                await #expect(throws: GatewayAuthenticationError.unauthenticated) {
                    try await replica.authenticateSession(accessToken: old.accessToken, deviceID: deviceID)
                }
                _ = try await replica.authenticateSession(accessToken: fresh.accessToken, deviceID: freshID)
                await replica.flushActivityForTesting()
                // 模拟已发布策略日志被清理，旧命令依然只能命中归档。
                try await sql.raw("DELETE FROM im.policy_authorization_outbox").run()
                try await sql.raw("DELETE FROM im.policy_authorization_changes").run()
                guard case .idempotent = try await service.disable(disable) else {
                    Issue.record("Archived disable was applied again")
                    return
                }
                #expect(try await active())
                _ = try await gateway.authenticateSession(accessToken: fresh.accessToken, deviceID: freshID)
                await gateway.flushActivityForTesting()
                let second = try AccountDisableCommand(userID: userID, operationID: UUID(), reason: .credentialCompromise)
                _ = try await service.disable(second)
                #expect(try await expiry.restore(restore) == .restored)
                let delayed = try AccountRestoreCommand(userID: userID, operationID: UUID(), disableOperationID: disable.operationID)
                #expect(try await service.restore(delayed) == .notCurrent)
                #expect(try await active() == false)
                #expect(try await count("im.account_disables WHERE expires_at IS NULL", on: sql) == 1)
                #expect(try await PostgresAccountDisableService.expiredDisables(database: database).isEmpty)
                let release = try AccountRestoreCommand(userID: userID, operationID: UUID(), disableOperationID: second.operationID)
                #expect(try await service.restore(release) == .restored)
                #expect(try await active())
                #expect(try await count("im.account_disable_history", on: sql) == 2)
            }
        }
    }

    @Test("已激活的单聊在封禁期拒绝消息，解除后同一房间可双向发信")
    func accountRestorationLiveDirectRoom() async throws {
        try await withSeededRoom { database, sql in
            let profile = try forwardImportTestProfile()
            let now = Date()
            let peer = UserID(uuid: memberTwoUUID)
            let room = try await DirectRoomOperationTestFixture(database: database, capacityProfile: profile,
                roomShardID: "room-a", roomID: .init(uuid: UUID()), now: { now }).openedIdentity(
                    actorUserID: senderID, operationID: .init(uuid: UUID()), targetUserID: peer,
                    firstSubmissionDeadlineMilliseconds: DirectRoomOperationTestFixture.deadline(now))
            try await withFixturePolicyOwners(database: database, projectionDelivery: SuccessfulProjectionDelivery()) { owners in
                let service = try PostgresAccountDisableService(operatorPrincipal: "admin:ops", policyOwners: owners)
                let policies = RoomPolicyAuthorizationService(roomDatabase: database,
                    policyOwners: owners, endpoint: "room-a", maximumRooms: 1)
                let store = PostgresMessageSendOperationStore(database: database,
                    writes: PostgresRoomWriteStore(database: database, contentReviewMode: .disabled)
                        .usingControlDatabase(database).usingPolicyAuthorizations(policies))
                do {
                    try await withRoomActivation(database: database, roomID: room.roomID) { token in
                        @Sendable func send(from sender: UserID, allowed: Bool) async throws {
                            let command = try MessageSendOperationCommand(command: .init(roomID: room.roomID,
                                senderUserID: sender, clientMessageID: .init(uuid: UUID()), text: "直聊", limits: .init(maxUTF8Bytes: 64)),
                                firstSubmissionDeadlineMilliseconds: UInt64(Date().timeIntervalSince1970 * 1000) + 60_000)
                            let prepared = try await policies.prepareOwnerBatches(store: store,
                                requests: [.init(commands: [command], token: token, deadline: .now + .seconds(5))], now: Date.init)
                            let results = try await store.executeIndependentRoomTurns(prepared.map { try $0.get() },
                                capacityProfile: profile, identifiers: .init(), now: Date.init)
                            guard case .sendOperation(.receipt(let receipt))? = try results[0].get().first else {
                                throw RoomWriteStoreError.corruptPersistenceState
                            }
                            switch receipt.outcome {
                            case .accepted: #expect(allowed)
                            case .rejected(.directPolicyDenied), .rejected(.permissionDenied): #expect(!allowed)
                            default: Issue.record("Unexpected send result")
                            }
                        }
                        try await send(from: senderID, allowed: true)
                        try await send(from: peer, allowed: true)
                        let ban = try AccountDisableCommand(userID: peer, operationID: UUID(), reason: .policyEnforcement)
                        _ = try await service.disable(ban)
                        try await send(from: senderID, allowed: false)
                        try await send(from: peer, allowed: false)
                        let restore = try AccountRestoreCommand(userID: peer, operationID: UUID(), disableOperationID: ban.operationID)
                        #expect(try await service.restore(restore) == .restored)
                        try await send(from: senderID, allowed: true)
                        try await send(from: peer, allowed: true)
                        #expect(try await count("im.messages", on: sql) == 4)
                    }
                    await policies.shutdown()
                } catch {
                    await policies.shutdown()
                    throw error
                }
            }
        }
    }

    @Test("解封不公开曾经隐藏、已删除、策略独立暂停或其后被另行修改的资料")
    func accountRestorationRespectsPriorVisibility() async throws {
        try await withRoomWriteSchema(maxConnectionsPerEventLoop: 2) { resources, sql in
            try await withFixturePolicyOwners(database: resources.database(.psql), projectionDelivery: SuccessfulProjectionDelivery()) { owners in
                let service = try PostgresAccountDisableService(operatorPrincipal: "admin:ops", policyOwners: owners)
                for state in ["hidden", "suspended", "deleted", "active"] {
                    let id = UUID()
                    let user = UserID(uuid: id)
                    try await sql.raw("""
                        INSERT INTO im.public_user_profiles(user_id,public_handle,display_name,state,created_at,updated_at)
                        VALUES (\(bind: id), \(bind: "restore_" + state), '恢复', \(bind: state), NOW(), NOW())
                        """).run()
                    let ban = try AccountDisableCommand(userID: user, operationID: UUID(), reason: .policyEnforcement)
                    _ = try await service.disable(ban)
                    if state == "active" {
                        try await sql.raw("UPDATE im.public_user_profiles SET revision=revision+1 WHERE user_id=\(bind: id)").run()
                    }
                    let release = try AccountRestoreCommand(userID: user, operationID: UUID(), disableOperationID: ban.operationID)
                    #expect(try await service.restore(release) == .restored)
                    let actual = try await sql.raw("SELECT state AS value FROM im.public_user_profiles WHERE user_id=\(bind: id)")
                        .first(decoding: StringValueRow.self)?.value
                    #expect(actual == (state == "active" ? "suspended" : state))
                }
            }
        }
    }
}
