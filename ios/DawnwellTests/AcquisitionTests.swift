import XCTest
@testable import Dawnwell

final class AcquisitionTests: XCTestCase {
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testNotOnTheFirstDay() {
        XCTAssertFalse(Acquisition.shouldAsk(onboarded: true, createdAt: date("2026-12-05T07:00:00Z"), done: false, now: date("2026-12-05T22:00:00Z"), calendar: cal))
    }

    func testFromTheNextDay() {
        XCTAssertTrue(Acquisition.shouldAsk(onboarded: true, createdAt: date("2026-12-05T23:00:00Z"), done: false, now: date("2026-12-06T06:00:00Z"), calendar: cal))
    }

    func testNeverAgainOnceAnsweredOrSkipped() {
        XCTAssertFalse(Acquisition.shouldAsk(onboarded: true, createdAt: date("2026-11-01T07:00:00Z"), done: true, now: date("2026-12-06T06:00:00Z"), calendar: cal))
    }

    func testNotBeforeSetupIsDone() {
        XCTAssertFalse(Acquisition.shouldAsk(onboarded: false, createdAt: date("2026-11-01T07:00:00Z"), done: false, now: date("2026-12-06T06:00:00Z"), calendar: cal))
    }

    /// Analytics values are stable ids, never translated text.
    func testSourceIdsAreStableAndUnique() {
        let ids = Acquisition.Source.allCases.map(\.rawValue)
        XCTAssertEqual(ids, ["app_store", "youtube", "tiktok", "instagram", "threads", "bluesky", "reddit", "facebook", "friend", "clinician", "other"])
        XCTAssertEqual(Set(ids).count, ids.count)
    }
}
