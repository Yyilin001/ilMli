import Foundation
import IMCore
import IMRealtimeProtocol
import SwiftProtobuf

let version = UInt8(IMProtocolVersion.current)
let limits = try FrameLimits(maximumPayloadBytes: 65536, acceptedVersions: [0, version])
func emit(_ envelope: IMEnvelope, bind: Bool = false) throws {
    let frame = try ProtobufFrameCodec.encode(envelope, frameVersion: UInt8(envelope.protocolVersion),
        compression: .zlib, bindRequestIDToHeader: bind)
    let wire = try FrameCodec.encode(frame, limits: limits)
    print(wire.base64EncodedString(), try envelope.serializedData().base64EncodedString())
}
if CommandLine.arguments.count > 1 {
    let input = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    for line in input.split(separator: "\n") {
        let parts = line.split(separator: " ")
        let frame = try FrameCodec.decodeExactlyOne(Data(base64Encoded: String(parts[0]))!, limits: limits)
        let decoded = try ProtobufFrameCodec.decode(frame, compression: .zlib)
        let expected = try IMEnvelope(serializedBytes: Data(base64Encoded: String(parts[1]))!)
        precondition(decoded == expected)
    }
    print("Swift verified", input.split(separator: "\n").count, "Kotlin frames")
    exit(0)
}
var hello = IMEnvelope()
hello.requestID = 1
hello.clientHello.supportedProtocolVersions = [IMProtocolVersion.current]
hello.clientHello.supportedCapabilityProfiles = ["base"]
hello.clientHello.deviceID = Data(0..<16)
hello.clientHello.supportedFrameCompressions = [.zlib]
hello.clientHello.supportsMessageSendOperations = true
try emit(hello)
var frame = IMEnvelope()
frame.protocolVersion = IMProtocolVersion.current
frame.requestID = UInt64.max
frame.heartbeat.clientTimeMs = 1735123456789
try emit(frame)
frame.requestID = 17
frame.groupEventPage.roomID = Data(16..<32)
frame.groupEventPage.nextRoomSequence = 2001
try emit(frame, bind: true)
frame.requestID = 18
frame.messageSendOperation.text = (0..<500).map { "message-\($0)" }.joined(separator: " ")
try emit(frame)
