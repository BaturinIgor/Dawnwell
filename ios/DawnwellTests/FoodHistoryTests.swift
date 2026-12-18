import SwiftData
import XCTest
@testable import Dawnwell

@MainActor
final class FoodHistoryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_000_000)       // 2026-11-30 or so
    private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
    private func row(_ name: String, _ protein: Int, _ days: Double) -> FoodHistory.Row {
        FoodHistory.Row(name: name, protein: protein, at: ago(days))
    }

    func testOnlyRepeatedMealsAreUsual() {
        let u = FoodHistory.usuals([row("Oatmeal and berries", 8, 1), row("Oatmeal and berries", 8, 3), row("Soup", 5, 2)], now: now)
        XCTAssertEqual(u.map(\.name), ["Oatmeal and berries"])
        XCTAssertEqual(u.first?.times, 2)
    }

    func testMostOftenFirstThenMostRecent() {
        let rows = [row("A", 10, 5), row("A", 10, 6), row("A", 10, 7),
                    row("B", 20, 1), row("B", 20, 2),
                    row("C", 30, 3), row("C", 30, 4)]
        XCTAssertEqual(FoodHistory.usuals(rows, now: now).map(\.name), ["A", "B", "C"], "A has three, B is more recent than C")
    }

    func testSpellingAndCaseCountAsTheSameMeal() {
        let u = FoodHistory.usuals([row("Greek yogurt", 17, 3), row(" greek yogurt ", 17, 1)], now: now)
        XCTAssertEqual(u.count, 1)
        XCTAssertEqual(u.first?.name, "greek yogurt", "the latest spelling is kept")
    }

    func testTheLatestGramsWin() {
        let u = FoodHistory.usuals([row("Shake", 20, 5), row("Shake", 30, 1)], now: now)
        XCTAssertEqual(u.first?.protein, 30)
    }

    func testOldAndFutureEntriesAreIgnored() {
        let u = FoodHistory.usuals([row("Old", 5, 90), row("Old", 5, 100), row("Soon", 5, -2), row("Soon", 5, -3)], now: now)
        XCTAssertTrue(u.isEmpty)
    }

    func testSpreadsheetTotalsAndEmptyNamesAreSkipped() {
        let u = FoodHistory.usuals([row(CSVImport.proteinName, 60, 2), row(CSVImport.proteinName, 70, 3), row("  ", 5, 1), row("", 5, 2)], now: now)
        XCTAssertTrue(u.isEmpty)
    }

    func testTheListIsCapped() {
        var rows: [FoodHistory.Row] = []
        for n in 0..<10 { rows += [row("Meal \(n)", 5, 1), row("Meal \(n)", 5, 2)] }
        XCTAssertEqual(FoodHistory.usuals(rows, now: now, limit: 4).count, 4)
    }

    func testChipsStartWithUsualFoodsAndFillUpFromTheCatalog() {
        let usual = [FoodHistory.Usual(name: "Oatmeal", protein: 8, times: 5)]
        let chips = FoodHistory.chips(usual, count: 4)
        XCTAssertEqual(chips.count, 4)
        XCTAssertEqual(chips.first?.name, "Oatmeal")
        XCTAssertEqual(chips.first?.protein, 8)
        XCTAssertEqual(Set(chips.map { $0.name.lowercased() }).count, 4, "no food twice")
    }

    func testChipsWithoutHistoryAreTheCatalogQuickFoods() {
        XCTAssertEqual(FoodHistory.chips([], count: 4).map(\.name), Catalog.quickFoods.map(\.name))
    }

    func testAUsualThatIsAlsoACatalogFoodIsNotRepeated() {
        let usual = [FoodHistory.Usual(name: "eggs", protein: 12, times: 4)]
        let names = FoodHistory.chips(usual, count: 4).map { $0.name.lowercased() }
        XCTAssertEqual(names.filter { $0 == "eggs" }.count, 1)
    }

    func testAddingUsualsWritesEntriesWithTheirNameAndGrams() throws {
        let container = try Persistence.makeContainer(inMemory: true)
        let repo = Repository(context: container.mainContext)
        let usual = FoodHistory.Usual(name: "Oatmeal and berries", protein: 8, times: 3)
        repo.addFoods([], usual: [usual], custom: nil, meal: .breakfast, day: "2026-12-10")
        let saved = repo.foods("2026-12-10")
        XCTAssertEqual(saved.map(\.name), ["Oatmeal and berries"])
        XCTAssertEqual(saved.first?.protein, 8)
        XCTAssertEqual(saved.first?.meal, .breakfast)
    }
}
