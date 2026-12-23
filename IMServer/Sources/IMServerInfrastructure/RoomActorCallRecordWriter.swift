import Foundation
import IMActorContracts
import IMCore
import IMServerContracts

/// 通过 Room Actor 权威写入通道将结构化 `CallRecord` 落库为房间正式消息（按 `call_id` 幂等）。
public final class RoomActorCallRecordWriter: CallRecordMessageWriter, Sendable {
    public typealias RoomCommandCaller = @Sendable (RoomRequest, UserID, ContinuousClock.Instant) async throws -> RoomResponse

    private let callRoom: RoomCommandCaller

    public init(callRoom: @escaping RoomCommandCaller) {
        self.callRoom = callRoom
    }

    public func persistCallRecord(roomID: RoomID, record: CallRecord, now: Date) async throws -> MessageID {
        let clientMessageID = try ClientMessageID(record.callID.rawValue)
        let sendCommand = try SendMessageCommand(
            roomID: roomID,
            senderUserID: record.callerUserID,
            clientMessageID: clientMessageID,
            text: record.summaryPreviewText,
            callRecord: record,
            limits: .standard
        )
        let deadlineMs = UInt64(max(1, Int64((now.addingTimeInterval(600).timeIntervalSince1970 * 1_000).rounded())))
        let operation = try MessageSendOperationCommand(
            command: sendCommand,
            firstSubmissionDeadlineMilliseconds: deadlineMs
        )
        let response = try await callRoom(
            .messaging(.sendOperation(operation)),
            record.callerUserID,
            .now.advanced(by: .seconds(5))
        )
        guard case .messaging(.sendOperation(.receipt(let receipt))) = response,
              case .accepted(let acceptance) = receipt.outcome
        else {
            throw CallControlError.invalidState
        }
        return acceptance.messageID
    }
}
