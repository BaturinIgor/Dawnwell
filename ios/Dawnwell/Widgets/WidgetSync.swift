import Foundation
import SwiftData
import WidgetKit

extension WidgetSnapshot {
    /// Today's numbers and the last 7 days from the user's own data. Pure, so it can be tested.
    static func make(from s: Snapshot, isPlus: Bool, now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot {
        let today = DayKey.of(now, calendar: calendar)
        let p = s.profile
        let day = s.days.filter { $0.day == today }.max { $0.updatedAt < $1.updatedAt }
        let takenDays = Set(s.days.filter { $0.takenAt != nil }.map(\.day))
        let week = WeekSummary.make(from: s, today: now, calendar: calendar).now
        return WidgetSnapshot(
            updatedAt: now,
            onboarded: p?.onboarded ?? false,
            day: today,
            takenAt: day?.takenAt,
            skipped: day?.skipped ?? false,
            waitMinutes: p?.waitMinutes ?? 30,
            doseHour: p?.doseHour ?? 7,
            doseMinute: p?.doseMinute ?? 0,
            streak: Logic.streak(takenDays: takenDays, today: now, calendar: calendar),
            protein: s.foods.filter { $0.day == today }.reduce(0) { $0 + $1.protein },
            proteinTarget: p?.proteinTarget ?? 100,
            water: day?.water ?? 0,
            waterTarget: p?.waterTarget ?? 8,
            isPlus: isPlus,
            week: Week(trackedDays: week.trackedDays, taken: week.taken,
                       proteinHitDays: week.proteinHitDays, waterHitDays: week.waterHitDays))
    }
}

/// Keeps the widgets' copy of today up to date: after every save, when the app comes and goes,
/// and when Plus changes. Also answers the widget's "I took it".
@MainActor
enum WidgetSync {
    private static var container: ModelContainer?
    private static var observer: NSObjectProtocol?
    private static var pending: Task<Void, Never>?

    static func start(container: ModelContainer?) {
        guard !Persistence.isRunningTests, let container else { return }
        self.container = container
        observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            Task { @MainActor in refreshSoon() }
        }
        TakeTabletIntent.handler = { source in
            _ = QuickLog.tablet(from: QuickLog.From(rawValue: source) ?? .widget)
            refresh()
        }
        refresh()
    }

    /// Several saves in a row write the copy once.
    static func refreshSoon() {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            refresh()
        }
    }

    static func refresh(now: Date = Date()) {
        guard let container else { return }
        let snapshot = Repository(context: container.mainContext).snapshot()
        let copy = WidgetSnapshot.make(from: snapshot, isPlus: PlusStore.shared.isPlus, now: now)
        guard copy.save() else { return }
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
    }
}
