import Foundation

/// Travelling with a tablet: should the tablet reminder follow the phone's clock, or stay on home time?
///
/// Following the phone is the default: "8:00" is 8:00 wherever you are. Some people keep the same hours
/// between tablets and would rather stay on home time for the days of a trip. Dawnwell only moves the
/// reminder; it never says when to take a tablet and never changes a dose.
///
/// The choice is a device setting (UserDefaults), so it needs no change to the stored data.
enum TravelTime {
    /// Identifier of the home time zone, or empty to follow the phone.
    static let homeKey = "travelHomeZone"
    /// The phone's zone the last time the app looked, to notice a change.
    static let lastSeenKey = "travelLastSeenZone"
    /// The zone the user already answered the "time zone changed" card for.
    static let answeredKey = "travelAnsweredZone"
    /// A change smaller than this is not worth a question (daylight saving is one hour, and is not travel).
    static let minimumShift: TimeInterval = 2 * 3600

    /// The home zone when one is set and valid.
    static func home(_ id: String) -> TimeZone? {
        id.isEmpty ? nil : TimeZone(identifier: id)
    }

    /// True when the card "Your phone changed time zone" should show: the user follows the phone, the zone
    /// moved by at least `minimumShift` since it was last seen, and this zone was not answered yet.
    static func shouldAsk(homeID: String, lastSeen: String, answered: String, current: TimeZone, now: Date = Date()) -> Bool {
        guard home(homeID) == nil, let previous = TimeZone(identifier: lastSeen), lastSeen != current.identifier,
              answered != current.identifier else { return false }
        let shift = abs(TimeInterval(current.secondsFromGMT(for: now) - previous.secondsFromGMT(for: now)))
        return shift >= minimumShift
    }

    /// The hour and minute of the tablet reminder as the user sees it in `zone`, for the settings line.
    static func clock(hour: Int, minute: Int, in zone: TimeZone, now: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let d = cal.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        return d.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone))
    }

    /// A short place name for a zone: "Paris" for Europe/Paris.
    static func place(_ zone: TimeZone) -> String {
        let last = zone.identifier.split(separator: "/").last.map(String.init) ?? zone.identifier
        return last.replacingOccurrences(of: "_", with: " ")
    }

    /// When the tablet reminder fires on a day, in the home zone when one is set, else on the phone's clock.
    static func tabletTime(dayOffset: Int, hour: Int, minute: Int, now: Date, calendar: Calendar, home: TimeZone?) -> Date? {
        var cal = calendar
        if let home { cal.timeZone = home }
        let today = cal.startOfDay(for: now)
        guard let day = cal.date(byAdding: .day, value: dayOffset, to: today) else { return nil }
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }
}
