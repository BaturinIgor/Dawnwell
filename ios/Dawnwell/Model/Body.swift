import Foundation
import SwiftData

/// Where a tape measurement is taken. The raw value is stored.
enum BodyPart: String, CaseIterable, Identifiable, Codable {
    case waist, hips, chest, arm, thigh, neck

    var id: String { rawValue }

    var label: String {
        switch self {
        case .waist: return String(localized: "Waist")
        case .hips: return String(localized: "Hips")
        case .chest: return String(localized: "Chest")
        case .arm: return String(localized: "Upper arm")
        case .thigh: return String(localized: "Thigh")
        case .neck: return String(localized: "Neck")
        }
    }
}

/// Lengths are stored in centimetres and shown in inches for people who weigh in pounds.
enum Length {
    static let cmPerInch = 2.54

    static func unit(for weight: WeightUnit) -> String { weight == .lb ? "in" : "cm" }
    static func show(_ cm: Double, _ weight: WeightUnit) -> Double { weight == .lb ? cm / cmPerInch : cm }
    static func store(_ shown: Double, _ weight: WeightUnit) -> Double { weight == .lb ? shown * cmPerInch : shown }
}

/// Measurements per body part: first, latest and the change, for the Progress card. Pure.
struct BodyStats: Equatable {
    struct Point: Equatable {
        var day: String
        var cm: Double
    }

    struct Part: Equatable {
        var part: BodyPart
        /// Oldest first, one per day (the last one logged that day).
        var points: [Point]
        var latest: Double? { points.last?.cm }
        /// Latest minus first; negative means smaller.
        var change: Double? { points.count >= 2 ? points[points.count - 1].cm - points[0].cm : nil }
    }

    /// Only parts with at least one entry, in the order of `BodyPart.allCases`.
    var parts: [Part]

    static func make(from measures: [Snapshot.MeasureData]) -> BodyStats {
        var out: [Part] = []
        for part in BodyPart.allCases {
            var byDay: [String: Snapshot.MeasureData] = [:]
            for m in measures where m.kind == part.rawValue && m.value > 0 {
                if let old = byDay[m.day], old.at > m.at { continue }
                byDay[m.day] = m
            }
            guard !byDay.isEmpty else { continue }
            out.append(Part(part: part, points: byDay.values.sorted { $0.day < $1.day }.map { Point(day: $0.day, cm: $0.value) }))
        }
        return BodyStats(parts: out)
    }
}

/// Bowel movements: GLP-1 tablets often slow the gut, so the days since the last one are worth seeing.
enum Bowel {
    /// From this many days without, Today shows a gentle note.
    static let noteAfter = 3

    /// Whole days since the last day with a movement logged, or nil if none was ever logged.
    static func daysSinceLast(_ days: [Snapshot.DayData], today: Date = Date(), calendar: Calendar = .current) -> Int? {
        daysSince(days.filter { ($0.bowel ?? 0) > 0 }.map(\.day).max(), today: today, calendar: calendar)
    }

    /// Whole days from a day key to today.
    static func daysSince(_ last: String?, today: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let last, let d = DayKey.date(last, calendar: calendar) else { return nil }
        return max(0, calendar.dateComponents([.day], from: d, to: calendar.startOfDay(for: today)).day ?? 0)
    }
}

/// Weight trend for Plus: a 7-day average line and the pace over the last four weeks. Pure.
/// It describes the user's own numbers; it never sets a target or a date.
struct WeightTrend: Equatable {
    struct Point: Equatable {
        var day: String
        var value: Double
        /// Average of the entries in the 7 days ending on this day.
        var average: Double
    }

    var points: [Point]
    /// Change per week over the last 28 days, from a straight-line fit. Negative means losing.
    var perWeek: Double?
    /// Latest minus goal, when there is a goal and the latest is above it.
    var toGoal: Double?
    var lowest: Double?

    static let paceDays = 28

    static func make(weights: [ProgressStats.WeightPoint], goal: Double?, today: Date = Date(), calendar: Calendar = .current) -> WeightTrend {
        let dated: [(point: ProgressStats.WeightPoint, date: Date)] = weights.compactMap { w in
            DayKey.date(w.day, calendar: calendar).map { (w, $0) }
        }
        let points = dated.map { item -> Point in
            let start = calendar.date(byAdding: .day, value: -7, to: item.date) ?? item.date
            let window = dated.filter { $0.date <= item.date && $0.date > start }.map(\.point.value)
            return Point(day: item.point.day, value: item.point.value, average: window.reduce(0, +) / Double(max(1, window.count)))
        }
        let since = calendar.date(byAdding: .day, value: -paceDays, to: calendar.startOfDay(for: today)) ?? today
        let recent = dated.filter { $0.date >= since }
        var perWeek: Double?
        if recent.count >= 2, let first = recent.first?.date, let last = recent.last?.date,
           (calendar.dateComponents([.day], from: first, to: last).day ?? 0) >= 7 {
            let xs = recent.map { $0.date.timeIntervalSince(first) / 86_400 }
            let ys = recent.map(\.point.value)
            let mx = xs.reduce(0, +) / Double(xs.count), my = ys.reduce(0, +) / Double(ys.count)
            let sxx = zip(xs, xs).map { ($0 - mx) * ($1 - mx) }.reduce(0, +)
            let sxy = zip(xs, ys).map { ($0 - mx) * ($1 - my) }.reduce(0, +)
            if sxx > 0 { perWeek = sxy / sxx * 7 }
        }
        var toGoal: Double?
        if let goal, let latest = weights.last?.value, latest > goal { toGoal = latest - goal }
        return WeightTrend(points: points, perWeek: perWeek, toGoal: toGoal, lowest: weights.map(\.value).min())
    }
}

extension Repository {
    /// Sets the number of bowel movements on a day; nil clears it.
    func setBowel(_ count: Int?, day key: String) {
        updateDay(key) { $0.bowel = count.map { max(0, min(9, $0)) } }
    }

    /// One value per body part per day: logging again that day replaces it.
    func logMeasure(_ part: BodyPart, centimetres: Double, day key: String = DayKey.today(), at: Date = Date()) {
        guard centimetres > 0, centimetres.isFinite else { return }
        let raw = part.rawValue
        let d = FetchDescriptor<BodyMeasure>(predicate: #Predicate { $0.day == key && $0.kindRaw == raw })
        for old in (try? context.fetch(d)) ?? [] { context.delete(old) }
        context.insert(BodyMeasure(day: key, kind: part, centimetres: centimetres, at: at))
        save()
    }

    func deleteMeasure(_ m: BodyMeasure) {
        context.delete(m)
        save()
    }

    func addPhoto(_ jpeg: Data, day key: String = DayKey.today(), at: Date = Date()) {
        guard !jpeg.isEmpty else { return }
        context.insert(ProgressPhoto(day: key, image: jpeg, at: at))
        save()
    }

    /// Only ever called after the user confirmed removing this photo.
    func deletePhoto(_ p: ProgressPhoto) {
        context.delete(p)
        save()
    }
}
