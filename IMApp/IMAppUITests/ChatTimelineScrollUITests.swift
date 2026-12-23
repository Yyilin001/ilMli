import XCTest

final class ChatTimelineScrollUITests: XCTestCase {
    @MainActor
    func testRealTouchAutoScrollScrolledUpGuardAndEagerHistoryPreload() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["ui-testing-signed-out", "ui-testing-chat-timeline-scroll"]
        app.launch()

        let incomingButton = app.buttons["im.scrolltest.incoming"]
        let status = app.staticTexts["im.scrolltest.status"]
        XCTAssertTrue(incomingButton.waitForExistence(timeout: 8))
        XCTAssertTrue(status.waitForExistence(timeout: 8))

        // 1. Initial load: bottom row #240 is visible above composer
        let row240 = app.descendants(matching: .any)["im.scrolltest.row.240"]
        XCTAssertTrue(row240.waitForExistence(timeout: 5))
        let composerTopY = incomingButton.frame.minY - 12
        XCTAssertLessThanOrEqual(row240.frame.maxY, composerTopY + 6, "Initial tail row #240 must sit above composer (rowMaxY=\(row240.frame.maxY), composerTopY=\(composerTopY))")

        // 2. At bottom: incoming sliding-window message #241 auto-scrolls completely above composer
        incomingButton.tap()
        let row241 = app.descendants(matching: .any)["im.scrolltest.row.241"]
        XCTAssertTrue(row241.waitForExistence(timeout: 4))
        Thread.sleep(forTimeInterval: 0.45)
        XCTAssertLessThanOrEqual(row241.frame.maxY, composerTopY + 6, "Incoming row #241 at bottom must auto-scroll above composer (rowMaxY=\(row241.frame.maxY), composerTopY=\(composerTopY))")

        // 3. Real gentle finger scroll UP (~180pt): incoming message #242 MUST NOT jump to bottom
        let topMid = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let lowerMid = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.60))
        topMid.press(forDuration: 0.05, thenDragTo: lowerMid, withVelocity: .slow, thenHoldForDuration: 0.1)
        Thread.sleep(forTimeInterval: 0.35)
        let statusBeforeIncoming = status.label

        incomingButton.tap()
        Thread.sleep(forTimeInterval: 0.5)
        let row242 = app.descendants(matching: .any)["im.scrolltest.row.242"]
        let jumpedToBottom = row242.exists && row242.frame.maxY > 0 && row242.frame.minY >= 0 && row242.frame.maxY <= composerTopY + 12
        XCTAssertFalse(jumpedToBottom, "Scrolled up slightly must NOT jump to bottom on incoming #242 (statusBefore=\(statusBeforeIncoming), statusAfter=\(status.label))")

        // 4. Real fast finger flicks UP: MUST eagerly preload older page (l >= 1) BEFORE hitting top wall,
        //    and MUST NOT violently jump all the way to the very top (#141..#155) right after preload!
        let flickStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        let flickEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        var sawEagerLoad = false
        var previousVisibleSeq = 240
        for flickIndex in 1...15 {
            let labelBefore = status.label
            if let range = labelBefore.range(of: "v=msg-"),
               let seq = Int(labelBefore[range.upperBound...]) {
                previousVisibleSeq = seq
            }
            flickStart.press(forDuration: 0.02, thenDragTo: flickEnd, withVelocity: XCUIGestureVelocity(2800), thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 0.55)
            let label = status.label
            if label.contains("l=1") || label.contains("l=2") {
                sawEagerLoad = true
                // Verify we did NOT teleport to the top of the newly prepended page (msg-141) on the preload flick!
                let row141 = app.descendants(matching: .any)["im.scrolltest.row.141"]
                if label.contains("l=1") {
                    XCTAssertFalse(
                        row141.exists && row141.isHittable,
                        "Eager preload on flick #\(flickIndex) jumped all the way to row 141! before=\(labelBefore), after=\(label)"
                    )
                    if let range = label.range(of: "v=msg-"),
                       let newSeq = Int(label[range.upperBound...]) {
                        XCTAssertLessThan(
                            previousVisibleSeq - newSeq,
                            42,
                            "Eager preload jumped too far in one flick! before=\(previousVisibleSeq) after=\(newSeq) (\(label))"
                        )
                    }
                }
                break
            }
        }
        XCTAssertTrue(sawEagerLoad, "Fast upward flicks must eagerly preload older history (status=\(status.label))")

        // 5. While scrolled up in loaded history, incoming message #243 MUST NOT jump to bottom
        let statusInHistory = status.label
        incomingButton.tap()
        Thread.sleep(forTimeInterval: 0.5)
        let row243 = app.descendants(matching: .any)["im.scrolltest.row.243"]
        XCTAssertFalse(row243.exists && row243.isHittable, "Incoming #243 while reading loaded history must NOT jump to bottom (before=\(statusInHistory), after=\(status.label))")
    }
}
