import Foundation
import SwiftData

/// Filling in days from before Dawnwell, by hand: most people start their tablet weeks before they find the app.
/// Pure helpers here; the screen is `PastDaysView`. Nothing in here ever replaces what the user already logged
/// unless they change that very field on that very day.
enum PastDays {
    /// How far back the start can go.
    static let maxBack = 730
    /// Remembered so the screen opens where the user left off.
    static let startKey = "pastDaysStart"
    static let lastKey = "pastDaysLast"
    /// "Not now" on the Today card.
    static let dismissedKey = "pastDaysDismissed"

    enum Tablet: Equatable { case taken, skipped, none }

    /// What a past day already holds, for the day strip and the "every day" question.
    struct Status: Equatable {
        var tablet: Tablet = .none
        var weight: Double?
        var water = 0
        var foods = 0
        var symptoms = 0

        var isEmpty: Bool { tablet == .none && weight == nil && water == 0 && foods == 0 && symptoms == 0 }
    }

    /// The day Dawnwell was set up.
    static func setupDay(_ s: Snapshot, calendar: Calendar = .current) -> String? {
        s.profile.map { DayKey.of($0.createdAt, calendar: calendar) }
    }

    /// The earliest day with anything in it: setup, a log, a weight or a dose. Nil for an empty store.
    static func firstDay(_ s: Snapshot, calendar: Calendar = .current) -> String? {
        var all: [String] = []
        if let setup = setupDay(s, calendar: calendar) { all.append(setup) }
        for d in s.days where hasEntry(d) { all.append(d.day) }
        all += s.foods.map(\.day)
        all += s.symptoms.map(\.day)
        all += s.weights.map(\.day)
        all += s.doses.map(\.from)
        return all.filter { DayKey.isValid($0) }.min()
    }

    /// A day row with something logged in it; an empty row left by opening a day does not count.
    static func hasEntry(_ d: Snapshot.DayData) -> Bool {
        if d.takenAt != nil || d.skipped || d.foodNoise != nil || (d.bowel ?? 0) > 0 { return true }
        return d.water > 0 || d.fiber > 0 || d.strength > 0
    }

    /// Every day from `start` through `end`, oldest first. Empty when the range is backwards or malformed.
    static func days(from start: String, through end: String, calendar: Calendar = .current) -> [String] {
        guard let a = DayKey.date(start, calendar: calendar), let b = DayKey.date(end, calendar: calendar), a <= b else { return [] }
        var out: [String] = []
        var d = a
        while d <= b, out.count <= maxBack {
            out.append(DayKey.of(d, calendar: calendar))
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return out
    }

    static func status(of days: [String], in s: Snapshot) -> [String: Status] {
        let wanted = Set(days)
        var out: [String: Status] = [:]
        for d in days { out[d] = Status() }
        for d in s.days where wanted.contains(d.day) {
            var st = out[d.day] ?? Status()
            if d.takenAt != nil { st.tablet = .taken } else if d.skipped, st.tablet == .none { st.tablet = .skipped }
            st.water = max(st.water, d.water)
            out[d.day] = st
        }
        var weightAt: [String: Date] = [:]
        for w in s.weights where wanted.contains(w.day) && w.value > 0 {
            if let old = weightAt[w.day], old > w.at { continue }
            weightAt[w.day] = w.at
            out[w.day]?.weight = w.value
        }
        for f in s.foods where wanted.contains(f.day) { out[f.day]?.foods += 1 }
        for x in s.symptoms where wanted.contains(x.day) { out[x.day]?.symptoms += 1 }
        return out
    }

    /// Days with no tablet answer yet: what "Yes, every day" fills. Taken or skipped days are left as they are.
    static func unmarked(_ days: [String], in s: Snapshot) -> [String] {
        let st = status(of: days, in: s)
        return days.filter { st[$0]?.tablet == Tablet.none }
    }

    /// A past tablet is stored at the usual dose time on that day.
    static func takenAt(_ day: String, hour: Int, minute: Int, calendar: Calendar = .current) -> Date? {
        DayKey.date(day, calendar: calendar).flatMap { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: $0) }
    }

    /// Entries added for a past day get a time on that day, so charts and the visit report place them right.
    static func time(on day: String, meal: Meal? = nil, calendar: Calendar = .current) -> Date? {
        let hm: (Int, Int)
        switch meal {
        case .breakfast: hm = (8, 0)
        case .lunch: hm = (12, 30)
        case .dinner: hm = (18, 30)
        case .snack: hm = (15, 0)
        case nil: hm = (12, 0)
        }
        return DayKey.date(day, calendar: calendar).flatMap { calendar.date(bySettingHour: hm.0, minute: hm.1, second: 0, of: $0) }
    }

    /// The last weight logged before a day, shown as a hint so the user only types when it changed.
    static func weightBefore(_ day: String, in s: Snapshot) -> Double? {
        s.weights.filter { $0.day < day && $0.value > 0 }.max { ($0.day, $0.at) < ($1.day, $1.at) }?.value
    }

    /// Week and day number, counting the start day as day 1.
    static func position(of day: String, from start: String, calendar: Calendar = .current) -> (week: Int, day: Int) {
        let n = max(1, DoseHistory.days(from: start, through: day, calendar: calendar))
        return ((n - 1) / 7 + 1, n)
    }

    /// The Today card shows until the user has filled in something before setup, or said "Not now".
    static func shouldOffer(_ s: Snapshot, dismissed: Bool, calendar: Calendar = .current) -> Bool {
        guard !dismissed, let setup = setupDay(s, calendar: calendar), s.profile?.onboarded == true else { return false }
        guard let first = firstDay(s, calendar: calendar) else { return true }
        return first >= setup
    }

    /// Where the screen starts: what the user picked last time, else the earliest day already known, else a week back.
    static func defaultStart(saved: String, _ s: Snapshot, today: Date = Date(), calendar: Calendar = .current) -> String {
        let todayKey = DayKey.of(today, calendar: calendar)
        if DayKey.isValid(saved), saved < todayKey { return saved }
        if let first = firstDay(s, calendar: calendar), first < todayKey { return first }
        return DayKey.of(calendar.date(byAdding: .day, value: -7, to: today) ?? today, calendar: calendar)
    }
}

extension Repository {
    /// Sets a past day's tablet. Never counts tablets off the pack: those came from an earlier pack.
    func setPastTablet(_ tablet: PastDays.Tablet, day key: String, profile p: Profile) {
        updateDay(key) { d in
            switch tablet {
            case .taken:
                if d.takenAt == nil { d.takenAt = PastDays.takenAt(key, hour: p.doseHour, minute: p.doseMinute) }
                d.skipped = false
            case .skipped:
                d.takenAt = nil
                d.skipped = true
            case .none:
                d.takenAt = nil
                d.skipped = false
            }
        }
    }

    /// "Yes, every day": marks each day that has no answer yet as taken. Returns how many were filled.
    @discardableResult
    func markTaken(_ days: [String], profile p: Profile) -> Int {
        let open = PastDays.unmarked(days, in: snapshot())
        for key in open {
            let d = day(key)
            d.takenAt = PastDays.takenAt(key, hour: p.doseHour, minute: p.doseMinute)
            d.skipped = false
            d.updatedAt = Date()
        }
        save()
        return open.count
    }

    /// A dose from an earlier label, from a given day. The profile's current dose is left alone.
    func addPastDose(_ label: String, from key: String) {
        let clean = label.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, DayKey.isValid(key) else { return }
        context.insert(DoseChange(label: "\(clean) daily", from: key))
        save()
    }

    /// Removes one dose line the user chose to remove.
    func removeDose(_ change: DoseChange) {
        context.delete(change)
        save()
    }

    /// Adds or removes a symptom on a past day, timed on that day.
    func togglePastSymptom(_ kind: SymptomKind, day key: String) {
        let existing = symptoms(key).filter { $0.kind == kind }
        if existing.isEmpty {
            context.insert(SymptomEntry(day: key, kind: kind, at: PastDays.time(on: key) ?? Date()))
        } else {
            for entry in existing { context.delete(entry) }
        }
        save()
    }
}
