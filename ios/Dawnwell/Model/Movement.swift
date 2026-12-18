import Foundation

/// Movement next to protein: steps and strength training from Apple Health (and the strength minutes typed
/// on Today), over the last seven days against the seven before. Numbers only; Dawnwell never says how
/// much a person should move.
enum Movement {
    /// A strength workout as Apple Health keeps it: the day and its length.
    struct Workout: Equatable {
        let day: String
        let minutes: Int
    }

    struct Period: Equatable {
        /// Average steps over the days Health had steps for. Nil when there were none.
        var averageSteps: Int?
        var stepDays = 0
        /// Days with any strength training, and the minutes on those days.
        var strengthDays = 0
        var strengthMinutes = 0
        /// Average protein over the days some protein was logged. Nil when none was.
        var averageProtein: Int?
        var proteinDays = 0
    }

    struct Summary: Equatable {
        var now: Period
        var before: Period
        /// True when Health gave steps or workouts for either week.
        var hasHealthData: Bool
    }

    static let windowDays = 7

    /// `steps` and `protein` are keyed by day; `manualStrength` holds the minutes typed on Today.
    /// A day's strength minutes are the larger of Health's and the typed ones, so a workout logged in both is not counted twice.
    static func make(steps: [String: Int], workouts: [Workout], manualStrength: [String: Int], protein: [String: Int],
                     today: String, calendar: Calendar = .current) -> Summary {
        guard let end = DayKey.date(today, calendar: calendar) else {
            return Summary(now: Period(), before: Period(), hasHealthData: false)
        }
        func keys(from offset: Int) -> Set<String> {
            Set((0..<windowDays).compactMap { n in
                calendar.date(byAdding: .day, value: -(offset + n), to: end).map { DayKey.of($0, calendar: calendar) }
            })
        }
        var health: [String: Int] = [:]
        for w in workouts { health[w.day, default: 0] += max(0, w.minutes) }

        func period(_ days: Set<String>) -> Period {
            var p = Period()
            let stepValues = days.compactMap { steps[$0] }.filter { $0 > 0 }
            p.stepDays = stepValues.count
            if !stepValues.isEmpty { p.averageSteps = stepValues.reduce(0, +) / stepValues.count }
            for d in days {
                let minutes = max(health[d] ?? 0, max(0, manualStrength[d] ?? 0))
                if minutes > 0 { p.strengthDays += 1; p.strengthMinutes += minutes }
            }
            let grams = days.compactMap { protein[$0] }.filter { $0 > 0 }
            p.proteinDays = grams.count
            if !grams.isEmpty { p.averageProtein = grams.reduce(0, +) / grams.count }
            return p
        }
        let now = period(keys(from: 0)), before = period(keys(from: windowDays))
        let any = steps.values.contains { $0 > 0 } || !workouts.isEmpty
        return Summary(now: now, before: before, hasHealthData: any)
    }

    /// How a value compares with the week before: nil when there is nothing to compare, or the change is small.
    /// `tolerance` is the share of the earlier value that counts as "the same" (5% by default).
    static func trend(_ now: Int?, _ before: Int?, tolerance: Double = 0.05) -> Int? {
        guard let now, let before, before > 0 else { return nil }
        let change = Double(now - before) / Double(before)
        if abs(change) < tolerance { return nil }
        return change > 0 ? 1 : -1
    }
}
