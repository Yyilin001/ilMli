import Foundation
import Testing
@testable import IMCore

struct MessageSendFrameLimitsTests {
    @Test func sendOperationCanUseBoundedLargeFrameWhileOrdinaryFrameStaysSmall() throws {
        let limits = try FrameLimits(maximumPayloadBytes: 64, maximumMessageSendPayloadBytes: 1_024, acceptedVersions: [1])
        let send = Frame(version: 1, command: .messageSendOperation, requestID: 1, payload: Data(repeating: 7, count: 512))
        let encoded = try FrameCodec.encode(send, limits: limits)
        #expect(try FrameCodec.decodeExactlyOne(encoded, limits: limits) == send)
        let ordinary = Frame(version: 1, command: .syncPull, requestID: 2, payload: Data(repeating: 7, count: 512))
        #expect(throws: FrameCodecError.payloadTooLarge(512)) { _ = try FrameCodec.encode(ordinary, limits: limits) }
        var decoder = FrameDecoder(limits: limits)
        var ordinaryHeader = encoded
        ordinaryHeader[4] = 0
        ordinaryHeader[5] = 30
        #expect(throws: FrameCodecError.declaredPayloadTooLarge(512)) { _ = try decoder.append(Data(ordinaryHeader.prefix(Frame.headerLength))) }
    }

    @Test func unsupportedVersionIsRejected() throws {
        let limits = try FrameLimits(maximumPayloadBytes: 64, acceptedVersions: [0, 1])
        let bootstrapSend = Frame(version: 0, command: .messageSendOperationRecover, requestID: 1, payload: Data())
        #expect(throws: FrameCodecError.unsupportedVersion(0)) { _ = try FrameCodec.encode(bootstrapSend, limits: limits) }
        let unaccepted = Frame(version: 2, command: .messageSendOperationRecover, requestID: 1, payload: Data())
        #expect(throws: FrameCodecError.unsupportedVersion(2)) { _ = try FrameCodec.encode(unaccepted, limits: limits) }
        let valid = try FrameCodec.encode(.init(version: 1, command: .messageSendOperationRecover, requestID: 1, payload: Data()), limits: limits)
        var badHeader = valid
        badHeader[2] = 2
        var decoder = FrameDecoder(limits: limits)
        #expect(throws: FrameCodecError.unsupportedVersion(2)) { _ = try decoder.append(Data(badHeader.prefix(Frame.headerLength))) }
    }

    @Test func existingLargeOrdinaryLimitInitializerRemainsValid() throws {
        let limits = try FrameLimits(maximumPayloadBytes: 2_000_000, acceptedVersions: [1])
        #expect(limits.maximumPayloadBytes == 2_000_000)
    }
}
