import SwiftData
import SwiftUI

struct MedicationView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @Query(sort: [SortDescriptor(\DoseChange.from, order: .reverse), SortDescriptor(\DoseChange.at, order: .reverse)]) private var history: [DoseChange]

    @State private var editing = false
    @State private var medication: Medication = .oralSemaglutide
    @State private var dose = ""
    @State private var packCount = ""
    @AppStorage(NotificationActions.weeklyKey) private var remindWeekly = true
    @AppStorage(NotificationActions.checkInKey) private var remindCheckIn = true
    @AppStorage(TravelTime.homeKey) private var homeZone = ""
    @AppStorage(TravelTime.lastSeenKey) private var lastSeenZone = ""
    @AppStorage(TravelTime.answeredKey) private var answeredZone = ""
    @AppStorage(Plus.DoseStep.dayKey) private var stepDay = ""
    @AppStorage(Plus.DoseStep.labelKey) private var stepLabel = ""
    @State private var store = PlusStore.shared
    @State private var paywall: Plus.Source?
    @State private var editingStep = false
    @State private var stepDate = Calendar.current.date(byAdding: .day, value: 28, to: Date()) ?? Date()
    @State private var stepDose = ""
    @State private var showPastDays = false
    @State private var showCustom = false
    @State private var showCost = false

    private var repo: Repository { Repository(context: context) }

    private var supportMail: URL? { mail(subject: "Dawnwell feedback") }

    private func mail(subject: String) -> URL? {
        let info = Bundle.main.infoDictionary
        var sys = utsname()
        uname(&sys)
        let model = withUnsafeBytes(of: &sys.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return Support.mailURL(
            appVersion: info?["CFBundleShortVersionString"] as? String ?? "?",
            build: info?["CFBundleVersion"] as? String ?? "?",
            system: UIDevice.current.systemVersion,
            device: model,
            subject: subject
        )
    }

    var body: some View {
        ScrollView {
            if let p = profiles.first {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    FoldColumns {
                        VStack(alignment: .leading, spacing: Metrics.gap) {
                            hero(p)
                            if editing { editor }
                            schedule(p)
                            labelRules(p)
                            tablets(p)
                            doseHistory
                            nextStep
                            sectionHeader(Text("Reminders"))
                            reminders(p)
                            Button { if store.isPlus { showCustom = true } else { paywall = .reminders } } label: {
                                HStack {
                                    let count = CustomReminder.load().filter(\.on).count
                                    Group {
                                        if store.isPlus { labelled("Your reminders", count == 0 ? "Water, protein, vitamins, weigh-ins" : "\(count) on") }
                                        else { labelled("Your reminders · Plus", "Water, protein, vitamins, weigh-ins") }
                                    }
                                    Spacer()
                                    Image(systemName: store.isPlus ? "chevron.right" : "lock.fill").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("custom-reminders")
                        }
                        VStack(alignment: .leading, spacing: Metrics.gap) {
                            sectionHeader(Text("Your history"))
                            Button { showPastDays = true } label: {
                                HStack {
                                    labelled("Add earlier days", "Tablet days, doses and weight from before Dawnwell or days you missed")
                                    Spacer()
                                    Image(systemName: "calendar.badge.plus").foregroundStyle(Palette.accentText)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("past-days-medication")
                            Button { showCost = true } label: {
                                HStack {
                                    labelled("Cost of your tablets", "What a pack costs and what you have spent")
                                    Spacer()
                                    Image(systemName: "creditcard").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("cost-row")
                            NavigationLink(value: "data") {
                                HStack {
                                    labelled("Your data", "Backup file and copies on this phone")
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            sectionHeader(Text("Help and feedback"))
                            if let mail = supportMail {
                                Button {
                                    openURL(mail) { opened in
                                        if opened { Analytics.send(.feedbackSent, ["channel": "mailto"]) }
                                    }
                                } label: {
                                    HStack {
                                        labelled("Write to us", "\(Support.email)")
                                        Spacer()
                                        Image(systemName: "envelope").foregroundStyle(Palette.muted)
                                    }
                                    .card()
                                }
                                .buttonStyle(.plain)
                            }
                            if let missing = mail(subject: "Dawnwell: what is missing?") {
                                Button {
                                    openURL(missing) { opened in
                                        if opened { Analytics.send(.feedbackSent, ["channel": "missing"]) }
                                    }
                                } label: {
                                    HStack {
                                        labelled("What is missing?", "Tell us what you would like Dawnwell to do")
                                        Spacer()
                                        Image(systemName: "lightbulb").foregroundStyle(Palette.muted)
                                    }
                                    .card()
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("missing-row")
                            }
                            Link(destination: ReviewPrompt.writeReviewURL) {
                                HStack {
                                    labelled("Rate Dawnwell", "A review helps other people on GLP-1 tablets find the app")
                                    Spacer()
                                    Image(systemName: "star").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            ShareLink(item: Support.appStore, message: Text(Support.shareMessage)) {
                                HStack {
                                    labelled("Share Dawnwell", "Know someone on a GLP-1 tablet? Send them the app")
                                    Spacer()
                                    Image(systemName: "square.and.arrow.up").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            .simultaneousGesture(TapGesture().onEnded { Analytics.send(.appShared) })
                            Link(destination: Support.privacyPolicy) {
                                HStack {
                                    labelled("Privacy policy", "Your data stays on your phone and in your iCloud")
                                    Spacer()
                                    Image(systemName: "arrow.up.right").foregroundStyle(Palette.muted)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Dawnwell only records what your prescriber set. Talk to them before changing anything.")
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                .padding(Metrics.gutter)
            }
        }
        .background(Palette.bg)
        .sheet(item: $paywall) { PaywallView(source: $0) }
        .sheet(isPresented: $showPastDays) { PastDaysView(source: "medication") }
        .sheet(isPresented: $showCustom) { CustomRemindersView() }
        .sheet(isPresented: $showCost) { CostView() }
        .navigationTitle("Medication")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A small heading over a group of cards, so a long screen is easy to scan.
    private func sectionHeader(_ title: Text) -> some View {
        title
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Palette.inkSoft)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private func hero(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your tablet").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.8))
            Text(p.medication.label).font(.system(size: 26, weight: .heavy)).foregroundStyle(.white)
            let time = Logic.clock(hour: p.doseHour, minute: p.doseMinute)
            Group {
                if p.doseLabel.isEmpty {
                    Text("Every day at \(time)")
                } else {
                    Text("\(p.doseLabel) · every day at \(time)")
                }
            }
            .foregroundStyle(.white.opacity(0.9))
            if !editing {
                Button("Update from my label") {
                    medication = p.medication
                    dose = p.doseLabel
                    editing = true
                }
                .buttonStyle(FilledButtonStyle(kind: .light))
                .padding(.top, 8)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Copy from your prescription label").font(.system(size: 15, weight: .heavy))
            Picker("Medication", selection: $medication) {
                ForEach(Medication.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            TextField("Dose, e.g. 7 mg", text: $dose).fieldStyle()
            Text("Only change this when your prescriber changes your dose.").font(.footnote).foregroundStyle(Palette.muted)
            HStack {
                Button("Cancel") { editing = false }.buttonStyle(FilledButtonStyle(kind: .secondary))
                Button("Save") {
                    repo.updateTablet(medication: medication, doseLabel: dose)
                    Analytics.send(.featureUsed, ["feature": "label_updated"])
                    editing = false
                }
                .buttonStyle(FilledButtonStyle())
            }
        }
        .card()
    }

    private func schedule(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                labelled("Usual time", "Your tablet reminder follows this")
                Spacer()
                DatePicker("Usual time", selection: Binding(
                    get: { Calendar.current.date(bySettingHour: p.doseHour, minute: p.doseMinute, second: 0, of: Date()) ?? Date() },
                    set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        p.doseHour = c.hour ?? p.doseHour
                        p.doseMinute = c.minute ?? p.doseMinute
                        repo.save()
                    }
                ), displayedComponents: .hourAndMinute)
                .labelsHidden()
            }
            Divider()
            HStack {
                labelled("Wait before eating", "As written on your label")
                Spacer()
                StepperView(value: Binding(get: { p.waitMinutes }, set: { p.waitMinutes = $0; repo.save() }),
                            unit: String(localized: "min"), step: 5, range: 0...120)
            }
        }
        .card()
    }

    /// What the label says about taking this tablet. Only repeats the label.
    private func labelRules(_ p: Profile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("From the label").font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.ink)
            ForEach(LabelRules.lines(for: p.medication), id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.footnote).foregroundStyle(Palette.accentText)
                    Text(line).font(.subheadline).foregroundStyle(Palette.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("A summary of the US prescribing information. Your prescriber's instructions come first.")
                .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    private func tablets(_ p: Profile) -> some View {
        let low = (p.tabletsLeft ?? Int.max) <= Catalog.refillAt
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                labelled("Tablets left", p.tabletsLeft == nil
                         ? "Add your pack to get a refill heads-up"
                         : low ? "Time to ask for a refill" : "About \(p.tabletsLeft ?? 0) days left")
                Spacer()
                Text(p.tabletsLeft.map(String.init) ?? "–")
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(low ? Palette.warmDark : Palette.ink)
            }
            HStack {
                TextField("Tablets in new pack", text: $packCount).keyboardType(.numberPad).fieldStyle()
                Button("Add") {
                    repo.addTablets(Int(packCount) ?? 0)
                    packCount = ""
                }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
                .frame(width: 88)
            }
        }
        .card(low ? Palette.warmSoft : Palette.card)
    }

    private func reminders(_ p: Profile) -> some View {
        VStack(spacing: 0) {
            let time = Logic.clock(hour: p.doseHour, minute: p.doseMinute)
            toggle("Tablet reminder", "Every day at \(time)",
                   Binding(get: { p.remindTablet }, set: { p.remindTablet = $0; repo.save() }))
            travelToggle(p)
            toggle("Wait is over", "Tells you when you can eat",
                   Binding(get: { p.remindWaitOver }, set: { p.remindWaitOver = $0; repo.save() }))
            toggle("Protein check", "At 3 PM",
                   Binding(get: { p.remindProtein }, set: { p.remindProtein = $0; repo.save() }))
            toggle("Refill heads-up", "Shown on Today at \(Catalog.refillAt) tablets",
                   Binding(get: { p.remindRefill }, set: { p.remindRefill = $0; repo.save() }))
            toggle("Your week", "Sunday at 6 PM, a look back at your week",
                   Binding(get: { remindWeekly }, set: { remindWeekly = $0; let r = repo; Task { await ReminderScheduler.sync(repo: r) } }))
            toggle("Check-in", "Once, after two days without Dawnwell",
                   Binding(get: { remindCheckIn }, set: { remindCheckIn = $0; let r = repo; Task { await ReminderScheduler.sync(repo: r) } }))
        }
        .card()
    }

    /// Keeps the tablet reminder on the clock of the place the user lives, for a trip across time zones.
    private func travelToggle(_ p: Profile) -> some View {
        let on = TravelTime.home(homeZone) != nil
        return Toggle(isOn: Binding(get: { on }, set: { newValue in
            let here = TimeZone.autoupdatingCurrent.identifier
            homeZone = newValue ? here : ""
            lastSeenZone = here
            answeredZone = here
            Analytics.send(.featureUsed, ["feature": newValue ? "travel_home_time" : "travel_local_time"])
            let r = repo; Task { await ReminderScheduler.sync(repo: r) }
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep home time on trips").font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.ink)
                Group {
                    if let zone = TravelTime.home(homeZone) {
                        let clock = TravelTime.clock(hour: p.doseHour, minute: p.doseMinute, in: zone)
                        Text("The tablet reminder stays at \(clock) in \(TravelTime.place(zone)).")
                    } else {
                        Text("The tablet reminder follows your phone's clock.")
                    }
                }
                .font(.footnote).foregroundStyle(Palette.muted)
            }
        }
        .frame(minHeight: 60)
        .accessibilityIdentifier("travel-home-toggle")
    }

    private var doseHistory: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dose history").font(.subheadline.weight(.bold)).foregroundStyle(Palette.inkSoft)
            VStack(alignment: .leading, spacing: 8) {
                if history.isEmpty {
                    Text("Your dose changes will show here, for your visit summary.").font(.footnote).foregroundStyle(Palette.muted)
                }
                ForEach(Array(history.enumerated()), id: \.offset) { i, h in
                    HStack {
                        Text(Loc.doseDaily(h.label)).fontWeight(i == 0 ? .bold : .regular)
                        Spacer()
                        let date = DayKey.date(h.from).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? h.from
                        let day = DoseHistory.days(from: h.from, through: DayKey.today())
                        Group { if i == 0 && day > 0 { Text("Since \(date) · day \(day)") } else if i == 0 { Text("Since \(date)") } else { Text("From \(date)") } }
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }
                }
            }
            .card()
        }
    }

    /// The next step the prescriber planned (Plus): a date and the dose they gave, with a reminder that day.
    @ViewBuilder
    private var nextStep: some View {
        if !store.isPlus {
            Button { paywall = .doseStep } label: {
                HStack {
                    labelled("Next dose step · Plus", "Add the date your prescriber gave you and get a reminder that day")
                    Spacer()
                    Image(systemName: "lock.fill").foregroundStyle(Palette.muted)
                }
                .card()
            }
            .buttonStyle(.plain)
        } else if editingStep {
            VStack(alignment: .leading, spacing: 12) {
                Text("Next dose step").font(.system(size: 15, weight: .heavy))
                DatePicker("Date from your prescriber", selection: $stepDate, in: Date()..., displayedComponents: .date)
                TextField("New dose, e.g. 14 mg", text: $stepDose).fieldStyle()
                Text("Dawnwell reminds you that morning. It never suggests a dose or a date.")
                    .font(.footnote).foregroundStyle(Palette.muted)
                HStack {
                    Button("Cancel") { editingStep = false }.buttonStyle(FilledButtonStyle(kind: .secondary))
                    Button("Save") {
                        stepDay = DayKey.of(stepDate)
                        stepLabel = stepDose.trimmingCharacters(in: .whitespaces)
                        Analytics.send(.featureUsed, ["feature": "next_step_set"])
                        editingStep = false
                        let r = repo; Task { await ReminderScheduler.sync(repo: r) }
                    }
                    .buttonStyle(FilledButtonStyle())
                }
            }
            .card()
        } else if let day = DayKey.date(stepDay) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    let date = day.formatted(.dateTime.month(.abbreviated).day())
                    Group {
                        if stepLabel.isEmpty { labelled("Next dose step", "Planned for \(date)") }
                        else { labelled("Next dose step: \(stepLabel)", "Planned for \(date)") }
                    }
                    Spacer()
                    Image(systemName: "calendar").foregroundStyle(Palette.accentText)
                }
                HStack(spacing: 20) {
                    Button("Change") { stepDate = day; stepDose = stepLabel; editingStep = true }
                    Button("Remove", role: .destructive) {
                        stepDay = ""; stepLabel = ""
                        let r = repo; Task { await ReminderScheduler.sync(repo: r) }
                    }
                }
                .font(.subheadline.weight(.bold))
                .frame(minHeight: 44)
            }
            .card()
        } else {
            Button { stepDose = ""; editingStep = true } label: {
                HStack {
                    labelled("Next dose step", "Add the date your prescriber gave you and get a reminder that day")
                    Spacer()
                    Image(systemName: "plus.circle").foregroundStyle(Palette.accentText)
                }
                .card()
            }
            .buttonStyle(.plain)
        }
    }

    private func labelled(_ title: LocalizedStringKey, _ sub: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(sub).font(.footnote).foregroundStyle(Palette.muted)
        }
    }

    private func toggle(_ label: LocalizedStringKey, _ sub: LocalizedStringKey, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { labelled(label, sub) }.frame(minHeight: 60)
    }
}
