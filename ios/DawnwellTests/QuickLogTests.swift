import SwiftData
import XCTest
@testable import Dawnwell

@MainActor
final class QuickLogTests: XCTestCase {
    private var container: ModelContainer!
    private var repo: Repository!

    override func setUp() async throws {
        container = try Persistence.makeContainer(inMemory: true)
        repo = Repository(context: container.mainContext)
        QuickLog.container = container
    }

    override func tearDown() async throws {
        QuickLog.container = nil
    }

    private func onboard(wait: Int = 30, protein: Int = 100) {
        let p = repo.profile()
        p.onboarded = true
        p.waitMinutes = wait
        p.proteinTarget = protein
        repo.save()
    }

    func testNothingIsWrittenBeforeSetUp() {
        XCTAssertEqual(QuickLog.tablet(from: .siri), .notSetUp)
        XCTAssertEqual(QuickLog.protein(grams: 20, from: .siri), .notSetUp)
        XCTAssertNil(repo.existingDay(DayKey.today())?.takenAt)
        XCTAssertTrue(repo.foods(DayKey.today()).isEmpty)
        QuickLog.container = nil
        XCTAssertEqual(QuickLog.tablet(from: .siri), .notSetUp)
    }

    func testTabletLoggedOnceWithTheWait() {
        onboard(wait: 30)
        let now = Date()
        XCTAssertEqual(QuickLog.tablet(from: .siri, now: now), .logged(canEatAt: now.addingTimeInterval(30 * 60)))
        guard case .alreadyLogged(let at?) = QuickLog.tablet(from: .notification, now: now.addingTimeInterval(60)) else {
            return XCTFail("a second log must not count twice")
        }
        XCTAssertEqual(at.timeIntervalSince1970, now.timeIntervalSince1970, accuracy: 0.001)
    }

    func testNoWaitMeansNoEatTime() {
        onboard(wait: 0)
        XCTAssertEqual(QuickLog.tablet(from: .siri), .logged(canEatAt: nil))
    }

    func testTabletCountsOneOffThePack() {
        onboard()
        repo.profile().tabletsLeft = 10
        _ = QuickLog.tablet(from: .siri)
        _ = QuickLog.tablet(from: .siri)
        XCTAssertEqual(repo.profile().tabletsLeft, 9)
    }

    func testProteinAddsUpAndIsClamped() {
        onboard(protein: 90)
        XCTAssertEqual(QuickLog.protein(grams: 20, from: .siri), .added(today: 20, target: 90))
        XCTAssertEqual(QuickLog.protein(grams: 500, from: .siri), .added(today: 220, target: 90))
        XCTAssertEqual(repo.foods(DayKey.today()).map(\.name), ["Protein", "Protein"])
    }

    /// The intents Siri runs, end to end on the store.
    func testIntentsWriteToTheStore() async throws {
        onboard(protein: 100)
        _ = try await LogTabletIntent().perform()
        XCTAssertNotNil(repo.existingDay(DayKey.today())?.takenAt)
        var protein = AddProteinIntent()
        protein.grams = 25
        _ = try await protein.perform()
        XCTAssertEqual(repo.foods(DayKey.today()).reduce(0) { $0 + $1.protein }, 25)
    }

    func testWhatSiriSays() {
        XCTAssertEqual(QuickLogText.tablet(.logged(canEatAt: nil)), "Logged. Have a good day.")
        XCTAssertTrue(QuickLogText.tablet(.logged(canEatAt: Date())).hasPrefix("Logged. You can eat at "))
        XCTAssertEqual(QuickLogText.tablet(.alreadyLogged(at: nil)), "Already logged today.")
        XCTAssertEqual(QuickLogText.tablet(.notSetUp), "Open Dawnwell to set up your tablet first.")
        XCTAssertEqual(QuickLogText.protein(.added(today: 65, target: 100), added: 20), "Added 20 g. 65 of 100 g today.")
    }

    /// Siri phrases must name the app, or iOS drops them.
    func testEveryPhraseNamesTheApp() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Localization/en.json")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("Localization not reachable from the simulator") }
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let phrases = try XCTUnwrap(json["_AppShortcuts"] as? [String: String])
        XCTAssertEqual(phrases.count, 5)
        for (k, v) in phrases { XCTAssertTrue(k.contains("${applicationName}") && v.contains("${applicationName}"), k) }
    }
}
