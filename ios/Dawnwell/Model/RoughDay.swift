import Foundation

/// A rough day: the person feels bad and marks the day, so Dawnwell stops asking for targets.
///
/// It is a quiet mode for one day. Targets (protein, fibre, strength) are left out of Today, and the
/// protein reminder for that day is not sent. It never changes the tablet, the wait or a dose.
///
/// The days are a device setting (UserDefaults, a comma-separated list of day keys), so they need no
/// change to the stored data. They are not part of the backup file or iCloud.
enum RoughDay {
    static let key = "roughDays"
    /// A symptom at this strength or above makes Dawnwell offer the mode, once, never switch it on by itself.
    static let offerSeverity = 4
    /// Older days are dropped so the list never grows without end.
    static let keepDays = 400

    static func days(_ raw: String) -> Set<String> {
        Set(raw.split(separator: ",").map(String.init).filter { key in
            // Round trip, because a loose calendar reads "2026-13-45" as a date.
            DayKey.date(key).map { DayKey.of($0) } == key
        })
    }

    static func contains(_ raw: String, day: String) -> Bool {
        days(raw).contains(day)
    }

    /// The stored text after switching `day` on or off.
    static func setting(_ on: Bool, day: String, in raw: String) -> String {
        var set = days(raw)
        if on { set.insert(day) } else { set.remove(day) }
        return set.sorted(by: >).prefix(keepDays).sorted().joined(separator: ",")
    }

    /// Rough days from `first` to `last` (both included).
    static func count(in raw: String, from first: String, to last: String) -> Int {
        days(raw).filter { $0 >= first && $0 <= last }.count
    }

    /// True when a strong symptom was logged today and the mode is not on yet.
    static func shouldOffer(severities: [Int], isOn: Bool) -> Bool {
        !isOn && severities.contains { $0 >= offerSeverity }
    }
}
