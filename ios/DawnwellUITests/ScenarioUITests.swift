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
        XCTAssertFalse(app.staticTexts["Dawnwell Plus"].exists, "paywall came up together with the notification question")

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

    /// 1.3: someone who started before Dawnwell fills in the earlier days from the Today card.
    func testFillInEarlierDays() {
        let app = launch()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 15), "needs a fresh install")
        app.buttons["Get started"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Finish setup"].tap()
        allowAlerts(timeout: 10)
        if app.buttons["Not now"].waitForExistence(timeout: 15) { app.buttons["Not now"].tap() }
        allowAlerts()

        let open = app.buttons["past-days-today"]
        for _ in 0..<4 where !(open.exists && open.isHittable) { app.swipeUp() }
        XCTAssertTrue(open.waitForExistence(timeout: 5), "Today card missing")
        snap("past-1-today-card")
        open.tap()

        XCTAssertTrue(app.buttons["past-start-continue"].waitForExistence(timeout: 5))
        snap("past-2-start")
        app.buttons["past-start-continue"].tap()

        let field = app.textFields["past-dose-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("1.5 mg")
        app.buttons["past-dose-add"].tap()
        XCTAssertTrue(app.staticTexts["1.5 mg daily"].waitForExistence(timeout: 5), "dose line not added")
        snap("past-3-doses")
        app.buttons["past-every-day"].tap()

        XCTAssertTrue(app.buttons["past-taken"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["past-taken"].isSelected, "every day did not mark the first day")
        snap("past-4-day")
        app.buttons["past-skipped"].tap()
        XCTAssertTrue(app.buttons["past-skipped"].isSelected)
        let weight = app.textFields["past-weight"]
        weight.tap()
        weight.typeText("92.4")
        app.buttons["past-next"].tap()
        app.buttons.matching(NSPredicate(format: "label == 'Previous day'")).firstMatch.tap()
        XCTAssertEqual(weight.value as? String, "92.4", "weight not kept when moving between days")
        app.buttons["Constipation"].firstMatch.tap()
        snap("past-5-day-filled")
        app.buttons["past-done"].tap()

        XCTAssertFalse(app.buttons["past-days-today"].waitForExistence(timeout: 3), "card stays after filling in")
        app.tabBars.buttons.element(boundBy: 1).tap()
        let grid = app.staticTexts["Tap a day to fill it in."]
        for _ in 0..<8 where !(grid.exists && grid.isHittable) { app.swipeUp() }
        snap("past-6-progress")
    }

    /// The Today widget on the Home Screen logs the tablet: fresh install, onboarding, add the widget,
    /// tap "I took it" in the widget, and the app shows it as taken. SpringBoard is found by English labels,
    /// so run it with the simulator in English.
    func testWidgetLogsTheTablet() throws {
        var app = launch()
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 15), "needs a fresh install")
        app.buttons["Get started"].tap()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Finish setup"].waitForExistence(timeout: 5))
        app.buttons["Finish setup"].tap()
        allowAlerts(timeout: 10)
        if app.buttons["Not now"].waitForExistence(timeout: 15) { app.buttons["Not now"].tap() }
        XCTAssertTrue(tookButton(app).waitForExistence(timeout: 5), "tablet should not be logged yet")

        // Add the small Today widget.
        XCUIDevice.shared.press(.home)
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 1.6)
        let edit = sb.buttons["Edit"]
        if edit.waitForExistence(timeout: 5) { edit.tap() }
        let addWidget = sb.buttons["Add Widget"]
        XCTAssertTrue(addWidget.waitForExistence(timeout: 5), "no Add Widget\n" + sb.debugDescription)
        addWidget.tap()
        let search = sb.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Dawnwell")
        let result = sb.cells.matching(NSPredicate(format: "label CONTAINS 'Dawnwell'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5), "Dawnwell not in the widget gallery\n" + sb.debugDescription)
        result.tap()
        snap("6-widget-gallery")
        // The label has a leading symbol: " Add Widget".
        let add = sb.buttons.matching(NSPredicate(format: "label ENDSWITH 'Add Widget'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        if sb.buttons["Done"].waitForExistence(timeout: 3) { sb.buttons["Done"].tap() }
        sleep(3)
        snap("7-widget-pending")

        // Tap "I took it" inside the widget.
        let widgetButton = sb.buttons.matching(NSPredicate(format: "label CONTAINS 'I took it'")).firstMatch
        XCTAssertTrue(widgetButton.waitForExistence(timeout: 10), "widget button not found\n" + sb.debugDescription)
        widgetButton.tap()
        // The widget itself must change: its button goes away and the wait shows.
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: widgetButton)
        wait(for: [gone], timeout: 30)
        XCTAssertTrue(sb.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Empty-stomach wait'")).firstMatch
            .waitForExistence(timeout: 20), "widget did not switch to the wait")
        // The Live Activity banner covers the top for a few seconds; then look twice to see the timer move.
        sleep(6)
        snap("8-widget-waiting")
        sleep(3)
        snap("8b-widget-waiting")

        // The app agrees.
        app = launch()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Taken at'")).firstMatch
            .waitForExistence(timeout: 10), "the app does not show the tablet from the widget")
        snap("9-app-after-widget")
    }

    /// 1.2 screens on demo data with Plus: label rules, next dose step, Share Dawnwell, report since a day.
    func testNewScreensWithPlus() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-design", "-design-plus", "-design-screen", "medication",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.staticTexts["From the label"].waitForExistence(timeout: 10))
        let step = app.staticTexts["Next dose step"]
        for _ in 0..<8 where !(step.exists && step.isHittable) { app.swipeUp() }
        snap("10-medication-next-step")
        step.tap()
        XCTAssertTrue(app.textFields["New dose, e.g. 14 mg"].waitForExistence(timeout: 5))
        app.textFields["New dose, e.g. 14 mg"].tap()
        app.textFields["New dose, e.g. 14 mg"].typeText("14 mg")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Next dose step: 14 mg"].waitForExistence(timeout: 5))
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertTrue(app.staticTexts["Share Dawnwell"].exists)
        snap("11-medication-bottom")

        app.terminate()
        app.launchArguments = ["-demo", "-design", "-design-plus", "-design-tab", "2",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let since = app.buttons["Since…"]
        XCTAssertTrue(since.waitForExistence(timeout: 10))
        since.tap()
        XCTAssertTrue(app.staticTexts["Last 60 days"].waitForExistence(timeout: 5), "default custom period")
        snap("12-report-since")
    }

    /// 1.5 on demo data: a rough day on Today, the cost of the tablets, and "your usual" foods.
    func testScreensOf15() {
        let app = XCUIApplication()
        func open(_ args: [String]) {
            app.terminate()
            app.launchArguments = ["-demo", "-design"] + args + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
        }
        func scrollTo(_ e: XCUIElement) {
            for _ in 0..<12 where !(e.exists && e.isHittable) { app.swipeUp() }
        }

        // A rough day: marked from the symptoms card, targets go, the way back is one tap.
        open([])
        allowAlerts(timeout: 4)
        // The choice is kept on the phone, so a run that stopped half way may have left it on.
        if app.buttons["rough-off"].waitForExistence(timeout: 3) { app.buttons["rough-off"].tap() }
        let nausea = app.buttons["Nausea"].firstMatch
        scrollTo(nausea)
        nausea.tap()
        let mark = app.buttons["rough-mark"]
        scrollTo(mark)
        XCTAssertTrue(mark.exists, "no way to mark a rough day after a symptom")
        mark.tap()
        XCTAssertTrue(app.staticTexts["A rough day"].waitForExistence(timeout: 5), "rough day card missing")
        XCTAssertTrue(app.staticTexts["Any protein counts today."].exists, "protein card still asks for the target")
        XCTAssertFalse(app.staticTexts["Fiber"].exists, "fibre target is still on Today")
        for _ in 0..<8 { app.swipeDown() }
        snap("18-today-rough-day")
        let off = app.buttons["rough-off"]
        scrollTo(off)
        off.tap()
        XCTAssertFalse(app.staticTexts["A rough day"].waitForExistence(timeout: 2), "card stays after going back to normal")

        // The cost of the tablets.
        open(["-design-screen", "medication"])
        let row = app.buttons["cost-row"]
        scrollTo(row)
        XCTAssertTrue(row.exists, "cost row missing")
        row.tap()
        let price = app.textFields["cost-price"]
        XCTAssertTrue(price.waitForExistence(timeout: 5))
        // The two numbers are kept on the phone, so an earlier run may have left them.
        if app.buttons["Clear"].waitForExistence(timeout: 1) { app.buttons["Clear"].tap() }
        price.tap()
        price.typeText("60")
        let tablets = app.textFields["cost-tablets"]
        tablets.tap()
        tablets.typeText("30")
        XCTAssertTrue(app.staticTexts["One tablet"].waitForExistence(timeout: 5), "no summary after both numbers")
        XCTAssertTrue(app.staticTexts["$2.00"].exists, "price of one tablet")
        snap("19-cost")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["missing-row"].exists || { scrollTo(app.buttons["missing-row"]); return app.buttons["missing-row"].exists }(), "What is missing? row")

        // Movement next to protein, on the Progress tab with Plus.
        open(["-design-plus", "-design-tab", "1"])
        let protein = app.staticTexts["Protein a day"]
        scrollTo(protein)
        XCTAssertTrue(app.staticTexts["Movement"].exists, "movement card missing on Progress")
        XCTAssertTrue(app.staticTexts["Strength training"].exists)
        XCTAssertTrue(protein.exists)
        snap("21-progress-movement")

        // Your usual: the same meal twice, then it is offered in one tap.
        open([])
        for _ in 0..<2 {
            let add = app.buttons["Add a meal"]
            scrollTo(add)
            add.tap()
            let text = app.textFields["food-text"]
            XCTAssertTrue(text.waitForExistence(timeout: 5))
            text.tap()
            text.typeText("Oat bowl")
            app.buttons["Add"].tap()
            XCTAssertTrue(app.staticTexts["Oat bowl"].waitForExistence(timeout: 5))
        }
        let add = app.buttons["Add a meal"]
        scrollTo(add)
        add.tap()
        XCTAssertTrue(app.staticTexts["Your usual"].waitForExistence(timeout: 5), "usual foods not offered after two logs")
        XCTAssertTrue(app.buttons["usual-food"].firstMatch.exists)
        snap("20-your-usual")
    }

    /// 1.3 screens on demo data with Plus: bowel movements, symptom tips, weight pace, body, own reminders, Health.
    func testScreensOf13() {
        let app = XCUIApplication()
        func open(_ args: [String]) {
            app.terminate()
            app.launchArguments = ["-demo", "-design", "-design-plus"] + args + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            app.launch()
        }
        func scrollTo(_ e: XCUIElement) {
            for _ in 0..<12 where !(e.exists && e.isHittable) { app.swipeUp() }
        }

        open([])
        let bowel = app.buttons["bowel-plus"]
        scrollTo(bowel)
        XCTAssertTrue(bowel.exists, "bowel card on Today")
        bowel.tap()
        snap("13-today-bowel")

        open(["-design-screen", "symptom"])
        let tips = app.staticTexts["What often helps"]
        scrollTo(tips)
        XCTAssertTrue(tips.exists)
        snap("14-symptom-tips")

        open(["-design-tab", "1"])
        let pace = app.staticTexts["per week, last 4 weeks"]
        scrollTo(pace)
        XCTAssertTrue(pace.exists, "weight pace for Plus")
        snap("15-progress-trend")
        let add = app.buttons["body-add"]
        scrollTo(add)
        add.tap()
        let waist = app.textFields["measure-waist"]
        XCTAssertTrue(waist.waitForExistence(timeout: 5))
        waist.tap()
        waist.typeText("96")
        snap("16-measurements")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Waist"].waitForExistence(timeout: 5))
        snap("17-progress-body")

        open(["-design-screen", "medication"])
        let reminders = app.buttons["custom-reminders"]
        scrollTo(reminders)
        reminders.tap()
        let water = app.buttons["reminder-add-water"]
        XCTAssertTrue(water.waitForExistence(timeout: 5))
        water.tap()
        allowAlerts()
        snap("18-own-reminders")

        open(["-design-screen", "data"])
        let health = app.switches["health-write"]
        scrollTo(health)
        XCTAssertTrue(health.exists)
        snap("19-data-health")
    }
}
