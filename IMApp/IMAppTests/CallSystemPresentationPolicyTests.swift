import Foundation
import IMCore
import os
import Testing
#if os(iOS)
import UIKit
#endif
@testable import IMApp

struct CallSystemPresentationPolicyTests {
    @Test func suppressesSystemCallUIWhenForegroundActiveWithoutVoIPPush() {
        #expect(!CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: true,
            isVoIPPush: false
        ))
    }

    @Test func presentsSystemCallUIWhenBackgroundOrInactive() {
        #expect(CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: false,
            isVoIPPush: false
        ))
    }

    @Test func alwaysPresentsSystemCallUIForVoIPPush() {
        #expect(CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: false,
            isVoIPPush: true
        ))
        #expect(CallSystemPresentationPolicy.shouldPresentSystemCallUI(
            isAppForegroundActive: true,
            isVoIPPush: true
        ))
    }

    #if os(iOS)
    @MainActor
    private final class SpyCallSystemPresenterDelegate: CallSystemPresenterDelegate {
        var audioActivationCount = 0
        var audioDeactivationCount = 0
        private var activationWaiters: [CheckedContinuation<Void, Never>] = []

        func waitForActivation(expectedCount: Int) async {
            let deadline = ContinuousClock.now + .seconds(2)
            while audioActivationCount < expectedCount && ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(10))
            }
        }

        func systemPresenterDidReceiveVoIPToken(_ hexToken: String) {}
        func systemPresenterDidReceiveIncomingPush(_ payload: SystemIncomingCallPayload) {}
        func systemPresenterDidAnswerCall(_ callID: CallID) {}
        func systemPresenterDidEndCall(_ callID: CallID) {}
        func systemPresenterDidSetMuted(_ muted: Bool, for callID: CallID) {}
        func systemPresenterDidActivateAudioSession() {
            audioActivationCount += 1
            let waiters = activationWaiters
            activationWaiters.removeAll()
            waiters.forEach { $0.resume() }
        }
        func systemPresenterDidDeactivateAudioSession() {
            audioDeactivationCount += 1
        }
    }

    @Test @MainActor func foregroundCallKitPresenterUsesDirectAudioForOutgoingAndIncomingCalls() async throws {
        guard UIApplication.shared.applicationState == .active else { return }

        let presenter = CallKitSystemPresenter()
        let spy = SpyCallSystemPresenterDelegate()
        presenter.delegate = spy

        // 前台外呼：跳过 CallKit 系统呼叫栏，异步在后台队列激活应用内音频会话，挂断时正确释放。
        let outgoingID = CallID(uuid: UUID())
        presenter.reportOutgoingCallStarted(callID: outgoingID, peerName: "测试好友", hasVideo: false)
        await spy.waitForActivation(expectedCount: 1)
        #expect(spy.audioActivationCount == 1)
        presenter.reportCallEnded(callID: outgoingID, reason: .completed)
        #expect(spy.audioDeactivationCount == 1)

        // 前台来电：跳过 CallKit 系统呼叫栏；用户点击应用内接听时 requestAnswerCall 返回 false 并直接激活音频会话。
        let incomingID = CallID(uuid: UUID())
        let payload = SystemIncomingCallPayload(
            callID: incomingID,
            roomID: RoomID(uuid: UUID()),
            callerUserID: UserID(uuid: UUID()),
            callerDisplayName: "测试来电",
            kind: .video,
            ringDeadlineUnixMilliseconds: Int64(Date().addingTimeInterval(45).timeIntervalSince1970 * 1_000)
        )
        let completionCalled = OSAllocatedUnfairLock(initialState: false)
        presenter.reportIncomingCall(payload) {
            completionCalled.withLock { $0 = true }
        }
        #expect(completionCalled.withLock { $0 })
        #expect(spy.audioActivationCount == 1)

        let delegatedToCallKit = presenter.requestAnswerCall(callID: incomingID)
        #expect(!delegatedToCallKit)
        await spy.waitForActivation(expectedCount: 2)
        #expect(spy.audioActivationCount == 2)

        presenter.reportCallEnded(callID: incomingID, reason: .completed)
        #expect(spy.audioDeactivationCount == 2)
    }
    #endif
}
