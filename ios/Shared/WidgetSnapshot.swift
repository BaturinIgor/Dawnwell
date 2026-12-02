import Foundation

/// What the widgets and the Control Center button show, written by the app after every change.
///
/// The store stays in the app's own container: widgets only ever read this small copy from the shared
/// App Group. It holds no medicine name and no weight, so nothing sensitive sits outside the app.
/// Compiled into both the app and the widget extension.
struct WidgetSnapshot: Codable, Equatable {
    static let appGroup = "group.com.dawnwell.app"
    /// A file, not shared UserDefaults: the widget process may keep defaults cached and miss the app's write.
    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("widget-snapshot.json")
    }

    struct Week: Codable, Equatable {
        /// Days of the last 7 that count (since the user started).
        var trackedDays: Int
        var taken: Int
        var proteinHitDays: Int
        var waterHitDays: Int
    }

    var updatedAt: Date
    var onboarded: Bool
    /// The day the numbers below belong to (`DayKey`).
    var day: String
    var takenAt: Date?
    var skipped: Bool
    var waitMinutes: Int
    var doseHour: Int
    var doseMinute: Int
    var streak: Int
    var protein: Int
    var proteinTarget: Int
    var water: Int
    var waterTarget: Int
    var isPlus: Bool
    var week: Week

    /// Shown in the widget gallery and before the app has written anything.
    static let placeholder = WidgetSnapshot(
        updatedAt: Date(), onboarded: true, day: DayKey.today(), takenAt: nil, skipped: false, waitMinutes: 30,
        doseHour: 7, doseMinute: 0, streak: 6, protein: 42, proteinTarget: 100, water: 4, waterTarget: 8,
        isPlus: true, week: Week(trackedDays: 7, taken: 6, proteinHitDays: 4, waterHitDays: 5))

    // MARK: Reading at a later time

    /// The snapshot as it stands at `now`: after midnight a new day starts with nothing logged.
    func current(now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot {
        let today = DayKey.of(now, calendar: calendar)
        guard day != today else { return self }
        var s = self
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)).map { DayKey.of($0, calendar: calendar) }
        // Today not logged yet doesn't break a streak; a missed yesterday does.
        s.streak = (day == yesterday && takenAt != nil) ? streak : 0
        s.day = today
        s.takenAt = nil
        s.skipped = false
        s.protein = 0
        s.water = 0
        return s
    }

    func tabletState(now: Date = Date(), calendar: Calendar = .current) -> TabletState {
        let s = current(now: now, calendar: calendar)
        return TabletState.of(takenAt: s.takenAt, skipped: s.skipped, waitMinutes: s.waitMinutes,
                              doseHour: s.doseHour, doseMinute: s.doseMinute, now: now, calendar: calendar)
    }

    /// When the widget should look again: the end of the wait, the overdue mark, or midnight.
    func nextChange(after now: Date, calendar: Calendar = .current) -> Date {
        var times: [Date] = []
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) { times.append(midnight) }
        switch tabletState(now: now, calendar: calendar) {
        case .waiting(let until): times.append(until)
        case .pending(overdue: false):
            if let due = calendar.date(bySettingHour: doseHour, minute: doseMinute, second: 0, of: now) {
                times.append(due.addingTimeInterval(TabletState.overdueAfter + 1))
            }
        default: break
        }
        return times.filter { $0 > now }.min() ?? now.addingTimeInterval(3600)
    }

    // MARK: Storage

    static func load(from url: URL? = fileURL) -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Returns true when something changed, so callers only reload widgets when needed.
    @discardableResult
    func save(to url: URL? = fileURL) -> Bool {
        guard let url else { return false }
        var old = Self.load(from: url)
        old?.updatedAt = updatedAt
        guard old != self, let data = try? JSONEncoder().encode(self) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
