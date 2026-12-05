import Foundation

/// "Where did you hear about Dawnwell?": one optional question on Today, so an indie developer
/// knows which places bring people. The answer is one of the fixed options below and goes to
/// analytics as `acquisition_source` (event and user property) only if analytics is on.
/// Nothing the user logged is ever part of it.
enum Acquisition {
    /// Answered or skipped: the card does not come back.
    static let doneKey = "acquisitionAsked"
    /// Shown from the second day after setup, so it never crowds the first morning.
    static let delayDays = 1

    enum Source: String, CaseIterable, Identifiable {
        case appStore = "app_store", youtube, tiktok, instagram, threads, bluesky, reddit, facebook, friend, clinician, other
        var id: String { rawValue }

        var label: String {
            switch self {
            case .appStore: String(localized: "App Store search")
            case .youtube: "YouTube"
            case .tiktok: "TikTok"
            case .instagram: "Instagram"
            case .threads: "Threads"
            case .bluesky: "Bluesky"
            case .reddit: "Reddit"
            case .facebook: "Facebook"
            case .friend: String(localized: "Friend or family")
            case .clinician: String(localized: "Doctor or pharmacist")
            case .other: String(localized: "Somewhere else")
            }
        }
    }

    /// True once setup is at least `delayDays` old and the question was not answered or skipped yet.
    static func shouldAsk(onboarded: Bool, createdAt: Date?, done: Bool, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard onboarded, !done, let createdAt else { return false }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: createdAt), to: calendar.startOfDay(for: now)).day ?? 0
        return days >= delayDays
    }
}
