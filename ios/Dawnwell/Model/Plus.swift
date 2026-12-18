import Foundation

/// Dawnwell Plus: what is paid and how plans compare. Pure, so it can be tested.
/// Free forever: tablet log, wait timer, reminders, protein, symptoms, backups and iCloud copy.
enum Plus {
    static let monthlyID = "com.dawnwell.app.plus.monthly"
    static let yearlyID = "com.dawnwell.app.plus.yearly"
    /// One payment, Plus for good. A non-consumable, so it restores like the subscriptions.
    static let lifetimeID = "com.dawnwell.app.plus.lifetime"
    /// The two plans in the one subscription group (one free week per Apple ID).
    static let subscriptionIDs = [monthlyID, yearlyID]
    static let productIDs = subscriptionIDs + [lifetimeID]

    /// The plans on the paywall, in the order shown.
    enum Plan: CaseIterable {
        case yearly, monthly, lifetime

        var productID: String {
            switch self {
            case .yearly: return Plus.yearlyID
            case .monthly: return Plus.monthlyID
            case .lifetime: return Plus.lifetimeID
            }
        }
    }
    /// Apple's standard licence. Guideline 3.1.2 asks for it and the privacy policy on the paywall.
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    enum Feature: CaseIterable {
        case pdfReport, insights, longSummary

        var title: String {
            switch self {
            case .pdfReport: return String(localized: "Visit report as a PDF")
            case .insights: return String(localized: "Insights about your symptoms and food")
            case .longSummary: return String(localized: "Visit summary for the last 90 days")
            }
        }
    }

    /// What Plus adds, in four groups named for what the person gets. The paywall shows the groups first and
    /// the full list under "All Plus features", so a new feature goes into one group and nowhere else.
    enum Group: CaseIterable, Identifiable {
        case understand, visit, reminders, progress

        var id: Self { self }

        var symbol: String {
            switch self {
            case .understand: "chart.line.uptrend.xyaxis"
            case .visit: "doc.richtext"
            case .reminders: "bell.badge"
            case .progress: "figure.walk"
            }
        }

        var title: String {
            switch self {
            case .understand: String(localized: "Understand how you feel")
            case .visit: String(localized: "Prepare for your visit")
            case .reminders: String(localized: "Never miss a thing")
            case .progress: String(localized: "See your progress")
            }
        }

        var summary: String {
            switch self {
            case .understand: String(localized: "Insights, symptoms around each dose change and your week at a glance.")
            case .visit: String(localized: "A PDF report with charts, for 90 days or since your last visit, and a spreadsheet of everything.")
            case .reminders: String(localized: "Your own reminders and one on the day of your next dose step.")
            case .progress: String(localized: "Weight pace, body measurements, steps and private progress photos.")
            }
        }

        /// Every feature of the group, in full.
        var features: [String] {
            switch self {
            case .understand: [
                String(localized: "Your week at a glance: tablet, protein, water and symptoms, next to the week before"),
                String(localized: "Symptoms around each dose change, with days on every dose"),
                String(localized: "Insights: which foods and habits line up with your symptoms"),
            ]
            case .visit: [
                String(localized: "A PDF report with charts for 90 days or since your last visit"),
                String(localized: "Export everything to a spreadsheet (CSV)"),
            ]
            case .reminders: [
                String(localized: "Your own reminders: water, protein, vitamins, weigh-ins"),
                String(localized: "A reminder on the day of your next dose step"),
            ]
            case .progress: [
                String(localized: "Your weight trend: weekly pace and a 7-day average"),
                String(localized: "Body measurements and private progress photos"),
                String(localized: "Steps and strength training from Apple Health, next to your protein"),
            ]
            }
        }
    }

    /// The full list of what Plus adds, group by group.
    static var benefits: [String] { Group.allCases.flatMap(\.features) }

    /// The next dose step the prescriber planned (Plus). Kept on this phone only. Dawnwell reminds on the day;
    /// it never suggests a dose or a date.
    enum DoseStep {
        static let dayKey = "doseStepDay"
        static let labelKey = "doseStepLabel"
    }

    /// Where the paywall was opened from. Sent with the paywall_shown event to see which way in sells.
    enum Source: String, Identifiable {
        case insights, weekSummary = "week_summary", doseHistory = "dose_history", reportPDF = "report_pdf"
        case report90 = "report_90", csvExport = "csv_export", design
        case doseStep = "dose_step", reportCustom = "report_custom"
        case weightTrend = "weight_trend", body, reminders, movement
        /// Offered unasked: right after onboarding, and once on day 3–5 (see `SoftOffer`).
        case weekWidget = "week_widget", afterOnboarding = "after_onboarding", earlyDays = "early_days"

        var id: String { rawValue }
    }

    /// Plus offered without the user asking, at most twice: on the day they start (right after onboarding)
    /// and once more on day 3–5, when they have a few days of logs to see the value in.
    /// Only while the free week is still on offer for their Apple ID, and never to someone who already has Plus.
    enum SoftOffer {
        static let shownKey = "softOfferShown"
        /// Days since the start (day 1 is the start day) when the second offer may come up.
        static let earlyDays = 3...5

        /// Which offer is due now, if any. `shown` holds the sources already offered on this device.
        static func due(startedOn start: Date, now: Date, isPlus: Bool, trialEligible: Bool,
                        shown: Set<String>, calendar: Calendar = .current) -> Source? {
            guard !isPlus, trialEligible else { return nil }
            let from = calendar.startOfDay(for: start), to = calendar.startOfDay(for: now)
            guard let days = calendar.dateComponents([.day], from: from, to: to).day else { return nil }
            let day = days + 1
            if day == 1 { return shown.contains(Source.afterOnboarding.rawValue) ? nil : .afterOnboarding }
            if earlyDays.contains(day) { return shown.contains(Source.earlyDays.rawValue) ? nil : .earlyDays }
            return nil
        }

        /// The shown set is kept as one comma-separated string in UserDefaults.
        static func decode(_ raw: String) -> Set<String> { Set(raw.split(separator: ",").map(String.init)) }
        static func encode(_ shown: Set<String>) -> String { shown.sorted().joined(separator: ",") }
    }

    /// How much cheaper a year is than 12 months, in whole percent.
    static func yearlySaving(monthly: Decimal, yearly: Decimal) -> Int {
        let fullYear = monthly * 12
        guard fullYear > 0, yearly < fullYear else { return 0 }
        let ratio = NSDecimalNumber(decimal: (fullYear - yearly) / fullYear).doubleValue
        return Int((ratio * 100).rounded(.down))
    }

    /// The per-month price of a yearly plan, for display.
    static func perMonth(yearly: Decimal) -> Decimal {
        var raw = yearly / 12, out = Decimal()
        NSDecimalRound(&out, &raw, 2, .plain)
        return out
    }

    /// The buy button's text. The free week is promised only to someone Apple says can still get it:
    /// Apple gives one trial per Apple ID per subscription group, so after a trial or a past
    /// subscription the button shows the plain price instead.
    static func buyTitle(plan: Plan = .yearly, hasFreeTrial: Bool, eligibleForTrial: Bool, price: String) -> String {
        if plan == .lifetime { return String(localized: "Buy once for \(price)") }
        return hasFreeTrial && eligibleForTrial ? String(localized: "Start free week, then \(price)") : String(localized: "Subscribe for \(price)")
    }
}
