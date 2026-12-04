import StoreKit
import SwiftData
import XCTest
@testable import Dawnwell

/// Foundayo is taken with or without food, so a zero wait has to work everywhere the wait shows up.
@MainActor
final class ZeroWaitTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        DateComponents(calendar: cal, year: 2026, month: 11, day: day, hour: hour, minute: minute).date!
    }

    func testDefaultWaitFollowsTheMedication() {
        XCTAssertEqual(Medication.oralSemaglutide.defaultWaitMinutes, 30)
        XCTAssertEqual(Medication.orforglipron.defaultWaitMinutes, 0)
        XCTAssertEqual(Medication.other.defaultWaitMinutes, 30)
    }

    func testBrandNamesAreShown() {
        XCTAssertTrue(Medication.oralSemaglutide.label.contains("Wegovy"))
        XCTAssertTrue(Medication.oralSemaglutide.label.contains("Rybelsus"))
        XCTAssertTrue(Medication.orforglipron.label.contains("Foundayo"))
    }

    func testZeroWaitIsClearRightAfterTaking() {
        let taken = date(20, 7)
        XCTAssertEqual(TabletState.of(takenAt: taken, skipped: false, waitMinutes: 0, doseHour: 7, doseMinute: 0,
                                      now: taken, calendar: cal), .clear)
    }

    func testZeroWaitRemindersSayNothingAboutWaiting() {
        let i = ReminderPlan.Input(remindTablet: true, remindWaitOver: true, remindProtein: false, remindRefill: false,
                                   doseHour: 7, doseMinute: 30, waitMinutes: 0, proteinTarget: 100, tabletsLeft: nil,
                                   loggedDays: [], takenAtToday: date(18, 6), proteinToday: 0)
        let items = ReminderPlan.make(i, now: date(18, 6), calendar: cal).items
        XCTAssertFalse(items.contains { $0.kind == .waitOver })
        let tablet = items.filter { $0.kind == .tablet }
        XCTAssertFalse(tablet.isEmpty)
        XCTAssertTrue(tablet.allSatisfy { !$0.body.contains("wait") })
    }

    func testSwitchingMedicationResetsTheWaitButSavingTheSameOneKeepsIt() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let repo = Repository(context: container.mainContext)
        let p = repo.profile()
        p.medication = .oralSemaglutide
        p.waitMinutes = 45
        repo.updateTablet(medication: .oralSemaglutide, doseLabel: "14 mg")
        XCTAssertEqual(p.waitMinutes, 45)
        repo.updateTablet(medication: .orforglipron, doseLabel: "6 mg")
        XCTAssertEqual(p.waitMinutes, 0)
    }
}

final class ReviewPromptTests: XCTestCase {
    private func reason(streak: Int = 0, shared: Bool = false, last: String? = nil, worst: Int = 0,
                        closed: Date? = nil, now: Date = Date(timeIntervalSince1970: 1_000_000)) -> ReviewPrompt.Reason? {
        ReviewPrompt.reason(streak: streak, reportShared: shared, lastAskedVersion: last, currentVersion: "1.2.0",
                            worstSymptomToday: worst, paywallClosedAt: closed, now: now)
    }

    func testAsksAfterAWeekOncePerVersion() {
        XCTAssertNil(reason(streak: 6))
        XCTAssertEqual(reason(streak: 7), .streak)
        XCTAssertEqual(reason(streak: 30, last: "1.1.0"), .streak)
        XCTAssertNil(reason(streak: 30, last: "1.2.0"))
    }

    func testAsksAfterASharedReport() {
        XCTAssertEqual(reason(shared: true), .reportShared)
        XCTAssertNil(reason(shared: true, last: "1.2.0"))
    }

    func testNeverOnAStrongSymptomDay() {
        XCTAssertEqual(reason(streak: 7, worst: 3), .streak)
        XCTAssertNil(reason(streak: 7, worst: 4))
        XCTAssertNil(reason(shared: true, worst: 5))
    }

    func testNotRightAfterThePaywall() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(reason(streak: 7, closed: now.addingTimeInterval(-60), now: now))
        XCTAssertEqual(reason(streak: 7, closed: now.addingTimeInterval(-11 * 60), now: now), .streak)
    }

    func testWriteReviewLinkPointsAtTheApp() {
        XCTAssertEqual(ReviewPrompt.writeReviewURL.absoluteString, "https://apps.apple.com/app/id6836491975?action=write-review")
    }
}

@MainActor
final class AnalyticsTests: XCTestCase {
    func testNeverSendsFromTests() {
        XCTAssertFalse(Analytics.isAvailable)
    }

    func testOptOutIsRemembered() {
        let d = UserDefaults(suiteName: "AnalyticsTests")!
        d.removePersistentDomain(forName: "AnalyticsTests")
        XCTAssertTrue(Analytics.isUserEnabled(d))
        d.set(true, forKey: Analytics.optOutKey)
        XCTAssertFalse(Analytics.isUserEnabled(d))
    }

    /// Firebase allows letters, digits and _, up to 40 characters, starting with a letter.
    func testEventNamesAreValidFirebaseNames() {
        for e in Analytics.Event.allCases {
            XCTAssertNotNil(e.rawValue.range(of: "^[a-z][a-z0-9_]{0,39}$", options: .regularExpression), e.rawValue)
        }
    }

    func testTabScreenNames() {
        XCTAssertEqual((0..<4).map { Analytics.screenName(tab: $0) }, ["today", "progress", "report", "learn"])
        XCTAssertEqual(Analytics.screenName(tab: 9), "other")
    }

    /// 1.2 adds these; DevDash and GA4 reports read them by name.
    func testNewEventNames() {
        let names = Set(Analytics.Event.allCases.map(\.rawValue))
        for n in ["onboarding_step", "entry_added", "paywall_dismissed", "trial_started", "screen_view", "review_prompted",
                  "feature_used", "tablet_skipped", "past_days_opened", "past_days_step", "past_days_all_taken", "past_days_finished"] {
            XCTAssertTrue(names.contains(n), n)
        }
    }

    func testFeedbackEventName() {
        XCTAssertEqual(Analytics.Event.feedbackSent.rawValue, "feedback_sent")
    }

    func testBuildType() {
        XCTAssertEqual(Analytics.buildType(debugOrSimulator: true, environment: .production), .debug)
        XCTAssertEqual(Analytics.buildType(debugOrSimulator: false, environment: .sandbox), .testflight)
        XCTAssertEqual(Analytics.buildType(debugOrSimulator: false, environment: .xcode), .testflight)
        XCTAssertEqual(Analytics.buildType(debugOrSimulator: false, environment: .production), .appstore)
        XCTAssertEqual(Analytics.buildType(debugOrSimulator: false, environment: nil), .appstore)
    }

    func testPurchaseValue() {
        XCTAssertEqual(Analytics.purchaseValue(price: Decimal(string: "4.99")!, trial: false), 4.99, accuracy: 0.0001)
        XCTAssertEqual(Analytics.purchaseValue(price: Decimal(string: "4.99")!, trial: true), 0)
    }

    /// Signal names are about steps in the app, never about what the user logged.
    func testEventNamesCarryNoHealthWords() {
        let banned = ["dose", "weight", "symptom", "food", "protein", "medication", "nausea", "mg"]
        for e in Analytics.Event.allCases {
            let name = e.rawValue.lowercased()
            XCTAssertFalse(banned.contains { name.contains($0) }, e.rawValue)
        }
    }
}
