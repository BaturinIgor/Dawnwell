import Foundation

/// What to remind about, worked out from the profile and recent logs. Pure, so it can be tested.
///
/// "Smart" rules:
/// - No tablet reminder on a day the tablet is already logged as taken or skipped.
/// - The wait-over reminder fires at the end of today's wait, only once a tablet is logged.
/// - The protein check is skipped today when the target is already reached.
/// - The refill reminder fires once, at 10 AM the next day, when few tablets are left.
/// - The week summary nudge fires on Sunday at 6 PM.
/// - One gentle check-in two days after the app was last used, at 7 PM. Using the app moves it, so it
///   comes only after two quiet days, and only once.
///
/// Wording only repeats what the user set from their label. It never suggests a dose.
struct ReminderPlan: Equatable {
    struct Item: Equatable {
        enum Kind: String { case tablet, waitOver, protein, refill, weekly, checkIn, doseStep, custom }
        let kind: Kind
        let id: String
        let at: Date
        let title: String
        let body: String
    }

    struct Input {
        var remindTablet: Bool
        var remindWaitOver: Bool
        var remindProtein: Bool
        var remindRefill: Bool
        var doseHour: Int
        var doseMinute: Int
        var waitMinutes: Int
        var proteinTarget: Int
        var tabletsLeft: Int?
        /// Day keys with the tablet logged as taken or skipped.
        var loggedDays: Set<String>
        var takenAtToday: Date?
        var proteinToday: Int
        var remindWeekly: Bool = false
        var remindCheckIn: Bool = false
        /// The planned dose step (Plus): its day key and the dose the prescriber gave, as the user typed it.
        var doseStepDay: String? = nil
        var doseStepLabel: String = ""
        /// The user's own reminders (Plus). Empty without Plus.
        var custom: [CustomReminder] = []
        /// The home time zone when the user keeps the tablet reminder on home time while travelling.
        var home: TimeZone? = nil
        /// A rough day: no protein reminder for today. Other days are not touched.
        var quietToday: Bool = false
    }

    /// Days ahead to schedule. iOS keeps at most 64 pending requests; this stays well under.
    static let daysAhead = 7
    static let proteinHour = 15
    static let refillHour = 10
    static let weeklyHour = 18
    static let checkInAfterDays = 2
    static let checkInHour = 19
    /// Gregorian weekday number for Sunday.
    static let weeklyWeekday = 1

    let items: [Item]

    static func make(_ i: Input, now: Date = Date(), calendar: Calendar = .current) -> ReminderPlan {
        var items: [Item] = []
        let today = calendar.startOfDay(for: now)
        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today) else { return nil }
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
        }

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let key = DayKey.of(day, calendar: calendar)
            if i.remindTablet, let t = TravelTime.tabletTime(dayOffset: offset, hour: i.doseHour, minute: i.doseMinute, now: now, calendar: calendar, home: i.home),
               t > now {
                // The day the reminder lands on where the user is now: on home time that can differ from `day`.
                let tabletKey = DayKey.of(t, calendar: calendar)
                if !i.loggedDays.contains(tabletKey), !items.contains(where: { $0.id == "tablet-\(tabletKey)" }) {
                    items.append(Item(kind: .tablet, id: "tablet-\(tabletKey)", at: t, title: String(localized: "Time for your tablet"),
                                      body: i.waitMinutes == 0
                                        ? String(localized: "Take it as your label says.")
                                        : String(localized: "Take it as your label says, then wait \(i.waitMinutes) min before food, drinks or other medicines.")))
                }
            }
            if i.remindWeekly, calendar.component(.weekday, from: day) == weeklyWeekday, let t = at(offset, weeklyHour, 0), t > now {
                items.append(Item(kind: .weekly, id: "weekly-\(key)", at: t, title: String(localized: "Your week in Dawnwell"),
                                  body: String(localized: "See how your tablet, protein and symptoms went this week.")))
            }
            for c in i.custom.prefix(CustomReminder.maxCount) where c.on {
                if let w = c.weekday, calendar.component(.weekday, from: day) != w { continue }
                guard let t = at(offset, c.hour, c.minute), t > now else { continue }
                items.append(Item(kind: .custom, id: "custom-\(c.id.uuidString)-\(key)", at: t, title: c.title, body: c.body))
            }
            if i.remindProtein, let t = at(offset, proteinHour, 0), t > now, !(offset == 0 && (i.quietToday || i.proteinToday >= i.proteinTarget)) {
                let body = offset == 0 && i.proteinToday > 0
                    ? String(localized: "You're at \(i.proteinToday) of \(i.proteinTarget) g today. A protein snack helps.")
                    : String(localized: "How's your protein today? Log what you've eaten.")
                items.append(Item(kind: .protein, id: "protein-\(key)", at: t, title: String(localized: "Protein check"), body: body))
            }
        }

        if i.remindWaitOver, let taken = i.takenAtToday {
            let end = taken.addingTimeInterval(TimeInterval(i.waitMinutes * 60))
            if end > now {
                items.append(Item(kind: .waitOver, id: "wait-\(DayKey.of(taken, calendar: calendar))", at: end,
                                  title: String(localized: "Your wait is over"), body: String(localized: "You can eat, have coffee and take your other medicines now. Start with protein.")))
            }
        }

        if let key = i.doseStepDay, let day = DayKey.date(key, calendar: calendar),
           let t = calendar.date(bySettingHour: i.doseHour, minute: i.doseMinute, second: 0, of: day), t > now {
            let dose = i.doseStepLabel.trimmingCharacters(in: .whitespaces)
            items.append(Item(kind: .doseStep, id: "dose-step-\(key)", at: t, title: String(localized: "Planned dose step"),
                              body: dose.isEmpty
                                ? String(localized: "Your prescriber planned a dose step from today. Update your dose in Dawnwell when you start it.")
                                : String(localized: "Your prescriber planned \(dose) from today. Update your dose in Dawnwell when you start it.")))
        }

        if i.remindCheckIn, let t = at(checkInAfterDays, checkInHour, 0) {
            items.append(Item(kind: .checkIn, id: "check-in", at: t, title: String(localized: "A quick check-in"),
                              body: String(localized: "How have the last few days been? Log your tablet and how you feel in a few taps.")))
        }

        if i.remindRefill, let left = i.tabletsLeft, left <= Catalog.refillAt, let t = at(1, refillHour, 0) {
            items.append(Item(kind: .refill, id: "refill", at: t, title: String(localized: "Running low on tablets"),
                              body: left == 0 ? String(localized: "You have no tablets left. Ask your pharmacy for a refill.")
                                              : String(localized: "\(left) tablets left. Time to ask for a refill.")))
        }
        return ReminderPlan(items: items.sorted { $0.at < $1.at })
    }
}
