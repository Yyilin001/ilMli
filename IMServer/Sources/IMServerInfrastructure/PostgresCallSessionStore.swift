import FluentKit
import Foundation
import IMCore
import IMServerContracts
import SQLKit

/// 基于 PostgreSQL `im.call_sessions` 与 `im.call_participants` 的强一致通话控制面存储。
public final class PostgresCallSessionStore: CallSessionStore, Sendable {
    private let database: any Database

    public init(database: any Database) {
        self.database = database
    }

    public func validateDirectCallEligibility(
        roomID: RoomID,
        callerUserID: UserID,
        callerDeviceID: DeviceID,
        now: Date
    ) async throws -> UserID {
        guard let sql = database as? any SQLDatabase,
              let roomUUID = roomID.uuidValue,
              let callerUUID = callerUserID.uuidValue,
              let callerDeviceUUID = callerDeviceID.uuidValue
        else { throw CallControlError.invalidRequest }

        struct DirectPairRow: Decodable {
            let lowerUserID: UUID
            let higherUserID: UUID
            enum CodingKeys: String, CodingKey {
                case lowerUserID = "lower_user_id"
                case higherUserID = "higher_user_id"
            }
        }
        guard let pair = try await sql.raw("""
            SELECT lower_user_id, higher_user_id
            FROM im.direct_room_pairs
            WHERE room_id = \(bind: roomUUID)
            """).first(decoding: DirectPairRow.self)
        else { throw CallControlError.permissionDenied }

        let calleeUUID: UUID
        if pair.lowerUserID == callerUUID {
            calleeUUID = pair.higherUserID
        } else if pair.higherUserID == callerUUID {
            calleeUUID = pair.lowerUserID
        } else {
            throw CallControlError.permissionDenied
        }

        // 1. 双方账号均未停用，主叫设备未吊销且会话未过期
        struct EligibilityRow: Decodable {
            let deviceActive: Bool
            let accountsActive: Bool
            let isFriend: Bool
            let isBlocked: Bool
            enum CodingKeys: String, CodingKey {
                case deviceActive = "device_active"
                case accountsActive = "accounts_active"
                case isFriend = "is_friend"
                case isBlocked = "is_blocked"
            }
        }
        guard let check = try await sql.raw("""
            SELECT
                EXISTS(
                    SELECT 1 FROM im.auth_devices d
                    WHERE d.user_id = \(bind: callerUUID)
                      AND d.device_id = \(bind: callerDeviceUUID)
                      AND d.revoked_at IS NULL
                      AND d.session_expires_at > \(bind: now)
                ) AS device_active,
                NOT EXISTS(
                    SELECT 1 FROM im.account_disables dis
                    WHERE dis.user_id IN (\(bind: callerUUID), \(bind: calleeUUID))
                ) AS accounts_active,
                EXISTS(
                    SELECT 1 FROM im.user_relationships rel
                    WHERE rel.lower_user_id = \(bind: pair.lowerUserID)
                      AND rel.higher_user_id = \(bind: pair.higherUserID)
                      AND rel.state = 'accepted'
                ) AS is_friend,
                EXISTS(
                    SELECT 1 FROM im.user_blocks b
                    WHERE (b.blocker_user_id = \(bind: callerUUID) AND b.blocked_user_id = \(bind: calleeUUID))
                       OR (b.blocker_user_id = \(bind: calleeUUID) AND b.blocked_user_id = \(bind: callerUUID))
                ) AS is_blocked
            """).first(decoding: EligibilityRow.self),
              check.deviceActive, check.accountsActive, check.isFriend, !check.isBlocked
        else { throw CallControlError.permissionDenied }

        return UserID(uuid: calleeUUID)
    }

    public func createOrMergeDirectCall(
        callID: CallID,
        clientCallID: ClientCallID,
        roomID: RoomID,
        callerUserID: UserID,
        callerDeviceID: DeviceID,
        calleeUserID: UserID,
        kind: CallKind,
        ringDeadlineAt: Date,
        now: Date
    ) async throws -> CallCreateStoreResult {
        guard let callUUID = callID.uuidValue,
              let clientCallUUID = clientCallID.uuidValue,
              let roomUUID = roomID.uuidValue,
              let callerUUID = callerUserID.uuidValue,
              let callerDeviceUUID = callerDeviceID.uuidValue,
              let calleeUUID = calleeUserID.uuidValue
        else { throw CallControlError.invalidRequest }

        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }

            // 锁定房间维度防止并发 Glare 竞态
            try await sql.raw("SELECT pg_advisory_xact_lock(hashtextextended(\(bind: roomUUID.uuidString), 150))").run()

            // 1. 幂等重放检查（同 caller + client_call_id）
            if let existing = try await self.loadSessionByClientCallID(callerUUID: callerUUID, clientCallUUID: clientCallUUID, sql: sql) {
                return .created(session: existing, peerUserID: calleeUserID, isReplay: true)
            }

            // 2. 检查房间是否已有活跃通话（含 Glare 互拨检测）
            if let activeInRoom = try await self.loadActiveSessionInRoom(roomUUID: roomUUID, sql: sql) {
                if activeInRoom.state == .ringing, activeInRoom.callerUserID == calleeUserID {
                    // 同秒互拨 Glare 冲突：统一合并到现有 ringing 会话（按 caller_user_id 字典序较小的 ID 作为确定性胜者；
                    // 在已提交事务的先到会话上原子升级为 connecting，若双方需求含视频则升级为 video）
                    let mergedKind: CallKind = (activeInRoom.currentKind == .video || kind == .video) ? .video : .audio
                    let connectDeadline = now.addingTimeInterval(TimeInterval(CallTimingPolicy.connectTimeoutMilliseconds) / 1_000)
                    guard let winningUUID = activeInRoom.callID.uuidValue else { throw CallControlError.invalidState }
                    try await sql.raw("""
                        UPDATE im.call_sessions
                        SET state = \(bind: CallState.connecting.rawValue),
                            current_kind = \(bind: mergedKind.rawValue),
                            answered_at = \(bind: now),
                            ring_deadline_at = \(bind: connectDeadline),
                            updated_at = \(bind: now)
                        WHERE call_id = \(bind: winningUUID)
                          AND state = \(bind: CallState.ringing.rawValue)
                        """).run()
                    try await sql.raw("""
                        UPDATE im.call_participants
                        SET state = \(bind: CallParticipantState.accepted.rawValue),
                            active_device_id = \(bind: callerDeviceUUID)
                        WHERE call_id = \(bind: winningUUID)
                          AND user_id = \(bind: callerUUID)
                        """).run()
                    guard let updated = try await self.loadSession(callUUID: winningUUID, sql: sql) else {
                        throw CallControlError.callNotFound
                    }
                    return .mergedFromGlare(
                        winningSession: updated,
                        originalCallerUserID: activeInRoom.callerUserID,
                        originalCallerDeviceID: activeInRoom.callerDeviceID,
                        joiningUserID: callerUserID,
                        joiningDeviceID: callerDeviceID
                    )
                }
                throw CallControlError.busy
            }

            // 3. 检查主叫或被叫是否已在其他通话中占线
            struct BusyRow: Decodable { let isBusy: Bool; enum CodingKeys: String, CodingKey { case isBusy = "is_busy" } }
            if let busy = try await sql.raw("""
                SELECT EXISTS(
                    SELECT 1 FROM im.call_participants
                    WHERE user_id IN (\(bind: callerUUID), \(bind: calleeUUID))
                      AND state IN (1, 2, 3)
                ) AS is_busy
                """).first(decoding: BusyRow.self), busy.isBusy {
                throw CallControlError.busy
            }

            let roomName = "call_\(callUUID.uuidString.lowercased())"
            try await sql.raw("""
                INSERT INTO im.call_sessions
                    (call_id, client_call_id, room_id, topology, caller_user_id, caller_device_id,
                     initial_kind, current_kind, state, livekit_room_name, ring_deadline_at, created_at, updated_at)
                VALUES
                    (\(bind: callUUID), \(bind: clientCallUUID), \(bind: roomUUID),
                     \(bind: CallTopology.direct.rawValue), \(bind: callerUUID), \(bind: callerDeviceUUID),
                     \(bind: kind.rawValue), \(bind: kind.rawValue), \(bind: CallState.ringing.rawValue),
                     \(bind: roomName), \(bind: ringDeadlineAt), \(bind: now), \(bind: now))
                """).run()

            try await sql.raw("""
                INSERT INTO im.call_participants (call_id, user_id, role, state, active_device_id)
                VALUES
                    (\(bind: callUUID), \(bind: callerUUID), \(bind: CallParticipantRole.caller.rawValue),
                     \(bind: CallParticipantState.accepted.rawValue), \(bind: callerDeviceUUID)),
                    (\(bind: callUUID), \(bind: calleeUUID), \(bind: CallParticipantRole.callee.rawValue),
                     \(bind: CallParticipantState.invited.rawValue), NULL)
                """).run()

            guard let session = try await self.loadSession(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            return .created(session: session, peerUserID: calleeUserID, isReplay: false)
        }
    }

    public func acceptCall(
        callID: CallID,
        calleeUserID: UserID,
        calleeDeviceID: DeviceID,
        connectDeadlineAt: Date,
        now: Date
    ) async throws -> CallAcceptStoreResult {
        guard let callUUID = callID.uuidValue,
              let calleeUUID = calleeUserID.uuidValue,
              let deviceUUID = calleeDeviceID.uuidValue
        else { throw CallControlError.invalidRequest }

        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard let callee = session.participants.first(where: { $0.userID == calleeUserID && $0.role == .callee }) else {
                throw CallControlError.notParticipant
            }
            if session.state == .connecting || session.state == .active {
                if callee.activeDeviceID != nil && callee.activeDeviceID != calleeDeviceID {
                    return .alreadyAnsweredElsewhere(callID: session.callID, roomID: session.roomID, handledByDeviceID: callee.activeDeviceID)
                }
                if callee.activeDeviceID == calleeDeviceID {
                    return .accepted(session: session, callerUserID: session.callerUserID, callerDeviceID: session.callerDeviceID)
                }
            }
            guard session.state == .ringing else { throw CallControlError.invalidState }

            try await sql.raw("""
                UPDATE im.call_sessions
                SET state = \(bind: CallState.connecting.rawValue),
                    answered_at = \(bind: now),
                    ring_deadline_at = \(bind: connectDeadlineAt),
                    updated_at = \(bind: now)
                WHERE call_id = \(bind: callUUID)
                  AND state = \(bind: CallState.ringing.rawValue)
                """).run()
            try await sql.raw("""
                UPDATE im.call_participants
                SET state = \(bind: CallParticipantState.accepted.rawValue),
                    active_device_id = \(bind: deviceUUID)
                WHERE call_id = \(bind: callUUID)
                  AND user_id = \(bind: calleeUUID)
                """).run()

            guard let updated = try await self.loadSession(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            return .accepted(session: updated, callerUserID: updated.callerUserID, callerDeviceID: updated.callerDeviceID)
        }
    }

    public func rejectCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        try await finalizeByActor(callID: callID, actorUserID: actorUserID, expectedStates: [.ringing], reason: .rejected, requireCaller: false, now: now)
    }

    public func cancelCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        try await finalizeByActor(callID: callID, actorUserID: actorUserID, expectedStates: [.ringing], reason: .cancelled, requireCaller: true, now: now)
    }

    public func hangupCall(callID: CallID, actorUserID: UserID, now: Date) async throws -> CallFinalizeStoreResult {
        guard let callUUID = callID.uuidValue else { throw CallControlError.invalidRequest }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard session.participants.contains(where: { $0.userID == actorUserID }) else {
                throw CallControlError.notParticipant
            }
            if session.state == .ended {
                return CallFinalizeStoreResult(
                    session: session,
                    transitionedToEnded: false,
                    shouldPersistCallRecord: false,
                    endReason: session.endReason ?? .completed
                )
            }
            let reason: CallEndReason
            switch session.state {
            case .ringing:
                reason = (session.callerUserID == actorUserID) ? .cancelled : .rejected
            case .connecting:
                reason = (session.connectedAt != nil) ? .completed : .failed
            case .active:
                reason = .completed
            case .ended:
                reason = session.endReason ?? .completed
            }
            return try await self.markEnded(callUUID: callUUID, reason: reason, now: now, sql: sql)
        }
    }

    public func markParticipantJoined(livekitRoomName: String, userID: UserID, deviceID: DeviceID?, now: Date) async throws -> StoredCallSession? {
        guard let userUUID = userID.uuidValue else { return nil }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return nil }
            guard let session = try await self.loadSessionByRoomNameForUpdate(livekitRoomName: livekitRoomName, sql: sql),
                  let callUUID = session.callID.uuidValue,
                  session.state != .ended
            else { return nil }

            let deviceUUID = deviceID?.uuidValue
            try await sql.raw("""
                UPDATE im.call_participants
                SET state = \(bind: CallParticipantState.joined.rawValue),
                    active_device_id = COALESCE(\(bind: deviceUUID), active_device_id),
                    joined_at = COALESCE(joined_at, \(bind: now))
                WHERE call_id = \(bind: callUUID)
                  AND user_id = \(bind: userUUID)
                """).run()

            guard let reloaded = try await self.loadSession(callUUID: callUUID, sql: sql) else { return nil }
            let joinedCount = reloaded.participants.filter { $0.state == .joined }.count
            if joinedCount >= 2 && reloaded.state == .connecting {
                try await sql.raw("""
                    UPDATE im.call_sessions
                    SET state = \(bind: CallState.active.rawValue),
                        connected_at = COALESCE(connected_at, \(bind: now)),
                        updated_at = \(bind: now)
                    WHERE call_id = \(bind: callUUID)
                      AND state = \(bind: CallState.connecting.rawValue)
                    """).run()
                return try await self.loadSession(callUUID: callUUID, sql: sql)
            }
            return reloaded
        }
    }

    public func markParticipantLeft(livekitRoomName: String, userID: UserID, now: Date) async throws -> CallFinalizeStoreResult? {
        guard let userUUID = userID.uuidValue else { return nil }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return nil }
            guard let session = try await self.loadSessionByRoomNameForUpdate(livekitRoomName: livekitRoomName, sql: sql),
                  let callUUID = session.callID.uuidValue
            else { return nil }
            if session.state == .ended {
                return nil
            }
            try await sql.raw("""
                UPDATE im.call_participants
                SET state = \(bind: CallParticipantState.left.rawValue),
                    left_at = COALESCE(left_at, \(bind: now))
                WHERE call_id = \(bind: callUUID)
                  AND user_id = \(bind: userUUID)
                """).run()
            // 1v1 通话中任一方已正式离开房间即结束整通通话
            if session.topology == .direct {
                let reason: CallEndReason = session.connectedAt != nil ? .completed : .failed
                return try await self.markEnded(callUUID: callUUID, reason: reason, now: now, sql: sql)
            }
            return nil
        }
    }

    public func finalizeRoomFinished(livekitRoomName: String, now: Date) async throws -> CallFinalizeStoreResult? {
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return nil }
            guard let session = try await self.loadSessionByRoomNameForUpdate(livekitRoomName: livekitRoomName, sql: sql),
                  let callUUID = session.callID.uuidValue
            else { return nil }
            if session.state == .ended {
                return CallFinalizeStoreResult(
                    session: session,
                    transitionedToEnded: false,
                    shouldPersistCallRecord: false,
                    endReason: session.endReason ?? .completed
                )
            }
            let reason: CallEndReason = session.connectedAt != nil ? .completed : .failed
            return try await self.markEnded(callUUID: callUUID, reason: reason, now: now, sql: sql)
        }
    }

    public func requestMediaUpgrade(callID: CallID, requesterUserID: UserID, targetKind: CallKind, expiresAt: Date, now: Date) async throws -> StoredCallSession {
        guard let callUUID = callID.uuidValue, let requesterUUID = requesterUserID.uuidValue else {
            throw CallControlError.invalidRequest
        }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard session.participants.contains(where: { $0.userID == requesterUserID }) else {
                throw CallControlError.notParticipant
            }
            guard session.state == .active || session.state == .connecting else {
                throw CallControlError.invalidState
            }
            try await sql.raw("""
                UPDATE im.call_sessions
                SET pending_upgrade_requester_user_id = \(bind: requesterUUID),
                    pending_upgrade_target_kind = \(bind: targetKind.rawValue),
                    pending_upgrade_expires_at = \(bind: expiresAt),
                    updated_at = \(bind: now)
                WHERE call_id = \(bind: callUUID)
                """).run()
            guard let updated = try await self.loadSession(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            return updated
        }
    }

    public func respondMediaUpgrade(callID: CallID, responderUserID: UserID, accepted: Bool, now: Date) async throws -> (session: StoredCallSession, accepted: Bool) {
        guard let callUUID = callID.uuidValue else { throw CallControlError.invalidRequest }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard session.participants.contains(where: { $0.userID == responderUserID }) else {
                throw CallControlError.notParticipant
            }
            guard let requester = session.pendingUpgradeRequesterUserID,
                  let targetKind = session.pendingUpgradeTargetKind,
                  let expiresAt = session.pendingUpgradeExpiresAt,
                  requester != responderUserID
            else { throw CallControlError.upgradeNotPending }

            let effectiveAccepted = accepted && now <= expiresAt
            let nextKind = effectiveAccepted ? targetKind : session.currentKind
            try await sql.raw("""
                UPDATE im.call_sessions
                SET current_kind = \(bind: nextKind.rawValue),
                    pending_upgrade_requester_user_id = NULL,
                    pending_upgrade_target_kind = NULL,
                    pending_upgrade_expires_at = NULL,
                    updated_at = \(bind: now)
                WHERE call_id = \(bind: callUUID)
                """).run()
            guard let updated = try await self.loadSession(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            return (updated, effectiveAccepted)
        }
    }

    public func downgradeMedia(callID: CallID, actorUserID: UserID, targetKind: CallKind, now: Date) async throws -> StoredCallSession {
        guard let callUUID = callID.uuidValue else { throw CallControlError.invalidRequest }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard session.participants.contains(where: { $0.userID == actorUserID }) else {
                throw CallControlError.notParticipant
            }
            guard session.state == .active || session.state == .connecting else {
                throw CallControlError.invalidState
            }
            try await sql.raw("""
                UPDATE im.call_sessions
                SET current_kind = \(bind: targetKind.rawValue),
                    pending_upgrade_requester_user_id = NULL,
                    pending_upgrade_target_kind = NULL,
                    pending_upgrade_expires_at = NULL,
                    updated_at = \(bind: now)
                WHERE call_id = \(bind: callUUID)
                """).run()
            guard let updated = try await self.loadSession(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            return updated
        }
    }

    public func loadCallForGrantRenew(callID: CallID, actorUserID: UserID, actorDeviceID: DeviceID, now: Date) async throws -> StoredCallSession {
        guard let sql = database as? any SQLDatabase, let callUUID = callID.uuidValue else {
            throw CallControlError.invalidRequest
        }
        guard let session = try await loadSession(callUUID: callUUID, sql: sql) else {
            throw CallControlError.callNotFound
        }
        guard session.state == .connecting || session.state == .active else {
            throw CallControlError.invalidState
        }
        guard let participant = session.participants.first(where: { $0.userID == actorUserID }),
              participant.activeDeviceID == actorDeviceID
        else { throw CallControlError.notParticipant }
        if session.topology == .direct {
            _ = try await validateDirectCallEligibility(
                roomID: session.roomID,
                callerUserID: actorUserID,
                callerDeviceID: actorDeviceID,
                now: now
            )
        }
        return session
    }

    public func loadActiveCall(for userID: UserID, now: Date) async throws -> StoredCallSession? {
        guard let sql = database as? any SQLDatabase, let userUUID = userID.uuidValue else {
            throw CallControlError.invalidRequest
        }
        struct CallIDRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        guard let row = try await sql.raw("""
            SELECT s.call_id
            FROM im.call_sessions s
            JOIN im.call_participants p ON p.call_id = s.call_id
            WHERE p.user_id = \(bind: userUUID)
              AND s.state IN (1, 2, 3)
              AND p.state IN (1, 2, 3)
            ORDER BY s.created_at DESC
            LIMIT 1
            """).first(decoding: CallIDRow.self)
        else { return nil }
        return try await loadSession(callUUID: row.callID, sql: sql)
    }

    public func loadExpiredConnectingCalls(now: Date, limit: Int) async throws -> [StoredCallSession] {
        guard let sql = database as? any SQLDatabase else { return [] }
        struct CallIDRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        let rows = try await sql.raw("""
            SELECT call_id
            FROM im.call_sessions
            WHERE state = \(bind: CallState.connecting.rawValue)
              AND ring_deadline_at <= \(bind: now)
            ORDER BY ring_deadline_at ASC
            LIMIT \(bind: max(1, limit))
            """).all(decoding: CallIDRow.self)
        var sessions: [StoredCallSession] = []
        sessions.reserveCapacity(rows.count)
        for row in rows {
            if let session = try await loadSession(callUUID: row.callID, sql: sql) {
                sessions.append(session)
            }
        }
        return sessions
    }

    public func promoteConnectingCallToActive(callID: CallID, now: Date) async throws -> StoredCallSession? {
        guard let callUUID = callID.uuidValue else { return nil }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return nil }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                return nil
            }
            guard session.state == .connecting else {
                return session.state == .active ? session : nil
            }
            let effectiveConnectedAt = session.connectedAt ?? session.answeredAt ?? now
            try await sql.raw("""
                UPDATE im.call_sessions
                SET state = \(bind: CallState.active.rawValue),
                    connected_at = COALESCE(connected_at, \(bind: effectiveConnectedAt)),
                    updated_at = \(bind: now)
                WHERE call_id = \(bind: callUUID)
                  AND state = \(bind: CallState.connecting.rawValue)
                """).run()
            try await sql.raw("""
                UPDATE im.call_participants
                SET state = \(bind: CallParticipantState.joined.rawValue),
                    joined_at = COALESCE(joined_at, \(bind: effectiveConnectedAt))
                WHERE call_id = \(bind: callUUID)
                  AND state = \(bind: CallParticipantState.accepted.rawValue)
                """).run()
            return try await self.loadSession(callUUID: callUUID, sql: sql)
        }
    }

    public func reapExpiredCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult] {
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return [] }
            struct ExpiredRow: Decodable {
                let callID: UUID
                let state: Int16
                enum CodingKeys: String, CodingKey { case callID = "call_id"; case state }
            }
            let rows = try await sql.raw("""
                SELECT call_id, state
                FROM im.call_sessions
                WHERE state IN (1, 2)
                  AND ring_deadline_at <= \(bind: now)
                ORDER BY ring_deadline_at ASC
                LIMIT \(bind: max(1, limit))
                FOR UPDATE SKIP LOCKED
                """).all(decoding: ExpiredRow.self)

            var results: [CallFinalizeStoreResult] = []
            results.reserveCapacity(rows.count)
            for row in rows {
                let reason: CallEndReason = (row.state == CallState.ringing.rawValue) ? .missed : .failed
                let finalized = try await self.markEnded(callUUID: row.callID, reason: reason, now: now, sql: sql)
                results.append(finalized)
            }
            return results
        }
    }

    public func reapIneligibleActiveCalls(now: Date, limit: Int) async throws -> [CallFinalizeStoreResult] {
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { return [] }
            struct IneligibleRow: Decodable {
                let callID: UUID
                let state: Int16
                enum CodingKeys: String, CodingKey { case callID = "call_id"; case state }
            }
            let rows = try await sql.raw("""
                SELECT s.call_id, s.state
                FROM im.call_sessions s
                JOIN im.direct_room_pairs p ON p.room_id = s.room_id
                WHERE s.state IN (1, 2, 3)
                  AND (
                    EXISTS (
                        SELECT 1 FROM im.user_blocks b
                        WHERE (b.blocker_user_id = p.lower_user_id AND b.blocked_user_id = p.higher_user_id)
                           OR (b.blocker_user_id = p.higher_user_id AND b.blocked_user_id = p.lower_user_id)
                    )
                    OR NOT EXISTS (
                        SELECT 1 FROM im.user_relationships rel
                        WHERE rel.lower_user_id = p.lower_user_id
                          AND rel.higher_user_id = p.higher_user_id
                          AND rel.state = 'accepted'
                    )
                    OR EXISTS (
                        SELECT 1 FROM im.account_disables dis
                        WHERE dis.user_id IN (p.lower_user_id, p.higher_user_id)
                    )
                  )
                ORDER BY s.created_at ASC
                LIMIT \(bind: max(1, limit))
                FOR UPDATE OF s SKIP LOCKED
                """).all(decoding: IneligibleRow.self)

            var results: [CallFinalizeStoreResult] = []
            results.reserveCapacity(rows.count)
            for row in rows {
                let reason: CallEndReason = (row.state == CallState.active.rawValue) ? .completed : .cancelled
                let finalized = try await self.markEnded(callUUID: row.callID, reason: reason, now: now, sql: sql)
                results.append(finalized)
            }
            return results
        }
    }

    public func loadActiveCallsForMediaReconciliation(olderThan: Date, limit: Int) async throws -> [StoredCallSession] {
        guard let sql = database as? any SQLDatabase else { return [] }
        struct CallIDRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        let rows = try await sql.raw("""
            SELECT call_id
            FROM im.call_sessions
            WHERE state = 3
              AND COALESCE(connected_at, created_at) <= \(bind: olderThan)
            ORDER BY COALESCE(connected_at, created_at) ASC
            LIMIT \(bind: max(1, limit))
            """).all(decoding: CallIDRow.self)
        var sessions: [StoredCallSession] = []
        sessions.reserveCapacity(rows.count)
        for row in rows {
            if let session = try await loadSession(callUUID: row.callID, sql: sql) {
                sessions.append(session)
            }
        }
        return sessions
    }

    public func claimAndRecordMessageID(callID: CallID, messageID: MessageID) async throws -> Bool {
        guard let sql = database as? any SQLDatabase,
              let callUUID = callID.uuidValue,
              let msgUUID = messageID.uuidValue
        else { return false }
        struct ClaimRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        let updated = try await sql.raw("""
            UPDATE im.call_sessions
            SET record_message_id = \(bind: msgUUID), updated_at = now()
            WHERE call_id = \(bind: callUUID)
              AND record_message_id IS NULL
            RETURNING call_id
            """).first(decoding: ClaimRow.self)
        return updated != nil
    }

    // MARK: - Private SQL Helpers

    private func finalizeByActor(
        callID: CallID,
        actorUserID: UserID,
        expectedStates: Set<CallState>,
        reason: CallEndReason,
        requireCaller: Bool,
        now: Date
    ) async throws -> CallFinalizeStoreResult {
        guard let callUUID = callID.uuidValue else { throw CallControlError.invalidRequest }
        return try await database.transaction { transaction in
            guard let sql = transaction as? any SQLDatabase else { throw CallControlError.invalidState }
            guard let session = try await self.loadSessionForUpdate(callUUID: callUUID, sql: sql) else {
                throw CallControlError.callNotFound
            }
            guard session.participants.contains(where: { $0.userID == actorUserID }) else {
                throw CallControlError.notParticipant
            }
            if requireCaller && session.callerUserID != actorUserID {
                throw CallControlError.permissionDenied
            }
            if !requireCaller && session.callerUserID == actorUserID {
                throw CallControlError.permissionDenied
            }
            if session.state == .ended {
                return CallFinalizeStoreResult(
                    session: session,
                    transitionedToEnded: false,
                    shouldPersistCallRecord: false,
                    endReason: session.endReason ?? reason
                )
            }
            guard expectedStates.contains(session.state) else {
                throw CallControlError.invalidState
            }
            return try await self.markEnded(callUUID: callUUID, reason: reason, now: now, sql: sql)
        }
    }

    private func markEnded(
        callUUID: UUID,
        reason: CallEndReason,
        now: Date,
        sql: any SQLDatabase
    ) async throws -> CallFinalizeStoreResult {
        try await sql.raw("""
            UPDATE im.call_sessions
            SET state = \(bind: CallState.ended.rawValue),
                end_reason = \(bind: reason.rawValue),
                ended_at = COALESCE(ended_at, \(bind: now)),
                pending_upgrade_requester_user_id = NULL,
                pending_upgrade_target_kind = NULL,
                pending_upgrade_expires_at = NULL,
                updated_at = \(bind: now)
            WHERE call_id = \(bind: callUUID)
              AND state <> \(bind: CallState.ended.rawValue)
            """).run()
        let participantEndState: Int16 = (reason == .rejected) ? CallParticipantState.rejected.rawValue : CallParticipantState.left.rawValue
        try await sql.raw("""
            UPDATE im.call_participants
            SET state = \(bind: participantEndState),
                left_at = COALESCE(left_at, \(bind: now))
            WHERE call_id = \(bind: callUUID)
              AND state IN (1, 2, 3)
            """).run()
        guard let ended = try await loadSession(callUUID: callUUID, sql: sql) else {
            throw CallControlError.callNotFound
        }
        return CallFinalizeStoreResult(
            session: ended,
            transitionedToEnded: true,
            shouldPersistCallRecord: ended.recordMessageID == nil,
            endReason: ended.endReason ?? reason
        )
    }

    private func loadSessionByClientCallID(callerUUID: UUID, clientCallUUID: UUID, sql: any SQLDatabase) async throws -> StoredCallSession? {
        struct IDRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        guard let row = try await sql.raw("""
            SELECT call_id FROM im.call_sessions
            WHERE caller_user_id = \(bind: callerUUID) AND client_call_id = \(bind: clientCallUUID)
            """).first(decoding: IDRow.self)
        else { return nil }
        return try await loadSession(callUUID: row.callID, sql: sql)
    }

    private func loadActiveSessionInRoom(roomUUID: UUID, sql: any SQLDatabase) async throws -> StoredCallSession? {
        struct IDRow: Decodable { let callID: UUID; enum CodingKeys: String, CodingKey { case callID = "call_id" } }
        guard let row = try await sql.raw("""
            SELECT call_id FROM im.call_sessions
            WHERE room_id = \(bind: roomUUID) AND state IN (1, 2, 3)
            FOR UPDATE
            """).first(decoding: IDRow.self)
        else { return nil }
        return try await loadSession(callUUID: row.callID, sql: sql)
    }

    private func loadSessionForUpdate(callUUID: UUID, sql: any SQLDatabase) async throws -> StoredCallSession? {
        guard let row = try await sql.raw("""
            SELECT call_id, client_call_id, room_id, topology, caller_user_id, caller_device_id,
                   initial_kind, current_kind, state, end_reason, livekit_room_name,
                   ring_deadline_at, answered_at, connected_at, ended_at,
                   pending_upgrade_requester_user_id, pending_upgrade_target_kind,
                   pending_upgrade_expires_at, record_message_id, created_at
            FROM im.call_sessions
            WHERE call_id = \(bind: callUUID)
            FOR UPDATE
            """).first(decoding: CallSessionRow.self)
        else { return nil }
        let participants = try await loadParticipants(callUUID: callUUID, sql: sql)
        return try row.toDomain(participants: participants)
    }

    private func loadSessionByRoomNameForUpdate(livekitRoomName: String, sql: any SQLDatabase) async throws -> StoredCallSession? {
        guard let row = try await sql.raw("""
            SELECT call_id, client_call_id, room_id, topology, caller_user_id, caller_device_id,
                   initial_kind, current_kind, state, end_reason, livekit_room_name,
                   ring_deadline_at, answered_at, connected_at, ended_at,
                   pending_upgrade_requester_user_id, pending_upgrade_target_kind,
                   pending_upgrade_expires_at, record_message_id, created_at
            FROM im.call_sessions
            WHERE livekit_room_name = \(bind: livekitRoomName)
            FOR UPDATE
            """).first(decoding: CallSessionRow.self)
        else { return nil }
        let participants = try await loadParticipants(callUUID: row.callID, sql: sql)
        return try row.toDomain(participants: participants)
    }

    private func loadSession(callUUID: UUID, sql: any SQLDatabase) async throws -> StoredCallSession? {
        guard let row = try await sql.raw("""
            SELECT call_id, client_call_id, room_id, topology, caller_user_id, caller_device_id,
                   initial_kind, current_kind, state, end_reason, livekit_room_name,
                   ring_deadline_at, answered_at, connected_at, ended_at,
                   pending_upgrade_requester_user_id, pending_upgrade_target_kind,
                   pending_upgrade_expires_at, record_message_id, created_at
            FROM im.call_sessions
            WHERE call_id = \(bind: callUUID)
            """).first(decoding: CallSessionRow.self)
        else { return nil }
        let participants = try await loadParticipants(callUUID: callUUID, sql: sql)
        return try row.toDomain(participants: participants)
    }

    private func loadParticipants(callUUID: UUID, sql: any SQLDatabase) async throws -> [CallParticipantSnapshot] {
        let rows = try await sql.raw("""
            SELECT user_id, role, state, active_device_id
            FROM im.call_participants
            WHERE call_id = \(bind: callUUID)
            ORDER BY role ASC, user_id ASC
            """).all(decoding: CallParticipantRow.self)
        return try rows.map { row in
            guard let role = CallParticipantRole(rawValue: row.role),
                  let state = CallParticipantState(rawValue: row.state)
            else { throw CallControlError.invalidState }
            return CallParticipantSnapshot(
                userID: UserID(uuid: row.userID),
                role: role,
                state: state,
                activeDeviceID: row.activeDeviceID.map(DeviceID.init(uuid:))
            )
        }
    }
}

private struct CallSessionRow: Decodable {
    let callID: UUID
    let clientCallID: UUID
    let roomID: UUID
    let topology: Int16
    let callerUserID: UUID
    let callerDeviceID: UUID
    let initialKind: Int16
    let currentKind: Int16
    let state: Int16
    let endReason: Int16?
    let livekitRoomName: String
    let ringDeadlineAt: Date
    let answeredAt: Date?
    let connectedAt: Date?
    let endedAt: Date?
    let pendingUpgradeRequesterUserID: UUID?
    let pendingUpgradeTargetKind: Int16?
    let pendingUpgradeExpiresAt: Date?
    let recordMessageID: UUID?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case callID = "call_id"
        case clientCallID = "client_call_id"
        case roomID = "room_id"
        case topology
        case callerUserID = "caller_user_id"
        case callerDeviceID = "caller_device_id"
        case initialKind = "initial_kind"
        case currentKind = "current_kind"
        case state
        case endReason = "end_reason"
        case livekitRoomName = "livekit_room_name"
        case ringDeadlineAt = "ring_deadline_at"
        case answeredAt = "answered_at"
        case connectedAt = "connected_at"
        case endedAt = "ended_at"
        case pendingUpgradeRequesterUserID = "pending_upgrade_requester_user_id"
        case pendingUpgradeTargetKind = "pending_upgrade_target_kind"
        case pendingUpgradeExpiresAt = "pending_upgrade_expires_at"
        case recordMessageID = "record_message_id"
        case createdAt = "created_at"
    }

    func toDomain(participants: [CallParticipantSnapshot]) throws -> StoredCallSession {
        guard let topology = CallTopology(rawValue: topology),
              let initialKind = CallKind(rawValue: initialKind),
              let currentKind = CallKind(rawValue: currentKind),
              let state = CallState(rawValue: state)
        else { throw CallControlError.invalidState }
        return StoredCallSession(
            callID: CallID(uuid: callID),
            clientCallID: ClientCallID(uuid: clientCallID),
            roomID: RoomID(uuid: roomID),
            topology: topology,
            callerUserID: UserID(uuid: callerUserID),
            callerDeviceID: DeviceID(uuid: callerDeviceID),
            initialKind: initialKind,
            currentKind: currentKind,
            state: state,
            endReason: endReason.flatMap(CallEndReason.init(rawValue:)),
            livekitRoomName: livekitRoomName,
            ringDeadlineAt: ringDeadlineAt,
            answeredAt: answeredAt,
            connectedAt: connectedAt,
            endedAt: endedAt,
            pendingUpgradeRequesterUserID: pendingUpgradeRequesterUserID.map(UserID.init(uuid:)),
            pendingUpgradeTargetKind: pendingUpgradeTargetKind.flatMap(CallKind.init(rawValue:)),
            pendingUpgradeExpiresAt: pendingUpgradeExpiresAt,
            recordMessageID: recordMessageID.map(MessageID.init(uuid:)),
            createdAt: createdAt,
            participants: participants
        )
    }
}

private struct CallParticipantRow: Decodable {
    let userID: UUID
    let role: Int16
    let state: Int16
    let activeDeviceID: UUID?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case role
        case state
        case activeDeviceID = "active_device_id"
    }
}
