import SwiftData
import XCTest
@testable import Dawnwell

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()
private let today = DateComponents(calendar: cal, year: 2026, month: 12, day: 3, hour: 12).date!

private func at(_ i: Int, _ hour: Int = 12) -> Date {
    cal.date(bySettingHour: hour, minute: 0, second: 0, of: cal.date(byAdding: .day, value: -i, to: cal.startOfDay(for: today))!)!
}
private func key(_ i: Int) -> String { DayKey.of(at(i), calendar: cal) }

private func profile(created: Int, startWeight: Double? = 90) -> Snapshot.ProfileData {
    .init(createdAt: at(created, 9), onboarded: true, medication: "oral-semaglutide", doseLabel: "1.5 mg",
          doseHour: 7, doseMinute: 30, waitMinutes: 30, proteinTarget: 90, fiberTarget: 25, waterTarget: 8,
          weightUnit: "kg", startWeight: startWeight, goalWeight: nil, tabletsLeft: nil,
          remindTablet: true, remindWaitOver: true, remindProtein: true, remindRefill: false, questions: "")
}
private func day(_ i: Int, taken: Bool = false, skipped: Bool = false, water: Int = 0) -> Snapshot.DayData {
    .init(day: key(i), takenAt: taken ? at(i, 7) : nil, skipped: skipped, water: water, fiber: 0, foodNoise: nil, strength: 0, updatedAt: at(i))
}
private func weight(_ i: Int, _ v: Double) -> Snapshot.WeightData { .init(day: key(i), value: v, at: at(i)) }
private func dose(_ i: Int, _ label: String) -> Snapshot.DoseData { .init(label: label, from: key(i), at: at(0)) }

final class PastDaysTests: XCTestCase {
    func testFirstDayIsTheEarliestOfSetupAndAnyEntry() {
        let s = Snapshot(profile: profile(created: 3), days: [day(10, taken: true)], foods: [], symptoms: [],
                         weights: [weight(20, 92)], doses: [dose(48, "1.5 mg daily")])
        XCTAssertEqual(PastDays.firstDay(s, calendar: cal), key(48))
        let empty = Snapshot(profile: profile(created: 3), days: [day(9)], foods: [], symptoms: [], weights: [], doses: [])
        XCTAssertEqual(PastDays.firstDay(empty, calendar: cal), key(3), "an empty day row does not count")
    }

    func testDaysRunOldestFirstAndStopAtBadRanges() {
        XCTAssertEqual(PastDays.days(from: "2026-10-30", through: "2026-11-02", calendar: cal),
                       ["2026-10-30", "2026-10-31", "2026-11-01", "2026-11-02"])
        XCTAssertTrue(PastDays.days(from: "2026-11-02", through: "2026-11-01", calendar: cal).isEmpty)
        XCTAssertTrue(PastDays.days(from: "junk", through: "2026-11-01", calendar: cal).isEmpty)
    }

    func testStatusAndUnmarkedNeverTouchAnsweredDays() {
        let range = [key(5), key(4), key(3), key(2)]
        let s = Snapshot(profile: profile(created: 1), days: [day(5, taken: true), day(4, skipped: true), day(3, water: 3)],
                         foods: [], symptoms: [], weights: [weight(3, 91)], doses: [])
        let st = PastDays.status(of: range, in: s)
        XCTAssertEqual(st[key(5)]?.tablet, .taken)
        XCTAssertEqual(st[key(4)]?.tablet, .skipped)
        XCTAssertEqual(st[key(3)]?.weight, 91)
        XCTAssertEqual(st[key(3)]?.water, 3)
        XCTAssertEqual(st[key(2)]?.isEmpty, true)
        XCTAssertEqual(PastDays.unmarked(range, in: s), [key(3), key(2)], "taken and skipped days stay as they are")
    }

    func testPastEntriesAreTimedOnTheirOwnDay() {
        XCTAssertEqual(PastDays.takenAt("2026-10-15", hour: 7, minute: 30, calendar: cal),
                       DateComponents(calendar: cal, year: 2026, month: 10, day: 15, hour: 7, minute: 30).date)
        XCTAssertEqual(PastDays.time(on: "2026-10-15", meal: .dinner, calendar: cal),
                       DateComponents(calendar: cal, year: 2026, month: 10, day: 15, hour: 18, minute: 30).date)
        XCTAssertEqual(PastDays.time(on: "2026-10-15", calendar: cal),
                       DateComponents(calendar: cal, year: 2026, month: 10, day: 15, hour: 12).date)
        XCTAssertNil(PastDays.time(on: "nope", calendar: cal))
    }

    func testWeightHintAndPosition() {
        let s = Snapshot(profile: profile(created: 1), days: [], foods: [], symptoms: [],
                         weights: [weight(20, 93), weight(10, 92), weight(2, 90)], doses: [])
        XCTAssertEqual(PastDays.weightBefore(key(5), in: s), 92)
        XCTAssertNil(PastDays.weightBefore(key(30), in: s))
        let p = PastDays.position(of: "2026-10-22", from: "2026-10-15", calendar: cal)
        XCTAssertEqual(p.week, 2)
        XCTAssertEqual(p.day, 8)
    }

    func testTodayCardShowsUntilSomethingEarlierIsFilledIn() {
        let fresh = Snapshot(profile: profile(created: 5), days: [day(2, taken: true)], foods: [], symptoms: [], weights: [], doses: [dose(5, "1.5 mg daily")])
        XCTAssertTrue(PastDays.shouldOffer(fresh, dismissed: false, calendar: cal))
        XCTAssertFalse(PastDays.shouldOffer(fresh, dismissed: true, calendar: cal))
        var filled = fresh
        filled.weights = [weight(30, 95)]
        XCTAssertFalse(PastDays.shouldOffer(filled, dismissed: false, calendar: cal))
    }

    func testDefaultStartPrefersSavedThenEarliestThenAWeekBack() {
        let s = Snapshot(profile: profile(created: 5), days: [], foods: [], symptoms: [], weights: [weight(40, 95)], doses: [])
        XCTAssertEqual(PastDays.defaultStart(saved: "2026-10-15", s, today: today, calendar: cal), "2026-10-15")
        XCTAssertEqual(PastDays.defaultStart(saved: "", s, today: today, calendar: cal), key(40))
        XCTAssertEqual(PastDays.defaultStart(saved: "2026-12-03", s, today: today, calendar: cal), key(40), "today is not a past day")
        let fresh = Snapshot(profile: profile(created: 0), days: [], foods: [], symptoms: [], weights: [], doses: [])
        XCTAssertEqual(PastDays.defaultStart(saved: "", fresh, today: today, calendar: cal), key(7))
    }
}

/// How filled-in days change what the app shows.
final class PastDaysEffectTests: XCTestCase {
    func testTheSameDoseAddedEarlierIsOnePeriod() {
        // Set up today on 1.5 mg, then the user adds "1.5 mg from Oct 15".
        let s = Snapshot(profile: profile(created: 0), days: [], foods: [], symptoms: [], weights: [],
                         doses: [dose(0, "1.5 mg daily"), dose(49, "1.5 mg daily")])
        let h = DoseHistory.make(from: s, today: today, calendar: cal)
        XCTAssertEqual(h.periods.count, 1)
        XCTAssertEqual(h.periods.first?.from, key(49))
        XCTAssertEqual(h.periods.first?.days, 50)
    }

    func testAnEarlierWeightBecomesTheStart() {
        let s = Snapshot(profile: profile(created: 2, startWeight: 88), days: [], foods: [], symptoms: [],
                         weights: [weight(49, 94), weight(2, 88), weight(0, 87)], doses: [])
        XCTAssertEqual(ProgressStats.make(from: s, today: today, calendar: cal).changeSinceStart, 7)
        let noEarlier = Snapshot(profile: profile(created: 2, startWeight: 88), days: [], foods: [], symptoms: [],
                                 weights: [weight(2, 88), weight(0, 87)], doses: [])
        XCTAssertEqual(ProgressStats.make(from: noEarlier, today: today, calendar: cal).changeSinceStart, 1)
    }

    func testFilledInDaysCountInTheWeek() {
        let s = Snapshot(profile: profile(created: 1), days: (2...13).map { day($0, taken: true) }, foods: [], symptoms: [], weights: [], doses: [])
        let w = WeekSummary.make(from: s, today: today, calendar: cal)
        XCTAssertEqual(w.now.trackedDays, 7)
        XCTAssertEqual(w.before.trackedDays, 7)
        XCTAssertEqual(w.before.taken, 7)
    }
}

@MainActor
final class PastDaysRepositoryTests: XCTestCase {
    private var container: ModelContainer!
    private var repo: Repository!

    override func setUp() async throws {
        container = try Persistence.makeContainer(inMemory: true)
        repo = Repository(context: container.mainContext)
    }

    func testEveryDayFillsOnlyOpenDaysAndLeavesThePackAlone() {
        let p = repo.profile()
        p.tabletsLeft = 20
        p.doseHour = 7
        p.doseMinute = 30
        repo.updateDay("2026-10-16") { $0.skipped = true }
        repo.setPastTablet(.taken, day: "2026-10-17", profile: p)
        let before = repo.existingDay("2026-10-17")?.takenAt
        let filled = repo.markTaken(["2026-10-15", "2026-10-16", "2026-10-17", "2026-10-18"], profile: p)
        XCTAssertEqual(filled, 2)
        XCTAssertEqual(repo.existingDay("2026-10-16")?.skipped, true, "a skipped day is not overwritten")
        XCTAssertNil(repo.existingDay("2026-10-16")?.takenAt)
        XCTAssertEqual(repo.existingDay("2026-10-17")?.takenAt, before, "an earlier answer keeps its time")
        XCTAssertNotNil(repo.existingDay("2026-10-15")?.takenAt)
        XCTAssertEqual(Calendar.current.component(.hour, from: repo.existingDay("2026-10-15")!.takenAt!), 7)
        XCTAssertEqual(p.tabletsLeft, 20, "past tablets came from an earlier pack")
    }

    func testPastTabletCanBeChangedBothWays() {
        let p = repo.profile()
        repo.setPastTablet(.taken, day: "2026-10-15", profile: p)
        repo.setPastTablet(.skipped, day: "2026-10-15", profile: p)
        XCTAssertNil(repo.existingDay("2026-10-15")?.takenAt)
        XCTAssertEqual(repo.existingDay("2026-10-15")?.skipped, true)
        repo.setPastTablet(.none, day: "2026-10-15", profile: p)
        XCTAssertEqual(repo.existingDay("2026-10-15")?.skipped, false)
    }

    func testPastDoseKeepsTheCurrentDoseAndIgnoresBlankInput() {
        let p = repo.profile()
        p.doseLabel = "4 mg"
        repo.addPastDose(" 1.5 mg ", from: "2026-10-15")
        repo.addPastDose("  ", from: "2026-10-20")
        repo.addPastDose("4 mg", from: "bad")
        XCTAssertEqual(repo.doseHistory().map(\.label), ["1.5 mg daily"])
        XCTAssertEqual(p.doseLabel, "4 mg")
        repo.removeDose(repo.doseHistory()[0])
        XCTAssertTrue(repo.doseHistory().isEmpty)
    }

    func testPastSymptomIsTimedOnItsDayAndToggles() {
        repo.togglePastSymptom(.constipation, day: "2026-10-15")
        let s = repo.symptoms("2026-10-15")
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(DayKey.of(s[0].at), "2026-10-15")
        repo.togglePastSymptom(.constipation, day: "2026-10-15")
        XCTAssertTrue(repo.symptoms("2026-10-15").isEmpty)
    }
}
