import Foundation

/// The numbers behind the charts page of the Plus PDF report. Pure, so it can be tested.
/// It only shows what the user logged; it adds no judgement or targets of its own.
struct ReportCharts: Equatable {
    enum Tablet: Equatable { case taken, skipped, none }

    struct Weight: Equatable {
        var day: String
        var value: Double
    }

    /// Every day in the range, oldest first.
    var days: [String]
    var weights: [Weight]
    var tablets: [Tablet]
    /// Grams logged each day, aligned with `days`.
    var protein: [Int]
    var proteinTarget: Int
    var unit: WeightUnit

    var hasAnything: Bool { !weights.isEmpty || tablets.contains { $0 != .none } || protein.contains { $0 > 0 } }

    static func make(from s: Snapshot, span: Int, today: Date = Date(), calendar: Calendar = .current) -> ReportCharts {
        let days = DayKey.last(span, endingAt: today, calendar: calendar).map { DayKey.of($0, calendar: calendar) }
        let inRange = Set(days)
        var latest: [String: Snapshot.WeightData] = [:]
        for w in s.weights where inRange.contains(w.day) && w.value > 0 {
            if let old = latest[w.day], old.at >= w.at { continue }
            latest[w.day] = w
        }
        let byDay = Dictionary(s.days.map { ($0.day, $0) }, uniquingKeysWith: { a, b in a.updatedAt >= b.updatedAt ? a : b })
        var protein: [String: Int] = [:]
        for f in s.foods where inRange.contains(f.day) { protein[f.day, default: 0] += max(0, f.protein) }
        return ReportCharts(
            days: days,
            weights: latest.values.sorted { $0.day < $1.day }.map { Weight(day: $0.day, value: $0.value) },
            tablets: days.map { d in
                guard let log = byDay[d] else { return .none }
                return log.takenAt != nil ? .taken : log.skipped ? .skipped : .none
            },
            protein: days.map { protein[$0] ?? 0 },
            proteinTarget: s.profile?.proteinTarget ?? 0,
            unit: WeightUnit(rawValue: s.profile?.weightUnit ?? "") ?? .lb)
    }
}
