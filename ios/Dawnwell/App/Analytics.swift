import FirebaseAnalytics
import FirebaseCore
import Foundation
import StoreKit

/// Anonymous usage through Google Analytics for Firebase: which steps people reach, never what they log.
/// No health data ever goes in an event: no medication, dose, weight, food, symptom, note or time of a dose.
/// No IDFA (FirebaseAnalyticsCore, no AdSupport); IDFV and ad signals are off in Info.plist.
/// Only App Store installs send. Nothing is sent from TestFlight, without GoogleService-Info.plist,
/// in tests and demo runs, in Debug builds, on the simulator, or after the user turns it off in "Your data".
@MainActor
enum Analytics {
    nonisolated static let optOutKey = "analyticsOptedOut"

    enum Event: String, CaseIterable {
        case onboardingFinished = "onboarding_finished"
        case tabletTaken = "tablet_taken"
        case paywallShown = "paywall_shown"
        case purchaseCompleted = "purchase_completed"
        case purchaseRestored = "purchase_restored"
        case reportShared = "report_shared"
        case reviewPrompted = "review_prompted"
        /// "Share Dawnwell" in settings was tapped.
        case appShared = "app_shared"
        /// Which onboarding step was reached ("step": 1, 2), to see where people stop.
        case onboardingStep = "onboarding_step"
        /// Something added to the day ("section": meals, water, feelings, scale). Never what or how much.
        case entryAdded = "entry_added"
        /// The paywall closed without a purchase ("source").
        case paywallDismissed = "paywall_dismissed"
        /// A free week began ("plan", "source"). Sent with purchase_completed.
        case trialStarted = "trial_started"
        /// A tab opened ("screen_name"). Firebase's own screen event name.
        case screenView = "screen_view"
        /// A feature was used ("feature": csv_export, backup_export, backup_restore, health_connected,
        /// label_updated, next_step_set, report_90, report_since, learn_article). Never what it contained.
        case featureUsed = "feature_used"
        /// "I skipped today" on Today.
        case tabletSkipped = "tablet_skipped"
        /// The earlier-days screen opened ("from": today, medication, progress).
        case pastDaysOpened = "past_days_opened"
        /// A step of it was reached ("step": doses, days), to see where people stop.
        case pastDaysStep = "past_days_step"
        /// "Yes, every day" was used. Never how many days.
        case pastDaysAllTaken = "past_days_all_taken"
        /// It was closed from the day-by-day step. Never which days or what was entered.
        case pastDaysFinished = "past_days_finished"
        /// "Write to us" opened the mail app ("channel": mailto). Never what was written.
        case feedbackSent = "feedback_sent"
        /// "Where did you hear about Dawnwell?" was answered ("source": one of Acquisition.Source). Also a user property.
        case acquisitionSource = "acquisition_source"
    }

    private static var configured = false
    /// Set once AppTransaction says this is an App Store or TestFlight install (or the -AnalyticsDebug flag is on).
    /// TestFlight sends too, tagged build_type=testflight, so DevDash can filter it out.
    private static var isAppStore = false

    /// The `build_type` user property, so reports can keep only App Store installs.
    enum BuildType: String {
        case debug, testflight, appstore
    }

    nonisolated static var isDebugOrSimulator: Bool {
        #if DEBUG || targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// Debug builds and the simulator are `debug`; a sandbox install (TestFlight, Xcode) is `testflight`;
    /// a production App Store install is `appstore`. `environment` is nil until AppTransaction answers.
    nonisolated static func buildType(debugOrSimulator: Bool, environment: AppStore.Environment?) -> BuildType {
        if debugOrSimulator { return .debug }
        guard let environment else { return .appstore }
        return environment == .production ? .appstore : .testflight
    }

    /// GA4 `purchase` value: the full price. Sent only on a real charge; a free-trial start is `trial_started`.
    nonisolated static func purchaseValue(price: Decimal) -> Double {
        NSDecimalNumber(decimal: price).doubleValue
    }

    private static var configPath: String? { Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") }

    /// The build can send at all: it has the Firebase config and is a release build on a device.
    static var isAvailable: Bool {
        guard configPath != nil, !Persistence.isSandboxed else { return false }
        #if DEBUG || targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("-AnalyticsDebug")
        #else
        return true
        #endif
    }

    nonisolated static func isUserEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: optOutKey)
    }

    static func start() {
        guard isAvailable, !configured, let path = configPath,
              // A broken plist would crash FirebaseApp.configure(); this way there is just no analytics.
              let options = FirebaseOptions(contentsOfFile: path) else { return }
        FirebaseApp.configure(options: options)
        configured = true
        // Collection is off in Info.plist (FIREBASE_ANALYTICS_COLLECTION_ENABLED = false), but Firebase keeps the last
        // setAnalyticsCollectionEnabled across launches, so it starts off and is turned on only for an App Store install.
        FirebaseAnalytics.Analytics.setAnalyticsCollectionEnabled(false)
        // A provisional value before any event, refined once AppTransaction answers.
        setBuildType(buildType(debugOrSimulator: isDebugOrSimulator, environment: nil))
        Task {
            let environment = await appTransactionEnvironment()
            setBuildType(buildType(debugOrSimulator: isDebugOrSimulator, environment: environment))
            let forced = ProcessInfo.processInfo.arguments.contains("-AnalyticsDebug")
            guard forced || environment == .production || environment == .sandbox else { return }
            isAppStore = true
            applyUserChoice()
        }
    }

    /// The switch in "Your data".
    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(!enabled, forKey: optOutKey)
        guard configured, isAppStore else { return }
        applyUserChoice()
        if !enabled { FirebaseAnalytics.Analytics.resetAnalyticsData() }
    }

    /// The screen_name sent for each tab.
    nonisolated static let tabScreens = ["today", "progress", "report", "learn"]
    nonisolated static func screenName(tab: Int) -> String {
        tabScreens.indices.contains(tab) ? tabScreens[tab] : "other"
    }

    /// `parameters` must never carry anything the user logged. Plan and format names are fine.
    static func send(_ event: Event, _ parameters: [String: String] = [:]) {
        guard configured, isAppStore, isUserEnabled() else { return }
        FirebaseAnalytics.Analytics.logEvent(event.rawValue, parameters: parameters.isEmpty ? nil : parameters)
    }

    /// The answer to "Where did you hear about Dawnwell?": an event, and a user property so later events can be split by it.
    static func sendAcquisition(_ source: Acquisition.Source) {
        guard configured, isAppStore, isUserEnabled() else { return }
        FirebaseAnalytics.Analytics.setUserProperty(source.rawValue, forName: "acquisition_source")
        FirebaseAnalytics.Analytics.logEvent(Event.acquisitionSource.rawValue, parameters: ["source": source.rawValue])
    }

    /// Standard GA4 `purchase` next to purchase_completed, so revenue reports work. Not sent on restore.
    static func sendPurchase(_ product: Product) {
        guard configured, isAppStore, isUserEnabled() else { return }
        FirebaseAnalytics.Analytics.logEvent(AnalyticsEventPurchase, parameters: [
            AnalyticsParameterValue: purchaseValue(price: product.price),
            AnalyticsParameterCurrency: product.priceFormatStyle.currencyCode,
            AnalyticsParameterItems: [[AnalyticsParameterItemID: product.id, AnalyticsParameterItemName: product.id]],
        ])
    }

    private static func applyUserChoice() {
        FirebaseAnalytics.Analytics.setAnalyticsCollectionEnabled(isUserEnabled())
    }

    private static func setBuildType(_ type: BuildType) {
        FirebaseAnalytics.Analytics.setUserProperty(type.rawValue, forName: "build_type")
    }

    /// App Store and TestFlight installs send (build_type tells them apart); Xcode builds stay out.
    /// If the App Store can't be asked (offline on the very first launch), this is nil and nothing is sent that launch.
    private static func appTransactionEnvironment() async -> AppStore.Environment? {
        guard let result = try? await AppTransaction.shared else { return nil }
        switch result {
        case .verified(let t), .unverified(let t, _): return t.environment
        }
    }
}
