import SwiftData
import SwiftUI
import UserNotifications

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]

    var body: some View {
        Group {
            if profiles.first?.onboarded == true {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .background(Palette.bg)
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Plus is known before any screen asks, not only after the Report tab has been opened.
            if phase == .active { Task { await PlusStore.shared.refresh() } }
            // A new day may have started while the app was away: the widgets' copy follows.
            if phase != .inactive { WidgetSync.refresh() }
            // One local copy a day, taken when the app comes to the front.
            guard !Persistence.isSandboxed else { return }
            if phase == .active {
                DataSafety.takeDailyCopy(repo: Repository(context: context), copies: .standard)
                WaitActivityController.tidy()
                let unit = Repository(context: context).profile().weightUnit
                Task { await HealthWeight.shared.refresh(unit: unit) }
            }
            if phase != .inactive { syncReminders() }
            if phase == .background { Task { await HealthWriter.sync(repo: Repository(context: context)) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in zoneChanged() }
        // Any saved change (tablet taken, food logged, settings) can change what to remind about.
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
            guard !Persistence.isSandboxed else { return }
            syncReminders()
        }
    }

    /// The phone moved to another time zone: Foundation's cached zone is refreshed, then reminders are planned again.
    private func zoneChanged() {
        NSTimeZone.resetSystemTimeZone()
        guard !Persistence.isSandboxed else { return }
        syncReminders()
    }

    private func syncReminders() {
        let repo = Repository(context: context)
        Task { await ReminderScheduler.sync(repo: repo) }
    }
}

struct MainTabs: View {
    @State private var router = AppRouter.shared
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @AppStorage(Plus.SoftOffer.shownKey) private var softOfferShown = ""
    @State private var offer: Plus.Source?

    var body: some View {
        tabs
            .sheet(item: $offer) { PaywallView(source: $0) }
            // dawnwell://plus from the week widget, for someone without Plus.
            .onOpenURL { url in
                guard url.scheme == "dawnwell", url.host == "plus", !PlusStore.shared.isPlus else { return }
                offer = .weekWidget
            }
            .onChange(of: router.tab, initial: true) { _, tab in
                Analytics.send(.screenView, ["screen_name": Analytics.screenName(tab: tab)])
            }
            .task(id: scenePhase) {
                if scenePhase == .active { await offerPlusIfDue() }
            }
    }

    /// The free week, offered unasked right after onboarding and once on day 3–5. See `Plus.SoftOffer`.
    private func offerPlusIfDue() async {
        guard !Persistence.isSandboxed, offer == nil, let start = profiles.first?.createdAt else { return }
        let store = PlusStore.shared
        if store.products.isEmpty { await store.load() }
        let shown = Plus.SoftOffer.decode(softOfferShown)
        guard let due = Plus.SoftOffer.due(startedOn: start, now: Date(), isPlus: store.isPlus,
                                           trialEligible: store.trialEligible, shown: shown) else { return }
        // Let the first screen settle, and let the notification permission question (asked right after
        // onboarding) be answered first: reminders matter more than Plus, and two prompts at once lose both.
        try? await Task.sleep(for: .seconds(1.5))
        for _ in 0..<30 where await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined {
            try? await Task.sleep(for: .seconds(0.5))
        }
        try? await Task.sleep(for: .seconds(0.5))
        guard !Task.isCancelled, !store.isPlus else { return }
        softOfferShown = Plus.SoftOffer.encode(shown.union([due.rawValue]))
        offer = due
    }

    private var tabs: some View {
        TabView(selection: $router.tab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(0)
            ProgressScreen()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(1)
            ReportView()
                .tabItem { Label("Report", systemImage: "doc.text") }
                .tag(2)
            LearnView()
                .tabItem { Label("Learn", systemImage: "book") }
                .tag(3)
        }
    }
}

struct StorageProblemView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("We couldn't open your data")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Your logs are still on this phone and nothing was deleted. Close Dawnwell completely and open it again. If this keeps happening, update the app or contact support.")
                .font(.system(size: 15))
                .foregroundStyle(Palette.inkSoft)
        }
        .card()
        .padding(Metrics.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bg)
    }
}
