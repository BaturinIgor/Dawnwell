import XCTest
@testable import Dawnwell

final class MedicationCostTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func days(from first: String, count: Int) -> [String] {
        let start = DayKey.date(first, calendar: cal)!
        return (0..<count).map { DayKey.of(cal.date(byAdding: .day, value: $0, to: start)!, calendar: cal) }
    }

    func testPriceOfOneTablet() {
        XCTAssertEqual(MedicationCost.perTablet(price: 30, tablets: 30), 1)
        XCTAssertEqual(try XCTUnwrap(MedicationCost.perTablet(price: 100, tablets: 30)), 100.0 / 30.0, accuracy: 0.0001)
    }

    func testMissingOrAbsurdNumbersGiveNothing() {
        XCTAssertNil(MedicationCost.perTablet(price: 0, tablets: 30))
        XCTAssertNil(MedicationCost.perTablet(price: -5, tablets: 30))
        XCTAssertNil(MedicationCost.perTablet(price: 30, tablets: 0))
        XCTAssertNil(MedicationCost.perTablet(price: 30, tablets: MedicationCost.maxTablets + 1))
        XCTAssertNil(MedicationCost.perTablet(price: MedicationCost.maxPrice + 1, tablets: 30))
        XCTAssertNil(MedicationCost.summary(price: 0, tablets: 30, takenDays: ["2026-12-01"], today: "2026-12-10", calendar: cal))
    }

    func testLastMonthCountsThirtyDaysIncludingToday() {
        // 40 days of tablets ending today: 30 fall in the last month.
        let taken = days(from: "2026-11-01", count: 40)            // Nov 1 ... Dec 10
        let s = try! XCTUnwrap(MedicationCost.summary(price: 60, tablets: 30, takenDays: taken, today: "2026-12-10", calendar: cal))
        XCTAssertEqual(s.perTablet, 2)
        XCTAssertEqual(s.tabletsLastMonth, 30)
        XCTAssertEqual(s.lastMonth, 60)
        XCTAssertEqual(s.tabletsTotal, 40)
        XCTAssertEqual(s.total, 80)
    }

    func testTheThirtyDayWindowStartsTwentyNineDaysBack() {
        let s = try! XCTUnwrap(MedicationCost.summary(price: 30, tablets: 30, takenDays: ["2026-11-10", "2026-11-11"], today: "2026-12-10", calendar: cal))
        XCTAssertEqual(s.tabletsLastMonth, 1, "Nov 10 is outside the window, Nov 11 is its first day")
    }

    func testADayCountsOnceAndFutureDaysAreIgnored() {
        let s = try! XCTUnwrap(MedicationCost.summary(price: 30, tablets: 30, takenDays: ["2026-12-09", "2026-12-09", "2026-12-20"], today: "2026-12-10", calendar: cal))
        XCTAssertEqual(s.tabletsTotal, 1)
        XCTAssertEqual(s.total, 1)
    }

    func testNoTabletsLoggedCostsNothing() {
        let s = try! XCTUnwrap(MedicationCost.summary(price: 30, tablets: 30, takenDays: [], today: "2026-12-10", calendar: cal))
        XCTAssertEqual(s.total, 0)
        XCTAssertEqual(s.lastMonth, 0)
    }

    func testParsingWhatThePersonTyped() {
        XCTAssertEqual(MedicationCost.parse("25"), 25)
        XCTAssertEqual(MedicationCost.parse(" 24.50 "), 24.5)
        XCTAssertEqual(MedicationCost.parse("24,50"), 24.5, "a comma is a decimal mark")
        XCTAssertNil(MedicationCost.parse(""))
        XCTAssertNil(MedicationCost.parse("abc"))
        XCTAssertNil(MedicationCost.parse("-3"))
        XCTAssertNil(MedicationCost.parse("nan"))
        XCTAssertNil(MedicationCost.parse("inf"))
    }

    func testMoneyUsesTheLocalesCurrency() {
        let us = Locale(identifier: "en_US")
        XCTAssertEqual(MedicationCost.money(24.5, locale: us), "$24.50")
        XCTAssertEqual(MedicationCost.money(1234, locale: us), "$1,234", "no cents on large amounts")
        XCTAssertTrue(MedicationCost.money(24.5, locale: Locale(identifier: "de_DE")).contains("€"))
    }
}
