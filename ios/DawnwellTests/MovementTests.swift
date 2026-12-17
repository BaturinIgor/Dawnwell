import XCTest
@testable import Dawnwell

final class MovementTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func key(_ back: Int, from today: String = "2026-12-14") -> String {
        DayKey.of(cal.date(byAdding: .day, value: -back, to: DayKey.date(today, calendar: cal)!)!, calendar: cal)
    }

    private func make(steps: [String: Int] = [:], workouts: [Movement.Workout] = [], manual: [String: Int] = [:], protein: [String: Int] = [:]) -> Movement.Summary {
        Movement.make(steps: steps, workouts: workouts, manualStrength: manual, protein: protein, today: "2026-12-14", calendar: cal)
    }

    func testNothingLoggedGivesEmptyPeriods() {
        let s = make()
        XCTAssertNil(s.now.averageSteps)
        XCTAssertNil(s.now.averageProtein)
        XCTAssertEqual(s.now.strengthDays, 0)
        XCTAssertFalse(s.hasHealthData)
    }

    func testStepsAverageOverDaysThatHaveSteps() {
        // Three days with steps in the last week: the days without are not counted as zero.
        let s = make(steps: [key(0): 6000, key(1): 8000, key(2): 10000])
        XCTAssertEqual(s.now.averageSteps, 8000)
        XCTAssertEqual(s.now.stepDays, 3)
        XCTAssertTrue(s.hasHealthData)
    }

    func testTheWeekIsSevenDaysIncludingToday() {
        let s = make(steps: [key(6): 5000, key(7): 9000, key(13): 7000, key(14): 100_000])
        XCTAssertEqual(s.now.averageSteps, 5000, "day 6 back is the first day of this week")
        XCTAssertEqual(s.before.averageSteps, 8000, "days 7 to 13 back are the week before; day 14 is outside both")
    }

    func testStrengthMinutesTakeTheLargerOfHealthAndTyped() {
        let day = key(1)
        let s = make(workouts: [.init(day: day, minutes: 30), .init(day: day, minutes: 20)], manual: [day: 40, key(2): 15])
        XCTAssertEqual(s.now.strengthDays, 2)
        XCTAssertEqual(s.now.strengthMinutes, 50 + 15, "50 from Health beats the 40 typed; the typed 15 stands alone")
    }

    func testTypedStrengthWorksWithoutHealth() {
        let s = make(manual: [key(0): 20, key(3): 30])
        XCTAssertEqual(s.now.strengthDays, 2)
        XCTAssertEqual(s.now.strengthMinutes, 50)
        XCTAssertFalse(s.hasHealthData, "typed minutes are not Health data")
    }

    func testNegativeAndZeroValuesAreIgnored() {
        let s = make(steps: [key(0): 0, key(1): -5], workouts: [.init(day: key(0), minutes: -10)], manual: [key(1): -3], protein: [key(0): 0])
        XCTAssertNil(s.now.averageSteps)
        XCTAssertEqual(s.now.strengthDays, 0)
        XCTAssertNil(s.now.averageProtein)
    }

    func testProteinAverageOverLoggedDays() {
        let s = make(protein: [key(0): 60, key(1): 100, key(9): 40])
        XCTAssertEqual(s.now.averageProtein, 80)
        XCTAssertEqual(s.now.proteinDays, 2)
        XCTAssertEqual(s.before.averageProtein, 40)
    }

    func testAWorkoutBeforeThisWeekCountsInTheWeekBefore() {
        let s = make(workouts: [.init(day: key(8), minutes: 45)])
        XCTAssertEqual(s.now.strengthMinutes, 0)
        XCTAssertEqual(s.before.strengthMinutes, 45)
    }

    func testTrend() {
        XCTAssertEqual(Movement.trend(7000, 5000), 1)
        XCTAssertEqual(Movement.trend(4000, 5000), -1)
        XCTAssertNil(Movement.trend(5100, 5000), "within 5% is the same")
        XCTAssertNil(Movement.trend(nil, 5000))
        XCTAssertNil(Movement.trend(5000, nil))
        XCTAssertNil(Movement.trend(5000, 0), "no division by zero")
    }

    func testABadDayKeyGivesAnEmptySummary() {
        let s = Movement.make(steps: [:], workouts: [], manualStrength: [:], protein: [:], today: "nope", calendar: cal)
        XCTAssertEqual(s.now, Movement.Period())
    }
}
