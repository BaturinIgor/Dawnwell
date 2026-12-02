import Foundation
import SwiftData

/// Logging without opening a screen: the reminder's "I took it", Siri and Shortcuts widgets and the
/// Control Center button). Everything runs in the app's process on the store the app itself opened.
@MainActor
enum QuickLog {
    /// Set by the app at launch. Siri or a notification button can start the app in the background, before any view.
    static var container: ModelContainer?

    enum Tablet: Equatable {
        /// Logged now; `canEatAt` is nil when the tablet has no wait.
        case logged(canEatAt: Date?)
        case alreadyLogged(at: Date?)
        /// Onboarding isn't done, or the store couldn't be opened.
        case notSetUp
    }

    /// Where a log came from, for the `from` parameter of tablet_taken / entry_added.
    enum From: String { case notification, siri, widget, control }

    static func tablet(from: From, now: Date = Date()) -> Tablet {
        guard let container else { return .notSetUp }
        let repo = Repository(context: container.mainContext)
        let p = repo.profile()
        guard p.onboarded else { return .notSetUp }
        guard repo.logTabletTaken(at: now) else {
            return .alreadyLogged(at: repo.existingDay(DayKey.today())?.takenAt)
        }
        if !Persistence.isSandboxed {
            WaitActivityController.start(takenAt: now, waitMinutes: p.waitMinutes, medication: p.medication.label)
            Task { await ReminderScheduler.sync(repo: repo) }
        }
        Analytics.send(.tabletTaken, ["from": from.rawValue])
        return .logged(canEatAt: p.waitMinutes > 0 ? now.addingTimeInterval(TimeInterval(p.waitMinutes * 60)) : nil)
    }

    enum Protein: Equatable {
        case added(today: Int, target: Int)
        case notSetUp
    }

    /// Stored as a "Protein" food entry (English, shown through Loc.text like every food name).
    static let proteinEntryName = "Protein"
    static let proteinRange = 1...200

    static func protein(grams: Int, from: From, now: Date = Date()) -> Protein {
        guard let container else { return .notSetUp }
        let repo = Repository(context: container.mainContext)
        let p = repo.profile()
        guard p.onboarded else { return .notSetUp }
        let g = min(proteinRange.upperBound, max(proteinRange.lowerBound, grams))
        let key = DayKey.of(now)
        repo.addFoods([], custom: (proteinEntryName, g), meal: Meal.at(now), day: key, at: now)
        Analytics.send(.entryAdded, ["section": "meals", "from": from.rawValue])
        return .added(today: repo.foods(key).reduce(0) { $0 + $1.protein }, target: p.proteinTarget)
    }
}
