import Foundation

/// What the tablets cost. The person types the price of a pack and how many tablets it holds; Dawnwell
/// multiplies by the tablets they logged. It is a note for their own budget (and for a pharmacy or
/// insurance question), not advice.
///
/// The two numbers are a device setting (UserDefaults), so they need no change to the stored data.
enum MedicationCost {
    static let priceKey = "costPackPrice"
    static let tabletsKey = "costPackTablets"
    static let monthDays = 30
    static let maxPrice = 100_000.0
    static let maxTablets = 365

    struct Summary: Equatable {
        var perTablet: Double
        /// Tablets logged as taken in the last 30 days, and what they cost.
        var tabletsLastMonth: Int
        var lastMonth: Double
        /// Tablets logged as taken since the first one, and what they cost.
        var tabletsTotal: Int
        var total: Double
    }

    /// The price of one tablet, or nil when a number is missing or out of range.
    static func perTablet(price: Double, tablets: Int) -> Double? {
        guard price > 0, price <= maxPrice, tablets > 0, tablets <= maxTablets else { return nil }
        return price / Double(tablets)
    }

    /// `takenDays` are day keys with the tablet taken. `today` is the day key counted as the last day.
    static func summary(price: Double, tablets: Int, takenDays: [String], today: String, calendar: Calendar = .current) -> Summary? {
        guard let each = perTablet(price: price, tablets: tablets) else { return nil }
        let unique = Set(takenDays).filter { $0 <= today }
        var monthStart = today
        if let t = DayKey.date(today, calendar: calendar),
           let d = calendar.date(byAdding: .day, value: -(monthDays - 1), to: t) {
            monthStart = DayKey.of(d, calendar: calendar)
        }
        let month = unique.filter { $0 >= monthStart }.count
        return Summary(perTablet: each, tabletsLastMonth: month, lastMonth: each * Double(month),
                       tabletsTotal: unique.count, total: each * Double(unique.count))
    }

    /// Reads what the person typed, with a comma or a point as the decimal mark.
    static func parse(_ text: String) -> Double? {
        let t = text.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty, let v = Double(t), v.isFinite, v >= 0 else { return nil }
        return v
    }

    static func money(_ value: Double, locale: Locale = .current) -> String {
        let code = locale.currency?.identifier ?? "USD"
        let digits = value >= 100 ? 0 : 2
        return value.formatted(.currency(code: code).precision(.fractionLength(digits)).locale(locale))
    }
}
