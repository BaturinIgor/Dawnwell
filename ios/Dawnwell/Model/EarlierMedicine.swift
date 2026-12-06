import Foundation

/// A medicine the user took before the tablets, most often an injection, kept in the same dose history.
///
/// It needs no new stored field: an earlier medicine is a dose line whose label has the form
/// "Ozempic · 1 mg weekly". The " · " tells it apart from a tablet dose ("7 mg daily"). The dose is
/// what the user copied from their label; Dawnwell never suggests or converts a dose.
enum EarlierMedicine {
    static let separator = " · "
    /// Brands people often switch from. Anything else is typed in.
    static let names = ["Ozempic", "Wegovy", "Mounjaro", "Zepbound", "Saxenda", "Victoza", "Trulicity"]
    static let maxLength = 40

    enum Frequency: String, CaseIterable, Identifiable {
        case weekly, daily
        var id: String { rawValue }
    }

    /// "Ozempic · 1 mg weekly", or nil when the name or the dose is empty.
    static func label(name: String, dose: String, frequency: Frequency) -> String? {
        let n = clean(name), d = clean(dose)
        guard !n.isEmpty, !d.isEmpty else { return nil }
        return "\(n)\(separator)\(d) \(frequency.rawValue)"
    }

    static func isEarlier(_ label: String) -> Bool { label.contains(separator) }

    /// The medicine's name, for a label made here.
    static func name(of label: String) -> String? {
        guard isEarlier(label) else { return nil }
        return label.components(separatedBy: separator).first
    }

    /// One line, trimmed, with no separator inside it (so a typed name cannot pass for a tablet or the other way round).
    static func clean(_ s: String) -> String {
        let one = s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: separator, with: " ")
        return String(one.trimmingCharacters(in: .whitespaces).prefix(maxLength))
    }

    /// The first day on tablets: the earliest dose line that is not an earlier medicine.
    static func tabletStart(_ doses: [(from: String, label: String)]) -> String? {
        doses.filter { !isEarlier($0.label) }.map(\.from).min()
    }

    /// The days that can be tablet days: from the first tablet dose on. Without any earlier medicine, all days.
    static func tabletDays(_ days: [String], doses: [(from: String, label: String)]) -> [String] {
        guard doses.contains(where: { isEarlier($0.label) }) else { return days }
        guard let start = tabletStart(doses) else { return [] }
        return days.filter { $0 >= start }
    }

    /// The earlier medicine in effect on a day, if the last dose line up to that day is one.
    static func on(_ day: String, doses: [(from: String, label: String)]) -> String? {
        doses.filter { $0.from <= day }.last.flatMap { isEarlier($0.label) ? $0.label : nil }
    }
}

extension Repository {
    /// Adds an earlier medicine to the dose history. The profile's current dose is left alone.
    @discardableResult
    func addEarlierMedicine(name: String, dose: String, frequency: EarlierMedicine.Frequency, from key: String) -> Bool {
        guard DayKey.isValid(key), let label = EarlierMedicine.label(name: name, dose: dose, frequency: frequency) else { return false }
        context.insert(DoseChange(label: label, from: key))
        save()
        return true
    }
}
