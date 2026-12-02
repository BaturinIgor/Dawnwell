import Foundation

/// Where today's tablet stands. Pure, so it can be tested with any clock.
enum TabletState: Equatable {
    /// Not logged yet. `overdue` once two hours have passed since the usual time.
    case pending(overdue: Bool)
    case skipped
    /// Logged, still inside the empty-stomach wait.
    case waiting(until: Date)
    /// Logged and the wait is over.
    case clear

    static let overdueAfter: TimeInterval = 2 * 3600

    static func of(takenAt: Date?, skipped: Bool, waitMinutes: Int, doseHour: Int, doseMinute: Int,
                   now: Date, calendar: Calendar = .current) -> TabletState {
        if let takenAt {
            let until = takenAt.addingTimeInterval(TimeInterval(waitMinutes * 60))
            return now < until ? .waiting(until: until) : .clear
        }
        if skipped { return .skipped }
        let due = calendar.date(bySettingHour: doseHour, minute: doseMinute, second: 0, of: now) ?? now
        return .pending(overdue: now.timeIntervalSince(due) > overdueAfter)
    }
}
