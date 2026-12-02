import XCTest

/// Walks the real app (no demo data, real store, StoreKit test config) through the 1.2 scenarios.
/// Needs a fresh install, so it runs only on demand:
///   xcrun simctl uninstall <udid> com.dawnwell.app
///   TEST_RUNNER_SCENARIOS=1 xcodebuild test -scheme Screenshots -only-testing:DawnwellUITests/ScenarioUITests …
final class ScenarioUITests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SCENARIOS"] == "1", "Scenario run only (fresh install needed)")
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    /// The notification and Health permission alerts belong to SpringBoard. Found by position, not text,
    /// so it works whatever language the simulator is in: the last button allows.
    private func allowAlerts(timeout: TimeInterval = 3) {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.waitForExistence(timeout: timeout) else { return }
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
    }

    /// "I took it" in the morning, "Yes, I took it" once the dose time has passed.
    private func tookButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ENDSWITH 'I took it'")).firstMatch
    }

    private func snap(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testFirstDayScenarios() {
        // 1. Onboarding.
        var app = launch()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 15), "onboarding did not open")
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Finish setup"].waitForExistence(timeout: 5))
        app.buttons["Finish setup"].tap()

        // 2. The notification question comes first, alone; the soft paywall waits for the answer.
        allowAlerts(timeout: 10)
        XCTAssertFalse(app.buttons["Not now"].exists, "paywall came up together with the notification question")

        // 3. Soft paywall right after onboarding, with the free week.
        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 15), "soft paywall did not come up after onboarding")
        XCTAssertTrue(app.staticTexts["Dawnwell Plus"].exists)
        XCTAssertTrue(app.staticTexts["1 week free"].waitForExistence(timeout: 10), "free week not offered")
        snap("1-soft-paywall")
        notNow.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        allowAlerts()

        // 4. "I took it" on Today.
        let took = tookButton(app)
        XCTAssertTrue(took.waitForExistence(timeout: 5))
        took.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Taken at'")).firstMatch
            .waitForExistence(timeout: 5), "tablet not logged")
        XCTAssertFalse(tookButton(app).exists)
        snap("2-taken")

        // 5. Same day, opened again: the paywall does not come back, the tablet stays logged.
        app.terminate()
        app = launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["Not now"].waitForExistence(timeout: 5), "soft paywall shown twice on day 1")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Taken at'")).firstMatch.exists)

        // 6. Settings: "Rate Dawnwell" is there.
        app.buttons["medication"].tap()
        let rate = app.staticTexts["Rate Dawnwell"]
        for _ in 0..<6 where !rate.isHittable { app.swipeUp() }
        XCTAssertTrue(rate.exists, "Rate Dawnwell row missing")
        snap("3-rate-row")
        app.navigationBars.buttons.firstMatch.tap()

        // 7. Report: share the summary, then the PDF paywall and back.
        app.tabBars.buttons.element(boundBy: 2).tap()
        let share = app.buttons["Share summary"]
        for _ in 0..<6 where !share.isHittable { app.swipeUp() }
        share.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "share sheet did not open")
        snap("4-share")
        // The share sheet has no stable close button across iOS versions: start the app again instead,
        // which also checks that everything survives a relaunch.
        app.terminate()
        app = launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 15))
        app.tabBars.buttons.element(boundBy: 2).tap()

        let pdf = app.buttons["plus-pdf"]
        for _ in 0..<6 where !(pdf.exists && pdf.isHittable) { app.swipeUp() }
        XCTAssertTrue(pdf.waitForExistence(timeout: 5))
        pdf.tap()
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 10), "paywall from the report did not open")
        app.buttons["Not now"].tap()

        // 8. Today again: everything still in place, no rating sheet on day 1.
        app.tabBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Taken at'")).firstMatch.waitForExistence(timeout: 5))
        snap("5-today")
    }
}
