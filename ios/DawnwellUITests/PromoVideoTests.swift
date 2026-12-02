import XCTest

/// Drives the demo app at a calm pace while the simulator records the screen, for short promo videos.
/// Runs only with PROMO set (TEST_RUNNER_PROMO=1 from xcodebuild); start `simctl io recordVideo` first.
/// Nothing here asserts much: the recording is the output.
final class PromoVideoTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment

    override func setUpWithError() throws {
        try XCTSkipUnless(env["PROMO"] == "1", "Promo recordings run on demand only")
        continueAfterFailure = true
    }

    /// Clip 1, "the wait": the morning tablet card, one tap, the timer and breakfast time.
    func testClipWait() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-design", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        // The demo logs today's tablet 12 minutes ago; start from before the tap instead.
        let undo = app.buttons["Logged by mistake? Undo"]
        if undo.waitForExistence(timeout: 5) { undo.tap() }
        let took = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'I took it'")).firstMatch
        XCTAssertTrue(took.waitForExistence(timeout: 5))
        sleep(4)
        took.tap()
        sleep(7)
        app.swipeUp(velocity: .slow)
        sleep(3)
        app.swipeDown(velocity: .slow)
        sleep(3)
    }
}
