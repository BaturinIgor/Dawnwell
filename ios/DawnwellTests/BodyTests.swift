import SwiftData
import XCTest
@testable import Dawnwell

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()
private let today = DateComponents(calendar: cal, year: 2026, month: 12, day: 3, hour: 12).date!
private func at(_ i: Int) -> Date { cal.date(byAdding: .day, value: -i, to: today)! }
private func key(_ i: Int) -> String { DayKey.of(at(i), calendar: cal) }

final class BodyTests: XCTestCase {
    func testDaysSinceLastBowelMovement() {
        let day = { (i: Int, b: Int?) in
            Snapshot.DayData(day: key(i), takenAt: nil, skipped: false, water: 0, fiber: 0, foodNoise: nil, strength: 0, updatedAt: at(i), bowel: b)
        }
        XCTAssertNil(Bowel.daysSinceLast([day(1, nil), day(2, 0)], today: today, calendar: cal), "never logged")
        XCTAssertEqual(Bowel.daysSinceLast([day(5, 1), day(3, 2), day(1, 0)], today: today, calendar: cal), 3)
        XCTAssertEqual(Bowel.daysSinceLast([day(0, 1)], today: today, calendar: cal), 0)
    }

    func testMeasurementsOnePerDayLatestWinsAndChange() {
        let m = { (i: Int, kind: String, v: Double, h: Double) in Snapshot.MeasureData(day: key(i), kind: kind, value: v, at: at(i).addingTimeInterval(h)) }
        let s = BodyStats.make(from: [m(20, "waist", 100, 0), m(10, "waist", 97, 0), m(10, "waist", 96, 60), m(5, "hips", 110, 0)])
        XCTAssertEqual(s.parts.map(\.part), [.waist, .hips])
        XCTAssertEqual(s.parts[0].latest, 96)
        XCTAssertEqual(s.parts[0].change, -4)
        XCTAssertNil(s.parts[1].change, "one entry has no change yet")
    }

    func testLengthsAreStoredInCentimetres() {
        XCTAssertEqual(Length.store(40, .lb), 101.6, accuracy: 0.001)
        XCTAssertEqual(Length.show(101.6, .lb), 40, accuracy: 0.001)
        XCTAssertEqual(Length.store(96, .kg), 96)
        XCTAssertEqual(Length.unit(for: .lb), "in")
    }

    func testWeightTrendPaceAndAverage() {
        // Down 0.5 a day for 3 weeks: 3.5 a week.
        let w = (0...21).reversed().map { ProgressStats.WeightPoint(day: key($0), value: 90 - Double(21 - $0) * 0.5) }
        let t = WeightTrend.make(weights: w, goal: 70, today: today, calendar: cal)
        XCTAssertEqual(t.perWeek ?? 0, -3.5, accuracy: 0.01)
        XCTAssertEqual(t.toGoal ?? 0, 9.5, accuracy: 0.01)
        XCTAssertEqual(t.points.last?.average ?? 0, 81, accuracy: 0.01, "7-day average of 82.5…79.5")
        XCTAssertNil(WeightTrend.make(weights: Array(w.suffix(3)), goal: nil, today: today, calendar: cal).perWeek, "under a week is no pace")
    }
}

@MainActor
final class BodyStoreTests: XCTestCase {
    func testV1StoreOpensAsV2WithEveryRow() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dw-mig-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let v1 = Schema(versionedSchema: SchemaV1.self)
            let c = try ModelContainer(for: v1, configurations: [ModelConfiguration(schema: v1, url: url, cloudKitDatabase: .none)])
            let day = SchemaV1.DayLog(day: "2026-10-15")
            day.water = 6
            day.takenAt = Date()
            c.mainContext.insert(day)
            c.mainContext.insert(SchemaV1.WeightEntry(day: "2026-10-15", value: 92.4))
            c.mainContext.insert(SchemaV1.DoseChange(label: "1.5 mg daily", from: "2026-10-15"))
            try c.mainContext.save()
        }
        let v2 = Schema(versionedSchema: SchemaV2.self)
        let c = try ModelContainer(for: v2, migrationPlan: DawnwellMigrationPlan.self,
                                   configurations: [ModelConfiguration(schema: v2, url: url, cloudKitDatabase: .none)])
        let repo = Repository(context: c.mainContext)
        let day = repo.existingDay("2026-10-15")
        XCTAssertEqual(day?.water, 6)
        XCTAssertNotNil(day?.takenAt)
        XCTAssertNil(day?.bowel, "new field starts empty")
        XCTAssertEqual(repo.snapshot().weights.first?.value, 92.4)
        XCTAssertEqual(repo.doseHistory().first?.label, "1.5 mg daily")
        repo.setBowel(2, day: "2026-10-15")
        XCTAssertEqual(repo.existingDay("2026-10-15")?.bowel, 2)
    }

    func testMeasuresAndPhotos() throws {
        let c = try Persistence.makeContainer(inMemory: true)
        let repo = Repository(context: c.mainContext)
        repo.logMeasure(.waist, centimetres: 98, day: "2026-12-01")
        repo.logMeasure(.waist, centimetres: 97, day: "2026-12-01")
        repo.logMeasure(.hips, centimetres: -1, day: "2026-12-01")
        XCTAssertEqual(repo.snapshot().measures?.map(\.value), [97])
        repo.addPhoto(Data([1, 2, 3]), day: "2026-12-01")
        repo.addPhoto(Data(), day: "2026-12-01")
        XCTAssertEqual(try c.mainContext.fetchCount(FetchDescriptor<ProgressPhoto>()), 1)
    }

    func testRestoreKeepsPhotosAndOldFilesKeepMeasures() throws {
        let c = try Persistence.makeContainer(inMemory: true)
        let repo = Repository(context: c.mainContext)
        repo.logMeasure(.waist, centimetres: 97, day: "2026-12-01")
        repo.addPhoto(Data([1]), day: "2026-12-01")
        repo.setBowel(1, day: "2026-12-01")
        var old = repo.snapshot()
        XCTAssertEqual(old.days.first?.bowel, 1)
        old.measures = nil  // a file from before 1.3
        try repo.replaceAll(with: old)
        XCTAssertEqual(repo.snapshot().measures?.count, 1, "measurements kept when the file has none")
        XCTAssertEqual(try c.mainContext.fetchCount(FetchDescriptor<ProgressPhoto>()), 1, "a restore never removes photos")
        XCTAssertEqual(repo.existingDay("2026-12-01")?.bowel, 1)
    }

    func testBackupRoundTripAndOldFilesStillRead() throws {
        let s = Snapshot(profile: nil, days: [.init(day: "2026-12-01", takenAt: nil, skipped: false, water: 1, fiber: 0, foodNoise: nil,
                                                     strength: 0, updatedAt: Date(timeIntervalSince1970: 0), bowel: 2)],
                         foods: [], symptoms: [], weights: [], doses: [],
                         measures: [.init(day: "2026-12-01", kind: "waist", value: 97, at: Date(timeIntervalSince1970: 0))])
        XCTAssertEqual(try BackupFile.decode(BackupFile.encode(s)).data, s)
        let v2 = #"{"format":"dawnwell-backup","formatVersion":2,"exportedAt":"2026-11-01T00:00:00Z","data":{"days":[{"day":"2026-10-15","skipped":false,"water":3,"fiber":0,"strength":0,"updatedAt":"2026-10-15T00:00:00Z"}],"foods":[],"symptoms":[],"weights":[],"doses":[]}}"#
        let file = try BackupFile.decode(Data(v2.utf8))
        XCTAssertEqual(file.data.days.first?.water, 3)
        XCTAssertNil(file.data.days.first?.bowel)
        XCTAssertNil(file.data.measures)
    }
}

final class HealthExportTests: XCTestCase {
    private func snap(unit: String = "kg", weights: [Snapshot.WeightData] = [], days: [Snapshot.DayData] = [], foods: [Snapshot.FoodData] = []) -> Snapshot {
        Snapshot(profile: .init(createdAt: at(30), onboarded: true, medication: "oral-semaglutide", doseLabel: "", doseHour: 7, doseMinute: 0,
                                waitMinutes: 30, proteinTarget: 90, fiberTarget: 25, waterTarget: 8, weightUnit: unit, startWeight: nil,
                                goalWeight: nil, tabletsLeft: nil, remindTablet: true, remindWaitOver: true, remindProtein: true,
                                remindRefill: false, questions: ""),
                 days: days, foods: foods, symptoms: [], weights: weights, doses: [])
    }
    private func day(_ i: Int, water: Int) -> Snapshot.DayData {
        .init(day: key(i), takenAt: nil, skipped: false, water: water, fiber: 0, foodNoise: nil, strength: 0, updatedAt: at(i))
    }

    func testDailyValuesInHealthUnitsAndOnlyChanges() {
        let s = snap(unit: "lb", weights: [.init(day: key(1), value: 200, at: at(1)), .init(day: key(1), value: 198.4, at: at(1).addingTimeInterval(60))],
                     days: [day(1, water: 6), day(2, water: 0)],
                     foods: [.init(day: key(1), name: "Eggs", protein: 12, meal: "breakfast", at: at(1)),
                             .init(day: key(1), name: "Shake", protein: 25, meal: "snack", at: at(1))])
        let w = HealthExport.writes(from: s, written: [:], today: today, calendar: cal)
        XCTAssertEqual(w.map(\.kind), [.protein, .water, .weight])
        XCTAssertEqual(w.first { $0.kind == .weight }?.value ?? 0, 89.99, accuracy: 0.01, "latest of the day, in kg")
        XCTAssertEqual(w.first { $0.kind == .water }?.value, 1500)
        XCTAssertEqual(w.first { $0.kind == .protein }?.value, 37)
        let done = Dictionary(uniqueKeysWithValues: w.map { ($0.syncID, $0.value) })
        XCTAssertTrue(HealthExport.writes(from: s, written: done, today: today, calendar: cal).isEmpty, "nothing changed")
    }

    func testRemovedDayIsTakenOutAndOldDaysAreLeftAlone() {
        let written = ["dawnwell-water-\(key(2))": 500.0, "dawnwell-water-\(key(40))": 500.0]
        let w = HealthExport.writes(from: snap(), written: written, today: today, calendar: cal)
        XCTAssertEqual(w, [.init(kind: .water, day: key(2), value: 0)])
        XCTAssertEqual(Array(HealthExport.pruned(written, today: today, calendar: cal).keys), ["dawnwell-water-\(key(2))"])
        XCTAssertNil(HealthExport.parse("other-water-2026-12-01"))
    }
}

final class ReportChartsTests: XCTestCase {
    func testChartsFollowTheRangeAndRender() {
        let s = Snapshot(profile: nil,
                         days: [.init(day: key(1), takenAt: at(1), skipped: false, water: 0, fiber: 0, foodNoise: nil, strength: 0, updatedAt: at(1)),
                                .init(day: key(2), takenAt: nil, skipped: true, water: 0, fiber: 0, foodNoise: nil, strength: 0, updatedAt: at(2))],
                         foods: [.init(day: key(1), name: "Eggs", protein: 20, meal: "breakfast", at: at(1)),
                                 .init(day: key(40), name: "Old", protein: 50, meal: "lunch", at: at(40))],
                         symptoms: [], weights: [.init(day: key(5), value: 92, at: at(5)), .init(day: key(0), value: 90, at: at(0)),
                                                 .init(day: key(50), value: 99, at: at(50))], doses: [])
        let c = ReportCharts.make(from: s, span: 30, today: today, calendar: cal)
        XCTAssertEqual(c.days.count, 30)
        XCTAssertEqual(c.days.last, key(0))
        XCTAssertEqual(c.weights.map(\.value), [92, 90], "outside the range is left out")
        XCTAssertEqual(c.tablets.suffix(3), [.skipped, .taken, .none])
        XCTAssertEqual(c.protein.reduce(0, +), 20)
        XCTAssertTrue(c.hasAnything)
        let summary = VisitSummary.make(from: s, today: today, calendar: cal)
        let plain = ReportPDF.render(summary)
        let withCharts = ReportPDF.render(summary, charts: c)
        XCTAssertGreaterThan(withCharts.count, plain.count, "the charts page is added")
    }
}
