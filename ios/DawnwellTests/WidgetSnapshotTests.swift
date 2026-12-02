import XCTest
@testable import Dawnwell

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()
private let noon = DateComponents(calendar: cal, year: 2026, month: 12, day: 2, hour: 12).date!

private func at(_ daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: noon))!)!
}
private func key(_ daysAgo: Int) -> String { DayKey.of(at(daysAgo, 12), calendar: cal) }

private func snapshot(days: [Snapshot.DayData], foods: [Snapshot.FoodData] = []) -> Snapshot {
    let p = Snapshot.ProfileData(
        createdAt: at(30, 8), onboarded: true, medication: "oral-semaglutide", doseLabel: "7 mg",
        doseHour: 8, doseMinute: 0, waitMinutes: 30, proteinTarget: 90, fiberTarget: 25, waterTarget: 8,
        weightUnit: "kg", startWeight: 90, goalWeight: 80, tabletsLeft: nil,
        remindTablet: true, remindWaitOver: true, remindProtein: true, remindRefill: false, questions: "")
    return Snapshot(profile: p, days: days, foods: foods, symptoms: [], weights: [.init(day: key(0), value: 88, at: noon)], doses: [])
}

private func day(_ daysAgo: Int, taken: Bool = true, water: Int = 8) -> Snapshot.DayData {
    .init(day: key(daysAgo), takenAt: taken ? at(daysAgo, 8, 5) : nil, skipped: false, water: water, fiber: 0,
          foodNoise: nil, strength: 0, updatedAt: at(daysAgo, 21))
}

final class WidgetSnapshotTests: XCTestCase {
    func testTodayNumbersStreakAndWeek() {
        let s = snapshot(days: [day(0, water: 3), day(1), day(2), day(4)],
                         foods: [.init(day: key(0), name: "Eggs", protein: 12, meal: "breakfast", at: at(0, 9)),
                                 .init(day: key(0), name: "Protein", protein: 30, meal: "lunch", at: at(0, 12)),
                                 .init(day: key(1), name: "Eggs", protein: 99, meal: "breakfast", at: at(1, 9))])
        let w = WidgetSnapshot.make(from: s, isPlus: true, now: noon, calendar: cal)
        XCTAssertEqual(w.day, key(0))
        XCTAssertEqual(w.takenAt, at(0, 8, 5))
        XCTAssertEqual(w.protein, 42, "only today's food counts")
        XCTAssertEqual(w.proteinTarget, 90)
        XCTAssertEqual(w.water, 3)
        XCTAssertEqual(w.streak, 3, "today, yesterday and the day before; day 3 is missing")
        XCTAssertTrue(w.isPlus)
        XCTAssertEqual(w.week.taken, 4)
        XCTAssertEqual(w.week.trackedDays, 7)
    }

    func testNothingSensitiveLeavesTheApp() throws {
        let w = WidgetSnapshot.make(from: snapshot(days: [day(0)]), isPlus: false, now: noon, calendar: cal)
        let json = String(decoding: try JSONEncoder().encode(w), as: UTF8.self).lowercased()
        for word in ["semaglutide", "7 mg", "weight", "medication", "dose\""] {
            XCTAssertFalse(json.contains(word), "the widgets' copy must not hold \(word)")
        }
    }

    func testANewDayStartsEmptyAndKeepsTheStreakOnlyIfYesterdayWasTaken() {
        let taken = WidgetSnapshot.make(from: snapshot(days: [day(0), day(1)]), isPlus: false, now: noon, calendar: cal)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: noon)!
        let next = taken.current(now: tomorrow, calendar: cal)
        XCTAssertNil(next.takenAt)
        XCTAssertEqual(next.protein, 0)
        XCTAssertEqual(next.water, 0)
        XCTAssertEqual(next.streak, 2)
        XCTAssertEqual(next.tabletState(now: tomorrow, calendar: cal), .pending(overdue: true))

        let missed = WidgetSnapshot.make(from: snapshot(days: [day(0, taken: false), day(1)]), isPlus: false, now: noon, calendar: cal)
        XCTAssertEqual(missed.current(now: tomorrow, calendar: cal).streak, 0)
        let twoDaysLater = cal.date(byAdding: .day, value: 2, to: noon)!
        XCTAssertEqual(taken.current(now: twoDaysLater, calendar: cal).streak, 0)
    }

    func testStatesAndWhenTheWidgetLooksAgain() {
        var w = WidgetSnapshot.make(from: snapshot(days: []), isPlus: false, now: at(0, 7), calendar: cal)
        XCTAssertEqual(w.tabletState(now: at(0, 7), calendar: cal), .pending(overdue: false))
        // Before the usual time: look again when it becomes overdue (8:00 + 2 h).
        XCTAssertEqual(w.nextChange(after: at(0, 7), calendar: cal), at(0, 10).addingTimeInterval(1))

        w.takenAt = at(0, 8)
        XCTAssertEqual(w.tabletState(now: at(0, 8, 10), calendar: cal), .waiting(until: at(0, 8, 30)))
        XCTAssertEqual(w.nextChange(after: at(0, 8, 10), calendar: cal), at(0, 8, 30))
        XCTAssertEqual(w.tabletState(now: at(0, 9), calendar: cal), .clear)
        // Nothing else today: midnight.
        XCTAssertEqual(w.nextChange(after: at(0, 9), calendar: cal), at(-1, 0))
    }

    func testSaveWritesOnlyWhenSomethingChanged() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-snapshot-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        var w = WidgetSnapshot.make(from: snapshot(days: [day(0)]), isPlus: false, now: noon, calendar: cal)
        XCTAssertTrue(w.save(to: url))
        XCTAssertEqual(WidgetSnapshot.load(from: url), w)
        w.updatedAt = noon.addingTimeInterval(60)
        XCTAssertFalse(w.save(to: url), "only the time changed")
        w.protein += 10
        XCTAssertTrue(w.save(to: url))
        XCTAssertEqual(WidgetSnapshot.load(from: url)?.protein, w.protein)
    }
}
