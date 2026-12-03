import XCTest
@testable import Dawnwell

final class ReminderPlanTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        DateComponents(calendar: cal, year: 2026, month: 11, day: day, hour: hour, minute: minute).date!
    }

    private func input(_ change: (inout ReminderPlan.Input) -> Void = { _ in }) -> ReminderPlan.Input {
        var i = ReminderPlan.Input(remindTablet: true, remindWaitOver: true, remindProtein: true, remindRefill: false,
                                   doseHour: 7, doseMinute: 30, waitMinutes: 30, proteinTarget: 100, tabletsLeft: nil,
                                   loggedDays: [], takenAtToday: nil, proteinToday: 0)
        change(&i)
        return i
    }

    private func items(_ i: ReminderPlan.Input, at now: Date, _ kind: ReminderPlan.Item.Kind) -> [ReminderPlan.Item] {
        ReminderPlan.make(i, now: now, calendar: cal).items.filter { $0.kind == kind }
    }

    func testCustomRemindersDailyWeeklyAndOff() {
        let water = CustomReminder(kind: .water, hour: 11, minute: 15, weekday: nil)
        let weigh = CustomReminder(kind: .weighIn, hour: 7, minute: 0, weekday: 4)  // Wednesdays; Nov 18, 2026 is one
        var off = CustomReminder(kind: .vitamins, hour: 9, minute: 0, weekday: nil)
        off.on = false
        let all = items(input { $0.remindTablet = false; $0.custom = [water, weigh, off] }, at: date(18, 10), .custom)
        XCTAssertEqual(all.filter { $0.title == water.title }.count, ReminderPlan.daysAhead)
        XCTAssertEqual(all.first?.at, date(18, 11, 15))
        XCTAssertEqual(all.filter { $0.title == weigh.title }.map(\.at), [], "7:00 today has passed; next Wednesday is out of the week")
        XCTAssertEqual(items(input { $0.custom = [weigh] }, at: date(18, 6), .custom).map(\.at), [date(18, 7)])
        XCTAssertFalse(all.contains { $0.title == off.title })
        XCTAssertEqual(Set(all.map(\.id)).count, all.count, "ids are unique per day")
    }

    func testCustomReminderWordsAndLimit() {
        var r = CustomReminder(kind: .other, text: "Magnesium", hour: 21, minute: 0, weekday: nil)
        XCTAssertEqual(r.title, "Magnesium")
        r.kind = .water
        XCTAssertEqual(r.body, "Magnesium", "own words replace the default text")
        let d = UserDefaults(suiteName: "custom-\(UUID().uuidString)")!
        CustomReminder.save((0..<8).map { CustomReminder(kind: .water, hour: $0, minute: 0, weekday: nil) }, d)
        XCTAssertEqual(CustomReminder.load(d).count, CustomReminder.maxCount)
    }

    func testTabletEveryDayAtDoseTime() {
        let t = items(input(), at: date(18, 6), .tablet)
        XCTAssertEqual(t.count, ReminderPlan.daysAhead)
        XCTAssertEqual(t.first?.at, date(18, 7, 30))
        XCTAssertEqual(t.first?.id, "tablet-2026-11-18")
        XCTAssertEqual(t.last?.at, date(24, 7, 30))
    }

    func testNoTabletReminderOnceLoggedOrPast() {
        let logged = items(input { $0.loggedDays = ["2026-11-18"] }, at: date(18, 6), .tablet)
        XCTAssertEqual(logged.first?.at, date(19, 7, 30))
        let afterTime = items(input(), at: date(18, 9), .tablet)
        XCTAssertEqual(afterTime.first?.at, date(19, 7, 30))
        XCTAssertTrue(items(input { $0.remindTablet = false }, at: date(18, 6), .tablet).isEmpty)
    }

    func testWaitOver() {
        let w = items(input { $0.takenAtToday = date(18, 7, 40) }, at: date(18, 7, 45), .waitOver)
        XCTAssertEqual(w.map(\.at), [date(18, 8, 10)])
        XCTAssertTrue(items(input { $0.takenAtToday = date(18, 7, 0) }, at: date(18, 8), .waitOver).isEmpty)
        XCTAssertTrue(items(input(), at: date(18, 8), .waitOver).isEmpty)
    }

    func testProteinSkippedWhenTargetReached() {
        let hit = items(input { $0.proteinToday = 110 }, at: date(18, 12), .protein)
        XCTAssertEqual(hit.first?.at, date(19, 15))
        let partial = items(input { $0.proteinToday = 40 }, at: date(18, 12), .protein)
        XCTAssertEqual(partial.first?.at, date(18, 15))
        XCTAssertEqual(partial.first?.body, "You're at 40 of 100 g today. A protein snack helps.")
    }

    func testRefillOnlyWhenLow() {
        XCTAssertTrue(items(input { $0.remindRefill = true; $0.tabletsLeft = 20 }, at: date(18, 12), .refill).isEmpty)
        let low = items(input { $0.remindRefill = true; $0.tabletsLeft = 3 }, at: date(18, 12), .refill)
        XCTAssertEqual(low.map(\.at), [date(19, 10)])
        XCTAssertEqual(low.first?.body, "3 tablets left. Time to ask for a refill.")
    }

    func testStaysUnderSystemLimitAndSorted() {
        let all = ReminderPlan.make(input { $0.remindRefill = true; $0.tabletsLeft = 1; $0.takenAtToday = date(18, 7) },
                                    now: date(18, 7, 10), calendar: cal).items
        XCTAssertLessThan(all.count, 64)
        XCTAssertEqual(all.map(\.at), all.map(\.at).sorted())
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
    }

    func testWordingNeverSuggestsADose() {
        let all = ReminderPlan.make(input { $0.remindRefill = true; $0.tabletsLeft = 0; $0.takenAtToday = date(18, 7) },
                                    now: date(18, 7, 10), calendar: cal).items
        for item in all {
            let text = (item.title + " " + item.body).lowercased()
            XCTAssertFalse(text.contains(" mg"), item.id)
            XCTAssertFalse(text.contains("double"), item.id)
            XCTAssertFalse(text.contains("extra tablet"), item.id)
        }
    }
}

final class WaitTimerTests: XCTestCase {
    private let taken = Date(timeIntervalSince1970: 1_794_990_000)

    func testEndsAfterWait() {
        XCTAssertEqual(WaitTimer.endsAt(takenAt: taken, waitMinutes: 30), taken.addingTimeInterval(1800))
        XCTAssertEqual(WaitTimer.endsAt(takenAt: taken, waitMinutes: -5), taken)
    }

    func testProgressIsClamped() {
        let ends = WaitTimer.endsAt(takenAt: taken, waitMinutes: 30)
        XCTAssertEqual(WaitTimer.progress(takenAt: taken, endsAt: ends, now: taken.addingTimeInterval(-60)), 0)
        XCTAssertEqual(WaitTimer.progress(takenAt: taken, endsAt: ends, now: taken.addingTimeInterval(900)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(WaitTimer.progress(takenAt: taken, endsAt: ends, now: taken.addingTimeInterval(4000)), 1)
        XCTAssertEqual(WaitTimer.progress(takenAt: taken, endsAt: taken, now: taken), 1)
    }

    func testIsOver() {
        let ends = WaitTimer.endsAt(takenAt: taken, waitMinutes: 30)
        XCTAssertFalse(WaitTimer.isOver(endsAt: ends, now: taken.addingTimeInterval(1799)))
        XCTAssertTrue(WaitTimer.isOver(endsAt: ends, now: ends))
    }
}
