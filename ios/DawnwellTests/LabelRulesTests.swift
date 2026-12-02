import XCTest
@testable import Dawnwell

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()
private func date(_ month: Int, _ day: Int, _ hour: Int = 9) -> Date {
    DateComponents(calendar: cal, year: 2026, month: month, day: day, hour: hour).date!
}

final class LabelRulesTests: XCTestCase {
    func testEveryMedicationHasRulesAndNoneSuggestsADose() {
        for m in Medication.allCases {
            let lines = LabelRules.lines(for: m)
            XCTAssertFalse(lines.isEmpty)
            for line in lines {
                XCTAssertNil(line.range(of: #"\d+(\.\d+)?\s?mg"#, options: .regularExpression), "no dose amounts: \(line)")
                XCTAssertFalse(line.lowercased().contains("increase your"), line)
            }
        }
        XCTAssertTrue(LabelRules.lines(for: .oralSemaglutide).contains { $0.contains("30 minutes") })
        XCTAssertTrue(LabelRules.lines(for: .orforglipron).contains { $0.contains("with or without food") })
    }

    func testBirthControlNoteOnlyForFoundayoDuringThe30Days() {
        let start = date(11, 1)
        XCTAssertNil(LabelRules.birthControlNote(medication: .oralSemaglutide, started: start, doseChanges: [], now: date(11, 5), calendar: cal))
        let note = LabelRules.birthControlNote(medication: .orforglipron, started: start, doseChanges: [], now: date(11, 5), calendar: cal)
        XCTAssertEqual(note?.from, "2026-11-01")
        XCTAssertEqual(note?.until, date(12, 1, 0))
        XCTAssertNotNil(LabelRules.birthControlNote(medication: .orforglipron, started: start, doseChanges: [], now: date(11, 30, 23), calendar: cal))
        XCTAssertNil(LabelRules.birthControlNote(medication: .orforglipron, started: start, doseChanges: [], now: date(12, 1, 0), calendar: cal))
    }

    func testADoseChangeStartsAnother30Days() {
        let start = date(9, 1)
        let changes = ["2026-11-20", "2026-12-24"]
        let note = LabelRules.birthControlNote(medication: .orforglipron, started: start, doseChanges: changes, now: date(12, 2), calendar: cal)
        XCTAssertEqual(note?.from, "2026-11-20", "a change still in the future does not count yet")
        XCTAssertNil(LabelRules.birthControlNote(medication: .orforglipron, started: start, doseChanges: ["2026-10-01"], now: date(12, 2), calendar: cal))
    }
}

final class CheckInAndDoseStepTests: XCTestCase {
    private func input(checkIn: Bool = false, stepDay: String? = nil, stepLabel: String = "") -> ReminderPlan.Input {
        ReminderPlan.Input(remindTablet: false, remindWaitOver: false, remindProtein: false, remindRefill: false,
                           doseHour: 7, doseMinute: 30, waitMinutes: 30, proteinTarget: 100, tabletsLeft: nil,
                           loggedDays: [], takenAtToday: nil, proteinToday: 0, remindCheckIn: checkIn,
                           doseStepDay: stepDay, doseStepLabel: stepLabel)
    }

    func testOneCheckInTwoDaysLaterInTheEvening() {
        let items = ReminderPlan.make(input(checkIn: true), now: date(12, 2, 10), calendar: cal).items
        XCTAssertEqual(items.map(\.kind), [.checkIn])
        XCTAssertEqual(items.first?.at, date(12, 4, 19))
        XCTAssertTrue(ReminderPlan.make(input(), now: date(12, 2, 10), calendar: cal).items.isEmpty)
    }

    func testDoseStepReminderOnTheDayAtTheUsualTime() {
        let items = ReminderPlan.make(input(stepDay: "2026-12-30", stepLabel: "14 mg"), now: date(12, 2), calendar: cal).items
        XCTAssertEqual(items.map(\.kind), [.doseStep])
        XCTAssertEqual(items.first?.at, DateComponents(calendar: cal, year: 2026, month: 12, day: 30, hour: 7, minute: 30).date)
        XCTAssertTrue(items.first?.body.contains("14 mg") == true, "repeats what the prescriber gave")
        XCTAssertTrue(ReminderPlan.make(input(stepDay: "2026-11-30"), now: date(12, 2), calendar: cal).items.isEmpty, "past steps are not reminded")
    }

    func testReportSinceADay() {
        XCTAssertEqual(VisitSummary.days(since: date(12, 2, 20), today: date(12, 2, 8), calendar: cal), 1)
        XCTAssertEqual(VisitSummary.days(since: date(11, 3), today: date(12, 2), calendar: cal), 30)
        XCTAssertEqual(VisitSummary.days(since: date(12, 5), today: date(12, 2), calendar: cal), 1, "a future day still gives one day")
        XCTAssertEqual(VisitSummary.days(since: Date(timeIntervalSince1970: 0), today: date(12, 2), calendar: cal), VisitSummary.maxSpan)
    }
}
