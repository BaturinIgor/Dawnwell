import XCTest
@testable import Dawnwell

final class TravelTimeTests: XCTestCase {
    private let paris = TimeZone(identifier: "Europe/Paris")!
    private let newYork = TimeZone(identifier: "America/New_York")!
    private let utc = TimeZone(identifier: "UTC")!

    private func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    private func utcDate(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        DateComponents(calendar: calendar(utc), year: 2026, month: 11, day: day, hour: hour, minute: minute).date!
    }

    private func input(home: TimeZone?, logged: Set<String> = []) -> ReminderPlan.Input {
        var i = ReminderPlan.Input(remindTablet: true, remindWaitOver: false, remindProtein: false, remindRefill: false,
                                   doseHour: 7, doseMinute: 30, waitMinutes: 30, proteinTarget: 100, tabletsLeft: nil,
                                   loggedDays: logged, takenAtToday: nil, proteinToday: 0)
        i.home = home
        return i
    }

    private func tablets(_ i: ReminderPlan.Input, now: Date, in zone: TimeZone) -> [ReminderPlan.Item] {
        ReminderPlan.make(i, now: now, calendar: calendar(zone)).items.filter { $0.kind == .tablet }
    }

    // MARK: Reminder time

    func testFollowingThePhoneKeepsTheWallClockWherever() {
        let now = utcDate(18, 0, 30)                       // 1:30 AM in Paris
        let paris = tablets(input(home: nil), now: now, in: self.paris)
        XCTAssertEqual(paris.first?.at, utcDate(18, 6, 30), "7:30 AM in Paris is 06:30 UTC")
        let ny = tablets(input(home: nil), now: now, in: newYork)
        XCTAssertEqual(ny.first?.at, utcDate(18, 12, 30), "7:30 AM in New York is 12:30 UTC")
    }

    func testHomeTimeStaysOnTheHomeClockInAnotherZone() {
        // Home is New York, the phone is in Paris: 7:30 AM at home is 1:30 PM in Paris.
        let now = utcDate(18, 0, 30)
        let items = tablets(input(home: newYork), now: now, in: paris)
        XCTAssertEqual(items.first?.at, utcDate(18, 12, 30))
        // At home it is still the evening of the 17th, whose 7:30 AM has passed: six reminders are left in the week.
        XCTAssertEqual(items.count, ReminderPlan.daysAhead - 1)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count, "one reminder per day, ids are unique")
        XCTAssertEqual(items.map(\.at), items.map(\.at).sorted())
    }

    func testHomeTimeSameAsThePhoneChangesNothing() {
        let now = utcDate(18, 0, 30)
        XCTAssertEqual(tablets(input(home: paris), now: now, in: paris).map(\.at),
                       tablets(input(home: nil), now: now, in: paris).map(\.at))
    }

    func testAPassedReminderIsNotScheduled() {
        // 2 PM UTC on the 18th is after 7:30 AM New York (12:30 UTC): the first reminder is the next day's.
        let items = tablets(input(home: newYork), now: utcDate(18, 14), in: paris)
        XCTAssertEqual(items.first?.at, utcDate(19, 12, 30))
    }

    func testALoggedDayHasNoReminderOnHomeTime() {
        // The reminder at 12:30 UTC lands on the 18th in Paris, so a tablet logged on the 18th silences it.
        let items = tablets(input(home: newYork, logged: ["2026-11-18"]), now: utcDate(18, 0, 30), in: paris)
        XCTAssertFalse(items.contains { $0.id == "tablet-2026-11-18" })
        XCTAssertEqual(items.first?.at, utcDate(19, 12, 30))
    }

    func testTabletReminderOffMeansNone() {
        var i = input(home: newYork)
        i.remindTablet = false
        XCTAssertTrue(tablets(i, now: utcDate(18, 0, 30), in: paris).isEmpty)
    }

    func testTabletTimeHelper() {
        let t = TravelTime.tabletTime(dayOffset: 1, hour: 8, minute: 0, now: utcDate(18, 10), calendar: calendar(paris), home: newYork)
        XCTAssertEqual(t, utcDate(19, 13), "8 AM New York on the 19th is 13:00 UTC")
    }

    // MARK: The question after a zone change

    func testAsksAfterABigShiftWhenFollowingThePhone() {
        XCTAssertTrue(TravelTime.shouldAsk(homeID: "", lastSeen: "America/New_York", answered: "", current: paris, now: utcDate(18, 12)))
    }

    func testNoQuestionForTheSameZoneOrFirstLaunch() {
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "", lastSeen: "Europe/Paris", answered: "", current: paris, now: utcDate(18, 12)))
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "", lastSeen: "", answered: "", current: paris, now: utcDate(18, 12)))
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "", lastSeen: "Not/AZone", answered: "", current: paris, now: utcDate(18, 12)))
    }

    func testNoQuestionForAnHourOrSo() {
        // Paris to London is an hour: closer to a clock change than to travel.
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "", lastSeen: "Europe/London", answered: "", current: paris, now: utcDate(18, 12)))
    }

    func testNoQuestionOnceAnsweredForThisZoneOrWithHomeTimeOn() {
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "", lastSeen: "America/New_York", answered: "Europe/Paris", current: paris, now: utcDate(18, 12)))
        XCTAssertFalse(TravelTime.shouldAsk(homeID: "America/New_York", lastSeen: "America/New_York", answered: "", current: paris, now: utcDate(18, 12)))
    }

    // MARK: Small helpers

    func testHomeZoneParsing() {
        XCTAssertNil(TravelTime.home(""))
        XCTAssertNil(TravelTime.home("Mars/Olympus"))
        XCTAssertEqual(TravelTime.home("Europe/Paris"), paris)
    }

    func testPlaceName() {
        XCTAssertEqual(TravelTime.place(newYork), "New York")
        XCTAssertEqual(TravelTime.place(TimeZone(identifier: "America/Argentina/Buenos_Aires")!), "Buenos Aires")
        XCTAssertEqual(TravelTime.place(TimeZone(identifier: "Europe/Paris")!), "Paris")
    }

    func testClockLineUsesTheGivenZone() {
        let text = TravelTime.clock(hour: 7, minute: 30, in: newYork, now: utcDate(18, 12))
        XCTAssertTrue(text.contains("7") && text.contains("30"), text)
    }
}
