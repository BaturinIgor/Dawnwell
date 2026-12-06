import SwiftData
import XCTest
@testable import Dawnwell

@MainActor
final class EarlierMedicineTests: XCTestCase {
    private var container: ModelContainer!
    private var repo: Repository!

    override func setUp() async throws {
        container = try Persistence.makeContainer(inMemory: true)
        repo = Repository(context: container.mainContext)
    }

    private let injection = (from: "2026-08-01", label: "Ozempic · 1 mg weekly")
    private let tablet = (from: "2026-10-05", label: "7 mg daily")

    func testLabelIsBuiltFromWhatTheUserTyped() {
        XCTAssertEqual(EarlierMedicine.label(name: "Ozempic", dose: "1 mg", frequency: .weekly), "Ozempic · 1 mg weekly")
        XCTAssertEqual(EarlierMedicine.label(name: "  My brand ", dose: " 0.5 mg ", frequency: .daily), "My brand · 0.5 mg daily")
        XCTAssertNil(EarlierMedicine.label(name: "", dose: "1 mg", frequency: .weekly))
        XCTAssertNil(EarlierMedicine.label(name: "Ozempic", dose: "   ", frequency: .weekly))
    }

    func testATypedSeparatorCannotMakeATabletDoseLookEarlierOrTheOtherWayRound() {
        let label = EarlierMedicine.label(name: "A · B", dose: "1 · 2 mg", frequency: .weekly)
        XCTAssertEqual(label, "A B · 1 2 mg weekly")
        XCTAssertEqual(label?.components(separatedBy: EarlierMedicine.separator).count, 2)
        XCTAssertFalse(EarlierMedicine.isEarlier("7 mg daily"))
        XCTAssertTrue(EarlierMedicine.isEarlier("Ozempic · 1 mg weekly"))
    }

    func testLongOrMultilineTextIsCutToOneLine() {
        let name = String(repeating: "x", count: 200)
        XCTAssertEqual(EarlierMedicine.name(of: EarlierMedicine.label(name: name, dose: "1\nmg", frequency: .weekly)!)?.count, EarlierMedicine.maxLength)
        XCTAssertFalse(EarlierMedicine.label(name: "A", dose: "1\nmg", frequency: .weekly)!.contains("\n"))
    }

    func testNameOfALabel() {
        XCTAssertEqual(EarlierMedicine.name(of: "Wegovy · 2.4 mg weekly"), "Wegovy")
        XCTAssertNil(EarlierMedicine.name(of: "7 mg daily"))
    }

    func testTabletDaysStartWhereTheTabletsStart() {
        let doses = [injection, tablet]
        let days = ["2026-09-30", "2026-10-04", "2026-10-05", "2026-10-06"]
        XCTAssertEqual(EarlierMedicine.tabletStart(doses), "2026-10-05")
        XCTAssertEqual(EarlierMedicine.tabletDays(days, doses: doses), ["2026-10-05", "2026-10-06"])
    }

    func testWithoutAnEarlierMedicineEveryDayStaysATabletDay() {
        let days = ["2026-09-30", "2026-10-05"]
        XCTAssertEqual(EarlierMedicine.tabletDays(days, doses: [tablet]), days)
        XCTAssertEqual(EarlierMedicine.tabletDays(days, doses: []), days)
    }

    func testOnlyAnEarlierMedicineMeansNoTabletDaysYet() {
        XCTAssertEqual(EarlierMedicine.tabletDays(["2026-09-30"], doses: [injection]), [])
        XCTAssertNil(EarlierMedicine.tabletStart([injection]))
    }

    func testWhichMedicineWasOnADay() {
        let doses = [injection, tablet]
        XCTAssertNil(EarlierMedicine.on("2026-07-31", doses: doses), "before any dose line")
        XCTAssertEqual(EarlierMedicine.on("2026-09-01", doses: doses), "Ozempic · 1 mg weekly")
        XCTAssertNil(EarlierMedicine.on("2026-10-05", doses: doses), "the switch day is a tablet day")
        XCTAssertNil(EarlierMedicine.on("2026-11-01", doses: doses))
    }

    func testAddingKeepsTheCurrentDoseAndShowsInTheHistory() {
        let p = repo.profile()
        p.doseLabel = "7 mg"
        XCTAssertTrue(repo.addEarlierMedicine(name: "Ozempic", dose: "1 mg", frequency: .weekly, from: "2026-08-01"))
        repo.addPastDose("7 mg", from: "2026-10-05")
        XCTAssertEqual(p.doseLabel, "7 mg")
        let s = repo.snapshot()
        XCTAssertEqual(s.doses.map(\.label).sorted(), ["7 mg daily", "Ozempic · 1 mg weekly"])
        let history = DoseHistory.make(from: s, today: DayKey.date("2026-11-01")!)
        XCTAssertEqual(history.periods.count, 2)
        XCTAssertTrue(CSVExport.make(from: s).first { $0.name.contains("doses") }!.text.contains("Ozempic · 1 mg weekly"))
    }

    func testBadInputAddsNothing() {
        XCTAssertFalse(repo.addEarlierMedicine(name: "", dose: "1 mg", frequency: .weekly, from: "2026-08-01"))
        XCTAssertFalse(repo.addEarlierMedicine(name: "Ozempic", dose: "", frequency: .weekly, from: "2026-08-01"))
        XCTAssertFalse(repo.addEarlierMedicine(name: "Ozempic", dose: "1 mg", frequency: .weekly, from: "not a day"))
        XCTAssertTrue(repo.snapshot().doses.isEmpty)
    }

    func testBackupKeepsEarlierMedicine() throws {
        repo.addEarlierMedicine(name: "Mounjaro", dose: "5 mg", frequency: .weekly, from: "2026-08-01")
        let s = repo.snapshot()
        let other = try Persistence.makeContainer(inMemory: true)
        let target = Repository(context: other.mainContext)
        try target.replaceAll(with: s)
        XCTAssertEqual(target.snapshot().doses.map(\.label), ["Mounjaro · 5 mg weekly"])
    }

    func testDoseLineEndingInWeeklyReadsAsWeekly() {
        XCTAssertEqual(Loc.doseDaily("Ozempic · 1 mg weekly"), "Ozempic · 1 mg weekly")
        XCTAssertEqual(Loc.doseDaily("7 mg daily"), "7 mg daily")
        XCTAssertEqual(Loc.doseDaily("7 mg"), "7 mg daily")
    }
}
