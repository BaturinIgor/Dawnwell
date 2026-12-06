import SwiftData
import XCTest
@testable import Dawnwell

final class CSVImportTests: XCTestCase {
    private let today = "2026-12-06"
    private var container: ModelContainer!
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    private func parse(_ text: String, order: CSVImport.DateOrder? = nil, unit: WeightUnit = .kg,
                       defaultOrder: CSVImport.DateOrder = .dayFirst) throws -> CSVImport.Result {
        try CSVImport.parse(text, order: order, defaultOrder: defaultOrder, profileUnit: unit, today: today, calendar: cal)
    }

    // MARK: CSV text

    func testQuotesBreaksAndDelimiters() {
        XCTAssertEqual(CSVImport.rows("a,b\n\"x, y\",\"he said \"\"hi\"\"\"\n"), [["a", "b"], ["x, y", "he said \"hi\""]])
        XCTAssertEqual(CSVImport.rows("a;b\r\n1;2\r\n"), [["a", "b"], ["1", "2"]])
        XCTAssertEqual(CSVImport.rows("a\tb\n1\t2"), [["a", "b"], ["1", "2"]])
        XCTAssertEqual(CSVImport.rows("\u{FEFF}a,b\n1,2"), [["a", "b"], ["1", "2"]])
        XCTAssertEqual(CSVImport.rows("a,b\n\"line\nbreak\",2"), [["a", "b"], ["line\nbreak", "2"]])
        XCTAssertEqual(CSVImport.rows("a,b\n\n1,2\n"), [["a", "b"], ["1", "2"]], "blank lines are dropped")
    }

    // MARK: Columns

    func testASimpleSheet() throws {
        let r = try parse("Date,Weight,Tablet\n2026-11-01,92.4,yes\n2026-11-02,92.1,\n")
        XCTAssertEqual(r.days, [CSVImport.Day(day: "2026-11-01", tablet: .taken, weight: 92.4),
                                CSVImport.Day(day: "2026-11-02", tablet: .none, weight: 92.1)])
        XCTAssertEqual(r.columns, CSVImport.Columns(tablet: true, weight: true, water: false, protein: false))
        XCTAssertEqual(r.skippedRows, 0)
    }

    func testRussianHeadersAndSemicolons() throws {
        let r = try parse("Дата;Вес;Таблетка;Вода;Белок\n01.11.2026;92,4;да;6;80\n02.11.2026;;пропуск;;\n")
        XCTAssertEqual(r.days.count, 2)
        XCTAssertEqual(r.days[0], CSVImport.Day(day: "2026-11-01", tablet: .taken, weight: 92.4, water: 6, protein: 80))
        XCTAssertEqual(r.days[1].tablet, .skipped)
    }

    func testDawnwellsOwnExportComesBack() throws {
        let text = "date,tablet_taken_at,tablet_skipped,protein_g,water_glasses,fiber_g,strength,food_noise,weight_lb,symptoms\r\n"
            + "2026-11-03,2026-11-03T08:00:00Z,,75,6,20,0,3,200.5,\r\n"
            + "2026-11-04,,yes,,,,,,,\r\n"
        let r = try parse(text, unit: .lb)
        XCTAssertEqual(r.days[0], CSVImport.Day(day: "2026-11-03", tablet: .taken, weight: 200.5, water: 6, protein: 75))
        XCTAssertEqual(r.days[1].tablet, .skipped)
        XCTAssertEqual(r.unit, .lb)
    }

    func testNoDateOrNoKnownColumnIsRefused() {
        XCTAssertThrowsError(try parse("Weight,Tablet\n90,yes\n")) { XCTAssertEqual($0 as? CSVImport.Failure, .noDateColumn) }
        XCTAssertThrowsError(try parse("Date,Mood\n2026-11-01,good\n")) { XCTAssertEqual($0 as? CSVImport.Failure, .noKnownColumns) }
        XCTAssertThrowsError(try parse("Date,Weight\n")) { XCTAssertEqual($0 as? CSVImport.Failure, .empty) }
        XCTAssertThrowsError(try parse("Date,Weight\nsoon,90\n")) { XCTAssertEqual($0 as? CSVImport.Failure, .noUsableRows) }
    }

    func testAFileOverTheLimitIsRefused() {
        let big = "Date,Weight\n" + String(repeating: "2026-11-01,90\n", count: CSVImport.maxBytes / 14 + 10)
        XCTAssertThrowsError(try parse(big)) { XCTAssertEqual($0 as? CSVImport.Failure, .tooBig) }
    }

    // MARK: Dates

    func testDayFirstIsSettledByTheFile() throws {
        let r = try parse("Date,Weight\n25/11/2026,90\n03/11/2026,91\n", defaultOrder: .monthFirst)
        XCTAssertEqual(r.order, .dayFirst)
        XCTAssertFalse(r.orderIsGuess)
        XCTAssertEqual(r.days.map(\.day), ["2026-11-03", "2026-11-25"])
    }

    func testMonthFirstIsSettledByTheFile() throws {
        let r = try parse("Date,Weight\n11/25/2026,90\n11/03/2026,91\n", defaultOrder: .dayFirst)
        XCTAssertEqual(r.order, .monthFirst)
        XCTAssertEqual(r.days.map(\.day), ["2026-11-03", "2026-11-25"])
    }

    func testAnAmbiguousFileUsesTheDefaultAndSaysSo() throws {
        let text = "Date,Weight\n03/11/2026,90\n04/11/2026,89\n"
        let a = try parse(text, defaultOrder: .dayFirst)
        XCTAssertEqual(a.days.map(\.day), ["2026-11-03", "2026-11-04"])
        XCTAssertTrue(a.orderIsGuess)
        let b = try parse(text, order: .monthFirst)
        XCTAssertEqual(b.days.map(\.day), ["2026-03-11", "2026-04-11"])
        XCTAssertFalse(b.orderIsGuess, "an explicit choice is not a guess")
    }

    func testDateShapes() {
        func key(_ s: String, _ o: CSVImport.DateOrder = .dayFirst) -> String? { CSVImport.dayKey(s, order: o, today: today, calendar: cal) }
        XCTAssertEqual(key("2026-11-05"), "2026-11-05")
        XCTAssertEqual(key("2026-11-05T08:30:00Z"), "2026-11-05")
        XCTAssertEqual(key("2026-11-05 08:30"), "2026-11-05")
        XCTAssertEqual(key("2026/11/05"), "2026-11-05")
        XCTAssertEqual(key("5.11.26"), "2026-11-05")
        XCTAssertEqual(key("5-11-2026"), "2026-11-05")
        XCTAssertNil(key("2026-02-30"), "not a day")
        XCTAssertNil(key("31/02/2026"))
        XCTAssertNil(key("2026-12-07"), "tomorrow")
        XCTAssertNil(key("1999-12-31"))
        XCTAssertNil(key("1900-01-01"))
        XCTAssertNil(key("yesterday"))
        XCTAssertEqual(key("2026-12-06"), "2026-12-06", "today is allowed")
    }

    func testFutureAndBadRowsAreCounted() throws {
        let r = try parse("Date,Weight\n2026-11-01,90\n2027-01-01,89\nnope,88\n,87\n")
        XCTAssertEqual(r.days.map(\.day), ["2026-11-01"])
        XCTAssertEqual(r.skippedRows, 3)
    }

    // MARK: Cells

    func testTabletCells() {
        for yes in ["1", "yes", "Y", "x", "✓", "✔", "да", "ja", "True", "08:00", "2026-11-03T08:00:00Z"] {
            XCTAssertEqual(CSVImport.tablet(yes), .taken, yes)
        }
        for skip in ["skipped", "Пропуск", "missed"] { XCTAssertEqual(CSVImport.tablet(skip), .skipped, skip) }
        for none in ["", " ", "no", "0", "-", "maybe", "7 mg"] { XCTAssertNil(CSVImport.tablet(none), none) }
    }

    func testWeightsConvertAndAreRangeChecked() {
        XCTAssertEqual(CSVImport.weight("92,4", from: nil, to: .kg), 92.4)
        XCTAssertEqual(CSVImport.weight("92.4 kg", from: nil, to: .kg), 92.4)
        XCTAssertEqual(CSVImport.weight("200 lb", from: .lb, to: .kg), 90.7)
        XCTAssertEqual(CSVImport.weight("90", from: .kg, to: .lb), 198.4)
        XCTAssertNil(CSVImport.weight("9", from: nil, to: .kg), "too light for a person")
        XCTAssertNil(CSVImport.weight("900", from: nil, to: .kg), "too heavy")
        XCTAssertNil(CSVImport.weight("-5", from: nil, to: .kg))
        XCTAssertNil(CSVImport.weight("abc", from: nil, to: .kg))
        XCTAssertNil(CSVImport.weight("", from: nil, to: .kg))
        XCTAssertNil(CSVImport.weight("nan", from: nil, to: .kg))
    }

    func testGlassesAndGrams() {
        XCTAssertEqual(CSVImport.whole("6", max: 40), 6)
        XCTAssertEqual(CSVImport.whole("72,5 g", max: 500), 73)
        XCTAssertNil(CSVImport.whole("0", max: 40))
        XCTAssertNil(CSVImport.whole("9999", max: 500))
        XCTAssertNil(CSVImport.whole("", max: 40))
    }

    func testTheSameDayTwiceIsMergedWithoutLosingATablet() throws {
        let r = try parse("Date,Tablet,Water\n2026-11-01,skipped,2\n2026-11-01,yes,5\n")
        XCTAssertEqual(r.days, [CSVImport.Day(day: "2026-11-01", tablet: .taken, weight: nil, water: 5, protein: nil)])
    }

    func testAFormulaOrScriptInACellIsJustIgnored() throws {
        let r = try parse("Date,Weight,Tablet\n2026-11-01,=CMD|' /C calc'!A0,<script>alert(1)</script>\n2026-11-02,90,yes\n")
        XCTAssertEqual(r.days.map(\.day), ["2026-11-02"])
    }

    // MARK: Writing

    @MainActor
    private func repo() throws -> Repository {
        container = try Persistence.makeContainer(inMemory: true)
        return Repository(context: container.mainContext)
    }

    @MainActor
    func testImportAddsOnlyWhereNothingIsLogged() throws {
        let repo = try repo()
        let p = repo.profile()
        p.doseHour = 8; p.doseMinute = 0
        repo.updateDay("2026-11-01") { $0.skipped = true; $0.water = 3 }
        repo.logWeight(95, day: "2026-11-01")
        let summary = repo.importDays([
            CSVImport.Day(day: "2026-11-01", tablet: .taken, weight: 90, water: 6, protein: 70),
            CSVImport.Day(day: "2026-11-02", tablet: .taken, weight: 89.5, water: 5, protein: 60),
        ], profile: p)
        XCTAssertEqual(summary.tablets, 1)
        XCTAssertEqual(summary.weights, 1)
        XCTAssertEqual(summary.water, 1)
        XCTAssertEqual(summary.protein, 2, "the 1st had no food, so protein comes in there too")
        XCTAssertEqual(summary.kept, 3, "tablet, weight and water of the 1st were already logged")
        let first = repo.existingDay("2026-11-01")
        XCTAssertTrue(first?.skipped == true && first?.takenAt == nil, "the existing answer stays")
        XCTAssertEqual(first?.water, 3)
        XCTAssertEqual(repo.snapshot().weights.first { $0.day == "2026-11-01" }?.value, 95)
        let second = repo.existingDay("2026-11-02")
        XCTAssertNotNil(second?.takenAt)
        XCTAssertEqual(second?.water, 5)
    }

    @MainActor
    func testImportingTwiceAddsNothingTheSecondTime() throws {
        let repo = try repo()
        let p = repo.profile()
        let days = [CSVImport.Day(day: "2026-11-02", tablet: .taken, weight: 89.5, water: 5, protein: 60)]
        XCTAssertEqual(repo.importDays(days, profile: p).total, 4)
        let again = repo.importDays(days, profile: p)
        XCTAssertEqual(again.total, 0)
        XCTAssertEqual(again.kept, 4)
        XCTAssertEqual(repo.snapshot().foods.count, 1)
        XCTAssertEqual(repo.snapshot().weights.count, 1)
    }

    @MainActor
    func testAnEmptyImportChangesNothing() throws {
        let repo = try repo()
        XCTAssertEqual(repo.importDays([], profile: repo.profile()), CSVImportSummary())
    }

    @MainActor
    func testImportKeepsACopyOfTheDataFirst() throws {
        let repo = try repo()
        repo.profile().onboarded = true
        repo.updateDay("2026-11-10") { $0.water = 7 }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let copies = LocalCopies(directory: dir)
        let summary = try DataSafety.importSpreadsheet([CSVImport.Day(day: "2026-11-02", tablet: .taken, weight: 89.5)], repo: repo, copies: copies)
        XCTAssertEqual(summary.total, 2)
        let list = copies.list()
        XCTAssertEqual(list.map(\.reason), [.beforeImport])
        let saved = try copies.read(list[0])
        XCTAssertEqual(saved.days.map(\.day), ["2026-11-10"], "the copy is what the data was before: no imported day in it")
        XCTAssertEqual(saved.days.first?.water, 7)
        XCTAssertTrue(saved.weights.isEmpty)
        XCTAssertEqual(repo.existingDay("2026-11-10")?.water, 7)
    }

    @MainActor
    func testNothingIsImportedWhenTheCopyCannotBeMade() throws {
        let repo = try repo()
        repo.profile().onboarded = true
        repo.updateDay("2026-11-10") { $0.water = 7 }
        // A file where the folder should be: the copy cannot be written.
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("x".utf8).write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let copies = LocalCopies(directory: blocker.appendingPathComponent("copies", isDirectory: true))
        XCTAssertThrowsError(try DataSafety.importSpreadsheet([CSVImport.Day(day: "2026-11-02", tablet: .taken)], repo: repo, copies: copies))
        XCTAssertNil(repo.existingDay("2026-11-02"))
    }
}
