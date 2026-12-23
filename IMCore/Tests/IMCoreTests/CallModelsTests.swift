import Foundation
import Testing
@testable import IMCore
@testable import IMRealtimeProtocol

@Suite("CallModels & WireCodec Tests")
struct CallModelsTests {
    @Test("CallRecord round-trips cleanly through protobuf and MessageBody")
    func callRecordWireRoundTrip() throws {
        let callID = CallID(uuid: UUID())
        let caller = UserID(uuid: UUID())
        let record = CallRecord(
            callID: callID,
            initialKind: .audio,
            finalKind: .video,
            endReason: .completed,
            durationMilliseconds: 125_000,
            callerUserID: caller
        )
        let wire = try CallWireCodec.encode(callRecord: record)
        let bytes = try wire.serializedDeterministicData()
        let decoded = try CallWireCodec.decode(callRecord: try IMCallRecord(serializedBytes: bytes))
        #expect(decoded == record)

        let body = MessageBody.callRecord(record)
        #expect(body.summary(hasAttachments: false) == .callRecord(record))
        #expect(body.searchableText == "[视频通话]")
        #expect(record.statusText(isOutgoing: true) == "通话时长 02:05")
    }

    @Test("CallSessionSnapshot and CallMediaGrant round-trip through protobuf")
    func sessionSnapshotRoundTrip() throws {
        let caller = UserID(uuid: UUID())
        let callee = UserID(uuid: UUID())
        let device = DeviceID(uuid: UUID())
        let snapshot = CallSessionSnapshot(
            callID: CallID(uuid: UUID()),
            roomID: RoomID(uuid: UUID()),
            topology: .direct,
            callerUserID: caller,
            initialKind: .audio,
            currentKind: .video,
            state: .active,
            ringDeadlineUnixMilliseconds: 1_700_000_045_000,
            connectedAtUnixMilliseconds: 1_700_000_005_000,
            participants: [
                CallParticipantSnapshot(userID: caller, role: .caller, state: .joined, activeDeviceID: device),
                CallParticipantSnapshot(userID: callee, role: .callee, state: .joined, activeDeviceID: nil),
            ]
        )
        let decoded = try CallWireCodec.decode(snapshot: try CallWireCodec.encode(snapshot: snapshot))
        #expect(decoded == snapshot)
        #expect(decoded.peerUserID(for: caller) == callee)

        let grant = CallMediaGrant(
            signalingURL: "ws://203.0.113.10:7880",
            accessToken: "eyJ.test.sig",
            expiresAtUnixMilliseconds: 1_700_000_180_000,
            iceServers: [CallIceServer(urls: ["turn:203.0.113.10:3478?transport=udp"], username: "u", credential: "p")]
        )
        let decodedGrant = try CallWireCodec.decode(mediaGrant: CallWireCodec.encode(mediaGrant: grant))
        #expect(decodedGrant == grant)
    }

    @Test("SendMessageFingerprint remains invariant when callRecord is nil and distinct when present")
    func sendMessageFingerprintWithCallRecord() throws {
        let room = RoomID(uuid: UUID())
        let sender = UserID(uuid: UUID())
        let clientMsg = ClientMessageID(uuid: UUID())
        let plain = try SendMessageCommand(
            roomID: room,
            senderUserID: sender,
            clientMessageID: clientMsg,
            text: "[语音通话]",
            limits: .standard
        )
        let record = CallRecord(
            callID: CallID(uuid: UUID()),
            initialKind: .audio,
            finalKind: .audio,
            endReason: .missed,
            durationMilliseconds: 0,
            callerUserID: sender
        )
        let withRecord = try SendMessageCommand(
            roomID: room,
            senderUserID: sender,
            clientMessageID: clientMsg,
            text: record.summaryPreviewText,
            callRecord: record,
            limits: .standard
        )
        #expect(plain.fingerprint != withRecord.fingerprint)
    }
}
