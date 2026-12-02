import Foundation

/// What the US prescribing information says about taking each tablet, in plain words.
/// It only repeats the label. It never suggests a dose, and the user's prescriber comes first.
enum LabelRules {
    static func lines(for medication: Medication) -> [String] {
        switch medication {
        case .oralSemaglutide:
            return [
                String(localized: "Take it in the morning on an empty stomach, with up to 4 oz (120 mL) of plain water."),
                String(localized: "Swallow it whole."),
                String(localized: "Wait at least 30 minutes before food, drinks or other medicines taken by mouth."),
                String(localized: "Missed a dose? Skip it and take the next one the next day."),
            ]
        case .orforglipron:
            return [
                String(localized: "Take it once a day, with or without food."),
                String(localized: "Swallow it whole. No more than one tablet a day."),
                String(localized: "Missed a dose? Take it as soon as you can, but never two in one day. Missed 7 days or more? Call your prescriber."),
                String(localized: "Birth control pills may work less well for 30 days after you start and after each dose increase."),
            ]
        case .other:
            return [String(localized: "Follow the leaflet that came with your tablet and your prescriber's instructions.")]
        }
    }

    // MARK: Foundayo and birth control pills

    /// The Foundayo label: use a non-oral method or add a barrier method for 30 days
    /// after starting and after each dose increase.
    static let birthControlDays = 30

    struct BirthControlNote: Equatable {
        /// Day key the 30 days count from: the start, or the latest dose change.
        let from: String
        let until: Date
    }

    /// Shown on Today for Foundayo during the 30 days after the start or the latest dose change.
    static func birthControlNote(medication: Medication, started: Date, doseChanges: [String],
                                 now: Date = Date(), calendar: Calendar = .current) -> BirthControlNote? {
        guard medication == .orforglipron else { return nil }
        let today = DayKey.of(now, calendar: calendar)
        let starts = [DayKey.of(started, calendar: calendar)] + doseChanges.filter { $0 <= today }
        guard let from = starts.max(), let fromDate = DayKey.date(from, calendar: calendar),
              let until = calendar.date(byAdding: .day, value: birthControlDays, to: fromDate),
              now < until else { return nil }
        return BirthControlNote(from: from, until: until)
    }
}
