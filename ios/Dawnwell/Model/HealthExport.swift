import Foundation

/// What Dawnwell writes to Apple Health when the user turns it on: weight, water and protein, one sample
/// per day each. Pure, so it can be tested.
///
/// - Only what the user logged in Dawnwell goes out; nothing read from Health is written back.
/// - Each day's sample has a fixed sync id, so a changed day replaces the old sample instead of adding one.
/// - A day that drops to nothing removes its sample.
/// - What was last written is remembered, so an unchanged day is not written again.
enum HealthExport {
    enum Kind: String, CaseIterable { case weight, water, protein }

    struct Write: Equatable {
        var kind: Kind
        var day: String
        /// Kilograms, millilitres or grams; 0 removes the day's sample.
        var value: Double
        var syncID: String { "dawnwell-\(kind.rawValue)-\(day)" }
    }

    static let enabledKey = "healthWriteEnabled"
    static let writtenKey = "healthWritten"
    /// Days looked at on each pass. Older days were written when they were recent.
    static let lookBackDays = 14
    /// A glass in Dawnwell's water counter.
    static let glassMillilitres = 250.0

    static func writes(from s: Snapshot, written: [String: Double], today: Date = Date(),
                       calendar: Calendar = .current) -> [Write] {
        let start = DayKey.of(calendar.date(byAdding: .day, value: -lookBackDays, to: today) ?? today, calendar: calendar)
        let unit = WeightUnit(rawValue: s.profile?.weightUnit ?? "") ?? .lb
        var want: [String: Write] = [:]
        func put(_ w: Write) { if w.day >= start { want[w.syncID] = w } }

        var latestWeight: [String: Snapshot.WeightData] = [:]
        for w in s.weights where w.value > 0 {
            if let old = latestWeight[w.day], old.at >= w.at { continue }
            latestWeight[w.day] = w
        }
        for w in latestWeight.values {
            let kg = unit == .kg ? w.value : w.value / HealthImport.poundsPerKilogram
            put(Write(kind: .weight, day: w.day, value: (kg * 100).rounded() / 100))
        }
        for d in s.days where d.water > 0 { put(Write(kind: .water, day: d.day, value: Double(d.water) * glassMillilitres)) }
        var protein: [String: Int] = [:]
        for f in s.foods { protein[f.day, default: 0] += max(0, f.protein) }
        for (day, g) in protein where g > 0 { put(Write(kind: .protein, day: day, value: Double(g))) }

        var out: [Write] = []
        for w in want.values where written[w.syncID] != w.value { out.append(w) }
        // Written before and now gone: remove, as long as the day is still in the window.
        for (id, old) in written where old > 0 && want[id] == nil {
            guard let w = parse(id), w.day >= start else { continue }
            out.append(Write(kind: w.kind, day: w.day, value: 0))
        }
        return out.sorted { ($0.day, $0.kind.rawValue) < ($1.day, $1.kind.rawValue) }
    }

    static func parse(_ syncID: String) -> Write? {
        let parts = syncID.split(separator: "-", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "dawnwell", let kind = Kind(rawValue: parts[1]), DayKey.isValid(parts[2]) else { return nil }
        return Write(kind: kind, day: parts[2], value: 0)
    }

    /// The remembered values, without days that have left the window.
    static func pruned(_ written: [String: Double], today: Date = Date(), calendar: Calendar = .current) -> [String: Double] {
        let start = DayKey.of(calendar.date(byAdding: .day, value: -lookBackDays, to: today) ?? today, calendar: calendar)
        return written.filter { id, _ in (parse(id)?.day ?? "") >= start }
    }
}
