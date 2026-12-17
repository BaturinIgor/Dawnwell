import Foundation

/// "Your usual": the foods and meals this person logs again and again, so they can add them in one tap.
/// Built from the entries already stored, nothing new is saved.
enum FoodHistory {
    struct Usual: Identifiable, Equatable {
        /// As stored with the entry (English for catalog foods, the person's own words otherwise).
        let name: String
        let protein: Int
        let times: Int
        var id: String { name.lowercased() }
    }

    /// A meal must be logged at least this many times in the window to count as usual.
    static let minimumTimes = 2
    static let windowDays = 60
    /// Rows the spreadsheet import writes. They are totals, not meals.
    static let ignoredNames: Set<String> = [CSVImport.proteinName]

    struct Row: Equatable {
        let name: String
        let protein: Int
        let at: Date
    }

    /// Most often logged first, then the most recent. `limit` caps the list.
    static func usuals(_ rows: [Row], now: Date = Date(), limit: Int = 6, calendar: Calendar = .current) -> [Usual] {
        guard let from = calendar.date(byAdding: .day, value: -windowDays, to: now) else { return [] }
        var groups: [String: (name: String, protein: Int, times: Int, last: Date)] = [:]
        for r in rows where r.at >= from && r.at <= now {
            let name = r.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !ignoredNames.contains(name) else { continue }
            let key = name.lowercased()
            if let g = groups[key] {
                // The most recent entry decides the grams, in case the person changed the portion.
                let newer = r.at >= g.last
                groups[key] = (newer ? name : g.name, newer ? r.protein : g.protein, g.times + 1, max(g.last, r.at))
            } else {
                groups[key] = (name, r.protein, 1, r.at)
            }
        }
        return groups.values
            .filter { $0.times >= minimumTimes }
            .sorted { ($0.times, $0.last) > ($1.times, $1.last) }
            .prefix(limit)
            .map { Usual(name: $0.name, protein: $0.protein, times: $0.times) }
    }

    /// The one-tap chips on Today: the usual foods first, then the catalog's quick foods, `count` in all.
    static func chips(_ usuals: [Usual], count: Int = 4) -> [Food] {
        var out = usuals.prefix(count).map { Food(name: $0.name, portion: "", protein: $0.protein, short: $0.name) }
        for f in Catalog.quickFoods where out.count < count && !out.contains(where: { $0.name.lowercased() == f.name.lowercased() }) {
            out.append(f)
        }
        return out
    }
}
