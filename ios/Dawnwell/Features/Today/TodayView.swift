import StoreKit
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.requestReview) private var requestReview
    @AppStorage(ReviewPrompt.lastAskedKey) private var reviewAskedVersion = ""
    @AppStorage(ReviewPrompt.reportSharedKey) private var reportShared = false
    @AppStorage(ReviewPrompt.paywallClosedKey) private var paywallClosedAt = 0.0
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @Query private var days: [DayLog]
    @Query private var foods: [FoodEntry]
    @Query private var symptoms: [SymptomEntry]
    @Query private var doseChanges: [DoseChange]
    /// The start day of the 30 days the user already said "Got it" to.
    @AppStorage("birthControlNoteSeen") private var birthControlSeen = ""
    @AppStorage(PastDays.dismissedKey) private var pastDaysDismissed = false
    @AppStorage(Acquisition.doneKey) private var acquisitionDone = false
    @Query private var weights: [WeightEntry]
    @State private var showPastDays = false
    @AppStorage(TravelTime.homeKey) private var homeZone = ""
    @AppStorage(TravelTime.lastSeenKey) private var lastSeenZone = ""
    @AppStorage(TravelTime.answeredKey) private var answeredZone = ""
    /// Bumped when the phone's time zone changes, so the card is worked out again.
    @State private var zoneTick = 0
    @AppStorage(RoughDay.key) private var roughDays = ""
    @AppStorage("roughOfferDismissedDay") private var roughOfferDismissed = ""
    /// The last two months of meals, for the one-tap "usual" foods.
    @Query private var foodHistory: [FoodEntry]

    private let key: String
    @State private var showFood = false
    @State private var symptomDetail: SymptomKind?

    init(day: String = DayKey.today()) {
        key = day
        _foods = Query(filter: #Predicate<FoodEntry> { $0.day == day }, sort: \.at)
        let since = Calendar.current.date(byAdding: .day, value: -FoodHistory.windowDays, to: Date()) ?? .distantPast
        _foodHistory = Query(filter: #Predicate<FoodEntry> { $0.at >= since }, sort: \.at, order: .reverse)
        _symptoms = Query(filter: #Predicate<SymptomEntry> { $0.day == day }, sort: \.at)
    }

    private var repo: Repository { Repository(context: context) }
    private var profile: Profile? { profiles.first }
    private var today: DayLog? { days.first { $0.day == key } }
    private var protein: Int { foods.reduce(0) { $0 + $1.protein } }
    private var rough: Bool { RoughDay.contains(roughDays, day: key) }
    private var offerRough: Bool {
        roughOfferDismissed != key
            && RoughDay.shouldOffer(severities: symptoms.filter { $0.kind != .good }.map(\.severity), isOn: rough)
    }
    private var usuals: [FoodHistory.Usual] {
        FoodHistory.usuals(foodHistory.map { FoodHistory.Row(name: $0.name, protein: $0.protein, at: $0.at) })
    }

    var body: some View {
        NavigationStack {
            content
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: String.self) { route in
                    if route == "medication" { MedicationView() }
                    if route == "data" { DataView() }
                }
                .sheet(isPresented: $showFood) { LogFoodView(day: key) }
                .sheet(item: $symptomDetail) { kind in SymptomDetailView(day: key, initial: kind) }
                .sheet(isPresented: $showPastDays) { PastDaysView(source: "today") }
                .onAppear { if lastSeenZone.isEmpty { lastSeenZone = TimeZone.autoupdatingCurrent.identifier } }
                .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in zoneTick += 1 }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                header
                WeekStrip(taken: Set(days.filter { $0.takenAt != nil }.map(\.day)))
                if let profile {
                    if profile.remindRefill, let left = profile.tabletsLeft, left <= Catalog.refillAt {
                        NavigationLink(value: "medication") {
                            HStack {
                                Text("\(left) tablets left. Time to ask for a refill.").font(.subheadline.weight(.bold))
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .foregroundStyle(Palette.warmInk)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 52)
                            .background(Palette.warmSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                FoldColumns {
                    VStack(alignment: .leading, spacing: Metrics.gap) {
                        if let profile {
                            TabletCard(profile: profile, day: today, onTake: take, onUndo: undo, onSkip: skip)
                            if rough { roughCard } else if offerRough { roughOffer }
                            if travelAsk { travelCard }
                            if let note = LabelRules.birthControlNote(medication: profile.medication, started: profile.createdAt,
                                                                      doseChanges: doseChanges.filter { !EarlierMedicine.isEarlier($0.label) }.map(\.from)),
                               birthControlSeen != note.from {
                                birthControlCard(note)
                            }
                            if offerPastDays {
                                pastDaysCard
                            } else if Acquisition.shouldAsk(onboarded: profile.onboarded, createdAt: profile.createdAt, done: acquisitionDone) {
                                acquisitionCard
                            }
                            proteinCard(target: profile.proteinTarget)
                        }
                    }
                    VStack(alignment: .leading, spacing: Metrics.gap) {
                        if let profile {
                            HStack(spacing: 12) {
                                // On a rough day only water stays: it is the one that helps with how you feel.
                                MiniCounter(title: String(localized: "Water"), value: today?.water ?? 0, goal: profile.waterTarget, unit: String(localized: "glasses"),
                                            less: "Less water", more: "More water") { delta in
                                    repo.updateDay(key) { $0.water = max(0, $0.water + delta) }
                                    if delta > 0 { Analytics.send(.entryAdded, ["section": "water"]) }
                                }
                                if !rough { MiniCounter(title: String(localized: "Fiber"), value: today?.fiber ?? 0, goal: profile.fiberTarget, unit: String(localized: "g"),
                                            less: "Less fiber", more: "More fiber", step: 5) { delta in
                                    repo.updateDay(key) { $0.fiber = max(0, $0.fiber + delta) }
                                    if delta > 0 { Analytics.send(.entryAdded, ["section": "fiber"]) }
                                } }
                            }
                            if !rough { MiniCounter(title: String(localized: "Strength"), value: today?.strength ?? 0, goal: nil, unit: String(localized: "min"),
                                        less: "Less strength training", more: "More strength training", step: 10) { delta in
                                repo.updateDay(key) { $0.strength = max(0, $0.strength + delta) }
                                if delta > 0 { Analytics.send(.entryAdded, ["section": "strength"]) }
                            } }
                            BowelCard(count: today?.bowel, daysSince: Bowel.daysSince(days.filter { ($0.bowel ?? 0) > 0 && $0.day < key }.map(\.day).max())) { n in
                                repo.setBowel(n, day: key)
                                Analytics.send(.entryAdded, ["section": "bowel"])
                            }
                        }
                        noiseCard
                        symptomsCard
                    }
                }
            }
            .padding(Metrics.gutter)
        }
        .background(Palette.bg)
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                // One line: on iPhone Duo's outer display a long word ("Goedemorgen") broke in the middle.
                Text(Logic.greeting()).font(.system(size: 28, weight: .heavy)).foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Spacer()
            let streak = Logic.streak(takenDays: Set(days.filter { $0.takenAt != nil }.map(\.day)))
            Text("\(streak)-day streak")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Palette.accentDark)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Palette.accentSoft, in: Capsule())
            NavigationLink(value: "medication") {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 44, height: 44)
                    .background(Palette.card, in: Circle())
            }
            .accessibilityLabel("Medication and reminders")
            .accessibilityIdentifier("medication")
        }
    }

    private func proteinCard(target: Int) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                RingView(progress: Double(protein) / Double(max(1, target))) {
                    VStack(spacing: 0) {
                        Text("\(protein)").font(.system(size: 26, weight: .heavy)).foregroundStyle(Palette.ink)
                        if rough { Text("g so far").font(.caption).foregroundStyle(Palette.muted) }
                        else { Text("of \(target) g").font(.caption).foregroundStyle(Palette.muted) }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Protein today").font(.subheadline.weight(.bold)).foregroundStyle(Palette.inkSoft)
                    Group {
                        if rough {
                            Text("Any protein counts today.")
                        } else if protein >= target {
                            Text("Target reached. Nice work.")
                        } else {
                            Text("\(target - protein) g to go. Protein helps you keep muscle.")
                        }
                    }
                    .foregroundStyle(Palette.inkSoft)
                }
            }
            FlowLayout {
                ForEach(FoodHistory.chips(usuals)) { f in
                    Button {
                        repo.addFood(f, meal: Meal.at(Date()), day: key)
                        Analytics.send(.entryAdded, ["section": "meals"])
                    } label: {
                        HStack(spacing: 6) {
                            Text("+\(f.protein) g").font(.system(size: 14, weight: .heavy)).foregroundStyle(Palette.warmDark)
                            Text(f.shortName).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.ink)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Palette.warmSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Palette.warmLight, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add \(f.shortName), \(f.protein) grams protein")
                }
            }
            if !foods.isEmpty { mealList }
            Button("Add a meal") { showFood = true }.buttonStyle(FilledButtonStyle(kind: .secondary))
        }
        .card()
    }

    /// What was eaten today, in the order it was logged. Meals written in words show here too.
    private var mealList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(foods, id: \.entryID) { f in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Loc.text(f.name)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(f.meal.label).font(.caption).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    if f.protein > 0 {
                        Text("\(f.protein) g").font(.subheadline.weight(.heavy)).foregroundStyle(Palette.warmDark)
                    }
                    Button { repo.deleteFood(f) } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(Text("Remove \(Loc.text(f.name))"))
                }
            }
        }
    }

    private var noiseCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Food noise").font(.system(size: 17, weight: .heavy))
                Spacer()
                if let n = today?.foodNoise {
                    Text(Catalog.noiseWords[n]).font(.subheadline.weight(.bold)).foregroundStyle(Palette.muted)
                }
            }
            Text("How loud are thoughts about food today?").font(.footnote).foregroundStyle(Palette.muted)
            ScaleView(value: today?.foodNoise, words: Catalog.noiseWords) { n in
                repo.updateDay(key) { $0.foodNoise = n }
                Analytics.send(.entryAdded, ["section": "noise"])
            }
        }
        .card()
    }

    /// Foundayo's label: birth control pills may work less well for 30 days after the start and each dose increase.
    private func birthControlCard(_ note: LabelRules.BirthControlNote) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Birth control pills", systemImage: "info.circle.fill")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Palette.sandInk)
            Text("The Foundayo label says birth control pills may work less well for 30 days after you start and after each dose increase. If you use them, it advises a non-oral method or adding a barrier method, such as condoms, until \(note.until.formatted(.dateTime.month(.abbreviated).day())). Ask your prescriber.")
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Got it") { birthControlSeen = note.from }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Palette.sand)
    }

    /// Shown until the user fills in something from before setup, or taps "Not now".
    /// Reads the queried rows so it updates as soon as a past day is saved.
    private var offerPastDays: Bool {
        guard !pastDaysDismissed, profile?.onboarded == true, let created = profile?.createdAt else { return false }
        let setup = DayKey.of(created)
        let earlier = days.contains { $0.day < setup && ($0.takenAt != nil || $0.skipped) }
            || weights.contains { $0.day < setup } || doseChanges.contains { $0.from < setup }
        return !earlier
    }

    /// The phone moved to a clearly different time zone and the user still follows the phone's clock.
    private var travelAsk: Bool {
        _ = zoneTick
        return TravelTime.shouldAsk(homeID: homeZone, lastSeen: lastSeenZone, answered: answeredZone, current: .autoupdatingCurrent)
    }

    private var travelCard: some View {
        let here = TravelTime.place(.autoupdatingCurrent)
        let old = TravelTime.place(TimeZone(identifier: lastSeenZone) ?? .autoupdatingCurrent)
        return VStack(alignment: .leading, spacing: 10) {
            Label("New time zone", systemImage: "globe.europe.africa")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Your phone is now on \(here) time. Keep your tablet reminder on \(old) time, or follow this clock?")
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                Button("Keep \(old) time") { answerTravel(keepHome: true) }
                    .buttonStyle(FilledButtonStyle(kind: .secondary))
                    .accessibilityIdentifier("travel-keep-home")
                Button("Use local time") { answerTravel(keepHome: false) }
                    .buttonStyle(FilledButtonStyle())
                    .accessibilityIdentifier("travel-use-local")
            }
        }
        .card()
    }

    private func answerTravel(keepHome: Bool) {
        let here = TimeZone.autoupdatingCurrent.identifier
        withAnimation {
            if keepHome, TimeZone(identifier: lastSeenZone) != nil { homeZone = lastSeenZone }
            answeredZone = here
            lastSeenZone = here
        }
        Analytics.send(.featureUsed, ["feature": keepHome ? "travel_home_time" : "travel_local_time"])
        let r = repo
        Task { await ReminderScheduler.sync(repo: r) }
    }

    private var pastDaysCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Started before Dawnwell?", systemImage: "calendar.badge.clock")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Add your earlier weeks: tablet days, doses and weight. Your history and visit report will show the whole picture.")
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Later") { withAnimation { pastDaysDismissed = true } }
                    .buttonStyle(FilledButtonStyle(kind: .secondary))
                Button("Add earlier days") { showPastDays = true }
                    .buttonStyle(FilledButtonStyle())
                    .accessibilityIdentifier("past-days-today")
            }
        }
        .card()
    }

    /// One optional question, answered with a tap or skipped. Never asked again either way.
    private var acquisitionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Where did you hear about Dawnwell?", systemImage: "megaphone")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Optional. It helps a one-person team know where to talk about the app. Only your answer is sent, never anything you log.")
                .font(.subheadline)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout {
                ForEach(Acquisition.Source.allCases) { source in
                    ChipView(label: source.label, selected: false) {
                        Analytics.sendAcquisition(source)
                        withAnimation { acquisitionDone = true }
                    }
                    .accessibilityIdentifier("acquisition-\(source.rawValue)")
                }
            }
            Button("Not now") { withAnimation { acquisitionDone = true } }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
        }
        .card()
    }

    private var symptomsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How do you feel?").font(.system(size: 17, weight: .heavy))
                Spacer()
                Button("Add details") {
                    symptomDetail = symptoms.first { $0.kind != .good }?.kind ?? .nausea
                }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
            }
            FlowLayout {
                ForEach(SymptomKind.allCases) { kind in
                    ChipView(label: kind.label, selected: symptoms.contains { $0.kind == kind }, warm: kind != .good) {
                        let adding = !symptoms.contains { $0.kind == kind }
                        repo.toggleSymptom(kind, day: key)
                        if adding { Analytics.send(.entryAdded, ["section": "feelings"]) }
                    }
                }
            }
            if !rough, !offerRough, symptoms.contains(where: { $0.kind != .good }) {
                Button("Mark today as a rough day") { setRough(true) }
                    .font(.subheadline.weight(.bold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("rough-mark")
            }
        }
        .card()
    }

    // MARK: Rough day

    private var roughCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("A rough day", systemImage: "cloud.fill")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Palette.warmInk)
            Text("Targets are paused today. Log what you can: any bit counts.")
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Back to normal") { setRough(false) }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("rough-off")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Palette.warmSoft)
        .accessibilityElement(children: .contain)
    }

    private var roughOffer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Is it a rough day?", systemImage: "cloud")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(Palette.warmInk)
            Text("Pause today's targets and the protein reminder. You can switch back any time.")
                .font(.subheadline)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("Pause targets") { setRough(true) }
                    .buttonStyle(FilledButtonStyle())
                    .accessibilityIdentifier("rough-on")
                Button("Not now") { roughOfferDismissed = key }
                    .buttonStyle(FilledButtonStyle(kind: .secondary))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Palette.warmSoft)
        .accessibilityElement(children: .contain)
    }

    private func setRough(_ on: Bool) {
        roughDays = RoughDay.setting(on, day: key, in: roughDays)
        if on { Analytics.send(.featureUsed, ["feature": "rough_day"]) }
        let r = repo
        Task { await ReminderScheduler.sync(repo: r) }
    }

    // MARK: Actions

    private func take() {
        let now = Date()
        guard repo.logTabletTaken(day: key, at: now) else { return }
        if let p = profile { WaitActivityController.start(takenAt: now, waitMinutes: p.waitMinutes, medication: p.medication.label) }
        Analytics.send(.tabletTaken, ["from": "app"])
        askForReviewIfDue()
    }

    private func askForReviewIfDue() {
        guard !Persistence.isSandboxed else { return }
        let streak = Logic.streak(takenDays: Set(days.filter { $0.takenAt != nil }.map(\.day)).union([key]))
        let version = ReviewPrompt.currentVersion
        guard let reason = ReviewPrompt.reason(
            streak: streak, reportShared: reportShared, lastAskedVersion: reviewAskedVersion, currentVersion: version,
            worstSymptomToday: symptoms.map(\.severity).max() ?? 0,
            paywallClosedAt: paywallClosedAt > 0 ? Date(timeIntervalSince1970: paywallClosedAt) : nil
        ) else { return }
        reviewAskedVersion = version
        reportShared = false
        Analytics.send(.reviewPrompted, ["reason": reason.rawValue])
        Task {
            // Let the card settle into the wait timer first.
            try? await Task.sleep(for: .seconds(2))
            requestReview()
        }
    }

    private func undo() {
        repo.updateDay(key) { $0.takenAt = nil }
        if let p = profile, let left = p.tabletsLeft { p.tabletsLeft = left + 1; repo.save() }
        WaitActivityController.end()
    }

    private func skip() {
        repo.updateDay(key) { $0.skipped = true }
        Analytics.send(.tabletSkipped)
    }
}

struct TabletCard: View {
    let profile: Profile
    let day: DayLog?
    let onTake: () -> Void
    let onUndo: () -> Void
    let onSkip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let state = TabletState.of(
                takenAt: day?.takenAt, skipped: day?.skipped ?? false, waitMinutes: profile.waitMinutes,
                doseHour: profile.doseHour, doseMinute: profile.doseMinute, now: context.date
            )
            content(state, now: context.date)
        }
    }

    @ViewBuilder
    private func content(_ state: TabletState, now: Date) -> some View {
        switch state {
        case .pending(let overdue):
            VStack(alignment: .leading, spacing: 12) {
                let due = Logic.clock(hour: profile.doseHour, minute: profile.doseMinute)
                Group { if overdue { Text("Due at \(due) · not logged") } else { Text("Today's tablet") } }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(overdue ? Palette.warmInk : Color.white.opacity(0.85))
                Group {
                    if overdue { Text("Did you take your tablet this morning?") }
                    else if profile.waitMinutes == 0 { Text("Time for today's tablet") }
                    else { Text("Take it on an empty stomach") }
                }
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(overdue ? Palette.ink : Color.white)
                Group {
                    if overdue {
                        Text("If you missed it, follow the missed-dose instructions on your label. Don't take two to catch up.")
                    } else if profile.waitMinutes == 0 {
                        Text("Take it as your label says. No wait before food is set.")
                    } else {
                        Text("With a small sip of water, then wait \(profile.waitMinutes) min before food, drinks or other medicines.")
                    }
                }
                .font(.system(size: 15))
                .foregroundStyle(overdue ? Palette.inkSoft : Color.white.opacity(0.9))
                Button(action: onTake) { overdue ? Text("Yes, I took it") : Text("I took it") }
                    .buttonStyle(FilledButtonStyle(kind: overdue ? .primary : .light))
                if overdue {
                    Button("I skipped today", action: onSkip).buttonStyle(FilledButtonStyle(kind: .secondary))
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(overdue ? Palette.card : Palette.accent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(overdue ? Palette.warm : Color.clear, lineWidth: 2))

        case .skipped:
            VStack(alignment: .leading, spacing: 8) {
                Text("Skipped today").font(.system(size: 20, weight: .heavy)).foregroundStyle(Palette.ink)
                Text("Logged as skipped. Your visit summary will show it.").foregroundStyle(Palette.inkSoft)
                Button("Actually, I took it", action: onTake).buttonStyle(FilledButtonStyle(kind: .secondary))
            }
            .card()

        case .waiting(let until):
            let total = TimeInterval(profile.waitMinutes * 60)
            let remaining = until.timeIntervalSince(now)
            VStack(alignment: .leading, spacing: 16) {
                if let taken = day?.takenAt {
                    let time = taken.formatted(date: .omitted, time: .shortened)
                    Text("Taken at \(time) · empty-stomach wait")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                HStack(spacing: 20) {
                    RingView(progress: 1 - remaining / max(1, total), size: 120, stroke: 10, color: .white, track: .white.opacity(0.2)) {
                        VStack(spacing: 0) {
                            Text(Logic.countdown(remaining))
                                .font(.system(size: 28, weight: .heavy).monospacedDigit())
                                .foregroundStyle(.white)
                            Text("left").font(.caption).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Breakfast at").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                        Text(until.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("No food, coffee or other medicines yet.").font(.footnote).foregroundStyle(.white.opacity(0.85))
                    }
                }
                Button("Logged by mistake? Undo", action: onUndo)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .underline()
                    .frame(minHeight: 44)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

        case .clear:
            VStack(alignment: .leading, spacing: 8) {
                if let taken = day?.takenAt {
                    let time = taken.formatted(date: .omitted, time: .shortened)
                    Label("Taken at \(time)", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Text("You're clear to eat").font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                Text("Start with protein: about 30 g at breakfast helps protect muscle.").foregroundStyle(.white.opacity(0.9))
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.accent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
    }
}

struct WeekStrip: View {
    let taken: Set<String>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DayKey.last(7), id: \.self) { d in
                let key = DayKey.of(d)
                let isToday = key == DayKey.today()
                VStack(spacing: 4) {
                    Text(d.formatted(.dateTime.weekday(.abbreviated)).prefix(2))
                        .font(.system(size: 12, weight: .semibold))
                    Text(d.formatted(.dateTime.day()))
                        .font(.system(size: 17, weight: .heavy))
                    Circle()
                        .fill(taken.contains(key) ? Palette.warm : (isToday ? Palette.onInk.opacity(0.4) : Palette.line))
                        .frame(width: 6, height: 6)
                }
                .foregroundStyle(isToday ? Palette.onInk : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 68)
                .background(isToday ? Palette.ink : Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibility(d, taken: taken.contains(key)))
            }
        }
    }

    private func accessibility(_ d: Date, taken: Bool) -> Text {
        let date = d.formatted(date: .complete, time: .omitted)
        return taken ? Text("\(date), tablet taken") : Text("\(date), tablet not logged")
    }
}

/// Bowel movements today, with the days since the last one when it has been a while.
struct BowelCard: View {
    let count: Int?
    /// Days since the last day before today with a movement logged.
    let daysSince: Int?
    let set: (Int?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Bowel movements").font(.subheadline.weight(.bold)).foregroundStyle(Palette.inkSoft)
                Spacer()
                Text(count.map { "\($0)" } ?? "–").font(.system(size: 26, weight: .heavy)).foregroundStyle(Palette.ink)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                Button { set(0) } label: {
                    Text("None today").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(count == 0 ? Palette.accentDark : Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(count == 0 ? Palette.accentSoft : Palette.neutralSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(count == 0 ? .isSelected : [])
                Button { set(max(0, (count ?? 0) - 1)) } label: {
                    Image(systemName: "minus").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
                        .frame(width: 56, height: 44)
                        .background(Palette.neutralSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled((count ?? 0) == 0)
                .accessibilityLabel("One fewer")
                Button { set((count ?? 0) + 1) } label: {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.ink)
                        .frame(width: 56, height: 44)
                        .background(Palette.neutralSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("One more")
                .accessibilityIdentifier("bowel-plus")
            }
            if (count ?? 0) == 0, let d = daysSince, d >= Bowel.noteAfter {
                let days = d
                Text("\(days) days since the last one. Water, fiber and a walk often help. If it lasts or hurts, contact your care team.")
                    .font(.footnote).foregroundStyle(Palette.warmInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else if count == nil, let d = daysSince, d >= 1 {
                let days = d
                Text("Last one \(days) days ago.").font(.footnote).foregroundStyle(Palette.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

struct MiniCounter: View {
    /// Already in the user's language.
    let title: String
    let value: Int
    let goal: Int?
    let unit: String
    let less: LocalizedStringKey
    let more: LocalizedStringKey
    var step = 1
    let change: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Palette.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(value)").font(.system(size: 26, weight: .heavy)).foregroundStyle(Palette.ink)
                Text(goal.map { "/ \($0) \(unit)" } ?? unit).font(.footnote).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 8) {
                counterButton("minus", less) { change(-step) }
                counterButton("plus", more) { change(step) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous))
    }

    private func counterButton(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.neutralSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
