import Foundation
import IMClientKit
import IMCore
import Testing
@testable import IMApp

struct IMQRCodeTests {
    @Test("个人好友二维码深链接生成与解析支持 add-friend / user 及大小写归一化")
    func addFriendPayloadRoundTrip() throws {
        let url = try #require(IMQRCodePayload.addFriendURL(handle: "@Alice_01"))
        #expect(url.absoluteString == "iim://add-friend?handle=alice_01")
        #expect(IMQRCodePayload.parse(url: url) == .addFriend(handle: "alice_01"))
        #expect(IMQRCodePayload.parse("iim://user?handle=@Bob_99") == .addFriend(handle: "bob_99"))
        #expect(IMQRCodePayload.parse("iim://user/charlie") == .addFriend(handle: "charlie"))
    }

    @MainActor
    @Test("群邀请链接与原始令牌均可准确识别为 groupInvite")
    func groupInvitePayloadParsing() throws {
        let secret = try GroupInviteSecret("0123456789abcdef0123456789abcdef0123456789a")
        let url = GroupInvitationStore.inviteURL(for: secret)
        #expect(IMQRCodePayload.parse(url: url) == .groupInvite(rawValue: url.absoluteString))
        #expect(IMQRCodePayload.parse(secret.rawValue) == .groupInvite(rawValue: secret.rawValue))
    }

    @Test("无效或无关内容不会误判为合法二维码载荷")
    func invalidPayloadsRejected() {
        #expect(IMQRCodePayload.parse("") == nil)
        #expect(IMQRCodePayload.parse("https://example.com") == nil)
        #expect(IMQRCodePayload.parse("iim://add-friend?handle=") == nil)
        #expect(IMQRCodePayload.parse("iim://group-invite?token=short") == nil)
        #expect(IMQRCodePayload.parse("random-text") == nil)
    }

    @Test("生成的个人名片二维码图片可被 Vision 本地准确解码还原")
    func qrCodeGenerationAndVisionDetectionRoundTrip() async throws {
        let url = try #require(IMQRCodePayload.addFriendURL(handle: "@alice_qr"))
        let image = try #require(IMQRCodeGenerator.generateImage(for: url.absoluteString, scale: 12))
        let pngData = try #require(image.pngDataCompat())
        let detected = await IMQRCodeImageDetector.detectFirstQRCode(in: pngData)
        #expect(detected == url.absoluteString)
        #expect(detected.flatMap(IMQRCodePayload.parse) == .addFriend(handle: "alice_qr"))
    }
}
