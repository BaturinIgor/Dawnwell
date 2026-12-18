import PDFKit
import UIKit
import XCTest
@testable import Dawnwell

final class PlusTests: XCTestCase {
    func testYearlySaving() {
        XCTAssertEqual(Plus.yearlySaving(monthly: 4.99, yearly: 29.99), 49)
        XCTAssertEqual(Plus.yearlySaving(monthly: 4.99, yearly: 59.88), 0)
        XCTAssertEqual(Plus.yearlySaving(monthly: 0, yearly: 10), 0)
    }

    func testFreeWeekOnlyPromisedToEligibleUsers() {
        XCTAssertEqual(Plus.buyTitle(hasFreeTrial: true, eligibleForTrial: true, price: "$29.99"), "Start free week, then $29.99")
        XCTAssertEqual(Plus.buyTitle(hasFreeTrial: true, eligibleForTrial: false, price: "$29.99"), "Subscribe for $29.99")
        XCTAssertEqual(Plus.buyTitle(hasFreeTrial: false, eligibleForTrial: true, price: "$4.99"), "Subscribe for $4.99")
    }

    // MARK: Soft offer

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func day(_ n: Int, hour: Int = 9) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: n, hour: hour))!
    }

    private func due(_ now: Date, isPlus: Bool = false, trial: Bool = true, shown: Set<String> = []) -> Plus.Source? {
        Plus.SoftOffer.due(startedOn: day(1, hour: 22), now: now, isPlus: isPlus, trialEligible: trial, shown: shown, calendar: utc)
    }

    func testSoftOfferRightAfterOnboarding() {
        XCTAssertEqual(due(day(1, hour: 23)), .afterOnboarding)
        XCTAssertNil(due(day(1, hour: 23), shown: ["after_onboarding"]))
    }

    func testSoftOfferOnceOnDaysThreeToFive() {
        XCTAssertNil(due(day(2)), "day 2 is too early")
        XCTAssertEqual(due(day(3)), .earlyDays)
        XCTAssertEqual(due(day(5, hour: 23)), .earlyDays)
        XCTAssertNil(due(day(4), shown: ["early_days"]))
        XCTAssertNil(due(day(6)), "missed the window, not offered later")
    }

    func testSoftOfferNeverForPlusOrWithoutFreeWeek() {
        XCTAssertNil(due(day(1, hour: 23), isPlus: true))
        XCTAssertNil(due(day(3), trial: false))
    }

    func testSoftOfferShownRoundTrip() {
        let set: Set<String> = ["early_days", "after_onboarding"]
        XCTAssertEqual(Plus.SoftOffer.encode(set), "after_onboarding,early_days")
        XCTAssertEqual(Plus.SoftOffer.decode(Plus.SoftOffer.encode(set)), set)
        XCTAssertEqual(Plus.SoftOffer.decode(""), [])
    }

    func testBothPlansShareOneSubscriptionGroup() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("StoreKit/Dawnwell.storekit")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("Store config not reachable from the simulator") }
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let groups = try XCTUnwrap(json["subscriptionGroups"] as? [[String: Any]])
        // One group means one free week per Apple ID, not one per plan.
        XCTAssertEqual(groups.count, 1)
        let ids = (groups.first?["subscriptions"] as? [[String: Any]])?.compactMap { $0["productID"] as? String } ?? []
        XCTAssertEqual(Set(ids), Set(Plus.subscriptionIDs))
    }

    func testLifetimeIsANonConsumableOutsideTheGroup() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("StoreKit/Dawnwell.storekit")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("Store config not reachable from the simulator") }
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let products = try XCTUnwrap(json["products"] as? [[String: Any]])
        let lifetime = try XCTUnwrap(products.first { $0["productID"] as? String == Plus.lifetimeID })
        XCTAssertEqual(lifetime["type"] as? String, "NonConsumable")
        XCTAssertEqual(lifetime["displayPrice"] as? String, "59.99")
        XCTAssertFalse(Plus.subscriptionIDs.contains(Plus.lifetimeID))
        XCTAssertTrue(Plus.productIDs.contains(Plus.lifetimeID))
    }

    func testLifetimeButtonNeverPromisesATrial() {
        XCTAssertEqual(Plus.buyTitle(plan: .lifetime, hasFreeTrial: true, eligibleForTrial: true, price: "$59.99"), "Buy once for $59.99")
        XCTAssertEqual(Plus.Plan.allCases.map(\.productID), [Plus.yearlyID, Plus.monthlyID, Plus.lifetimeID])
    }

    func testPaywallLinksAreTheOnesAppStoreReviewChecks() {
        XCTAssertEqual(Plus.termsOfUse.host, "www.apple.com")
        XCTAssertEqual(Support.privacyPolicy.host, "baturinigor.github.io")
    }

    func testPerMonth() {
        XCTAssertEqual(Plus.perMonth(yearly: 29.99), Decimal(string: "2.5"))
    }

    func testProductIDsMatchStoreConfig() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("StoreKit/Dawnwell.storekit")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { throw XCTSkip("Store config not reachable from the simulator") }
        for id in Plus.productIDs { XCTAssertTrue(text.contains("\"\(id)\""), id) }
    }
}

final class ReportPDFTests: XCTestCase {
    func testRendersReadablePDF() throws {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        let today = DateComponents(calendar: c, year: 2026, month: 11, day: 18, hour: 12).date!
        let summary = VisitSummary.make(from: sampleSnapshot(), today: today, calendar: c)
        let data = ReportPDF.render(summary)
        XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "%PDF")
        let doc = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertGreaterThanOrEqual(doc.pageCount, 1)
        XCTAssertTrue(doc.string?.contains("Tablet logged taken on 2 of 30 days") == true)
    }

    func testLongReportSpansPages() throws {
        var s = sampleSnapshot()
        s.profile?.questions = Array(repeating: "A question about my symptoms and food.", count: 200).joined(separator: "\n")
        let data = ReportPDF.render(VisitSummary.make(from: s))
        XCTAssertGreaterThan(try XCTUnwrap(PDFDocument(data: data)).pageCount, 1)
    }
}

/// The paywall lists Plus in four groups first, so each feature has to sit in exactly one of them.
final class PlusGroupTests: XCTestCase {
    func testFourGroupsEachWithAFeatureAndPlainWords() {
        XCTAssertEqual(Plus.Group.allCases.count, 4)
        for g in Plus.Group.allCases {
            XCTAssertFalse(g.title.isEmpty)
            XCTAssertFalse(g.summary.isEmpty)
            XCTAssertFalse(g.features.isEmpty, "\(g.title) has no features")
            XCTAssertFalse(g.symbol.isEmpty)
        }
        XCTAssertEqual(Set(Plus.Group.allCases.map(\.title)).count, 4)
    }

    func testEveryFeatureIsInOneGroupOnly() {
        XCTAssertEqual(Set(Plus.benefits).count, Plus.benefits.count, "a feature appears in two groups")
        XCTAssertEqual(Plus.benefits.count, 10, "nothing the paywall promised before went missing")
    }

    func testWhatWasPromisedBeforeIsStillListed() {
        let text = Plus.benefits.joined(separator: "\n")
        for word in ["PDF report", "spreadsheet", "weight trend", "reminders", "Insights", "dose step", "progress photos", "Symptoms around"] {
            XCTAssertTrue(text.localizedCaseInsensitiveContains(word), word)
        }
    }

    func testSymbolsAreRealSFSymbols() {
        for g in Plus.Group.allCases { XCTAssertNotNil(UIImage(systemName: g.symbol), g.symbol) }
    }
}

final class ReportQRTests: XCTestCase {
    func testTheQRCodeIsTheAppStoreLinkAndNothingElse() throws {
        let image = try XCTUnwrap(ReportPDF.qrImage())
        let ci = try XCTUnwrap(CIImage(image: image))
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        // The code is drawn without a border; the report adds the white one. Detection needs it too.
        let padded = ci.composited(over: CIImage(color: .white).cropped(to: ci.extent.insetBy(dx: -40, dy: -40)))
        let found = detector.features(in: padded).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(found, [Support.appStore.absoluteString])
    }

    func testEveryPageOfTheReportStillRenders() throws {
        var s = sampleSnapshot()
        s.profile?.questions = Array(repeating: "A question about my symptoms and food.", count: 200).joined(separator: "\n")
        let doc = try XCTUnwrap(PDFDocument(data: ReportPDF.render(VisitSummary.make(from: s))))
        XCTAssertGreaterThan(doc.pageCount, 1)
        XCTAssertTrue(doc.string?.contains("Made with Dawnwell") == true)
    }
}
