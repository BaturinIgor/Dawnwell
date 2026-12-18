import XCTest
@testable import Dawnwell

final class RoughDayTests: XCTestCase {
    func testSwitchingADayOnAndOff() {
        var raw = ""
        raw = RoughDay.setting(true, day: "2026-12-10", in: raw)
        XCTAssertTrue(RoughDay.contains(raw, day: "2026-12-10"))
        XCTAssertFalse(RoughDay.contains(raw, day: "2026-12-11"))
        raw = RoughDay.setting(true, day: "2026-12-12", in: raw)
        raw = RoughDay.setting(false, day: "2026-12-10", in: raw)
        XCTAssertEqual(raw, "2026-12-12")
    }

    func testSwitchingOnTwiceKeepsOneDay() {
        let raw = RoughDay.setting(true, day: "2026-12-10", in: RoughDay.setting(true, day: "2026-12-10", in: ""))
        XCTAssertEqual(raw, "2026-12-10")
    }

    func testBrokenTextIsIgnored() {
        XCTAssertEqual(RoughDay.days("garbage,,2026-12-10, ,2026-13-45"), ["2026-12-10"])
        XCTAssertEqual(RoughDay.days(""), [])
    }

    func testOnlyTheLastFourHundredDaysAreKept() {
        var raw = ""
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let start = DateComponents(calendar: cal, year: 2025, month: 1, day: 1).date!
        for n in 0..<(RoughDay.keepDays + 20) {
            raw = RoughDay.setting(true, day: DayKey.of(cal.date(byAdding: .day, value: n, to: start)!, calendar: cal), in: raw)
        }
        let kept = RoughDay.days(raw)
        XCTAssertEqual(kept.count, RoughDay.keepDays)
        XCTAssertFalse(kept.contains("2025-01-01"), "the oldest days go first")
        XCTAssertTrue(kept.contains(DayKey.of(cal.date(byAdding: .day, value: RoughDay.keepDays + 19, to: start)!, calendar: cal)))
    }

    func testCountingDaysInARange() {
        let raw = "2026-11-01,2026-11-10,2026-11-30,2026-12-05"
        XCTAssertEqual(RoughDay.count(in: raw, from: "2026-11-10", to: "2026-12-05"), 3)
        XCTAssertEqual(RoughDay.count(in: raw, from: "2026-12-06", to: "2026-12-31"), 0)
    }

    func testTheOfferNeedsAStrongSymptomAndThemodeOff() {
        XCTAssertTrue(RoughDay.shouldOffer(severities: [2, 4], isOn: false))
        XCTAssertTrue(RoughDay.shouldOffer(severities: [5], isOn: false))
        XCTAssertFalse(RoughDay.shouldOffer(severities: [1, 3], isOn: false))
        XCTAssertFalse(RoughDay.shouldOffer(severities: [], isOn: false))
        XCTAssertFalse(RoughDay.shouldOffer(severities: [5], isOn: true), "already on")
    }

    // MARK: Reminders

    private func input(quiet: Bool, protein: Int = 0) -> ReminderPlan.Input {
        var i = ReminderPlan.Input(remindTablet: false, remindWaitOver: false, remindProtein: true, remindRefill: false,
                                   doseHour: 7, doseMinute: 0, waitMinutes: 30, proteinTarget: 100, tabletsLeft: nil,
                                   loggedDays: [], takenAtToday: nil, proteinToday: protein)
        i.quietToday = quiet
        return i
    }

    private func proteinItems(_ i: ReminderPlan.Input) -> [ReminderPlan.Item] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = DateComponents(calendar: cal, year: 2026, month: 12, day: 10, hour: 9).date!
        return ReminderPlan.make(i, now: now, calendar: cal).items.filter { $0.kind == .protein }
    }

    func testARoughDayDropsOnlyTodaysProteinReminder() {
        let normal = proteinItems(input(quiet: false))
        let quiet = proteinItems(input(quiet: true))
        XCTAssertEqual(normal.count, ReminderPlan.daysAhead)
        XCTAssertEqual(quiet.count, ReminderPlan.daysAhead - 1)
        XCTAssertEqual(quiet.map(\.id), Array(normal.map(\.id).dropFirst()), "tomorrow and after are kept")
    }

    func testTabletReminderIsNotTouchedByARoughDay() {
        var i = input(quiet: true)
        i.remindTablet = true
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = DateComponents(calendar: cal, year: 2026, month: 12, day: 10, hour: 5).date!
        let tablets = ReminderPlan.make(i, now: now, calendar: cal).items.filter { $0.kind == .tablet }
        XCTAssertEqual(tablets.count, ReminderPlan.daysAhead)
    }
}
