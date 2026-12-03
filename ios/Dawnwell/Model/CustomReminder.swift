import Foundation

/// A reminder the user sets up (Plus): water, protein, vitamins, a weigh-in, or their own words.
/// Kept on this phone in UserDefaults; notifications are local to the device anyway.
struct CustomReminder: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case water, protein, vitamins, weighIn = "weigh_in", other
        var id: String { rawValue }

        var label: String {
            switch self {
            case .water: return String(localized: "Water")
            case .protein: return String(localized: "Protein")
            case .vitamins: return String(localized: "Vitamins")
            case .weighIn: return String(localized: "Weigh-in")
            case .other: return String(localized: "Something else")
            }
        }

        var symbol: String {
            switch self {
            case .water: return "drop.fill"
            case .protein: return "fork.knife"
            case .vitamins: return "pills.fill"
            case .weighIn: return "scalemass.fill"
            case .other: return "bell.fill"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    /// The user's own words, used for `.other` (and shown instead of the default text when set).
    var text = ""
    var hour: Int
    var minute: Int
    /// Gregorian weekday (1 = Sunday) for a weekly reminder; nil for every day.
    var weekday: Int?
    var on = true

    static let storeKey = "customReminders"
    /// iOS keeps 64 pending notifications; five daily reminders for a week stay well inside with the rest.
    static let maxCount = 5

    var title: String {
        switch kind {
        case .water: return String(localized: "Water break")
        case .protein: return String(localized: "Protein")
        case .vitamins: return String(localized: "Vitamins")
        case .weighIn: return String(localized: "Weigh-in")
        case .other: return text.isEmpty ? "Dawnwell" : text
        }
    }

    var body: String {
        let own = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind != .other, !own.isEmpty { return own }
        switch kind {
        case .water: return String(localized: "A glass of water now helps you reach your goal.")
        case .protein: return String(localized: "Have you had some protein? Log what you ate.")
        case .vitamins: return String(localized: "Time for your vitamins.")
        case .weighIn: return String(localized: "Same time, same scale: log your weight.")
        case .other: return String(localized: "Your reminder from Dawnwell.")
        }
    }

    static func load(_ defaults: UserDefaults = .standard) -> [CustomReminder] {
        guard let data = defaults.data(forKey: storeKey) else { return [] }
        return (try? JSONDecoder().decode([CustomReminder].self, from: data)) ?? []
    }

    static func save(_ list: [CustomReminder], _ defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(Array(list.prefix(maxCount))), forKey: storeKey)
    }
}
