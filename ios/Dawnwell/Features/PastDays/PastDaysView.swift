import SwiftData
import SwiftUI

/// Fill in the days before Dawnwell, or any day since that was missed: start day, doses, then day by day.
/// Everything is saved the moment it is entered, so closing never loses anything.
struct PastDaysView: View {
    enum Stage { case start, doses, days }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Profile.createdAt) private var profiles: [Profile]
    @Query private var dayLogs: [DayLog]
    @Query private var foods: [FoodEntry]
    @Query private var symptoms: [SymptomEntry]
    @Query private var weights: [WeightEntry]
    @Query(sort: [SortDescriptor(\DoseChange.from), SortDescriptor(\DoseChange.at)]) private var doses: [DoseChange]
    @AppStorage(PastDays.startKey) private var savedStart = ""
    @AppStorage(PastDays.lastKey) private var savedLast = ""

    /// Opens straight on this day (a tap on a day in Progress).
    let jumpTo: String?
    /// For analytics: where it was opened from.
    let source: String

    @State private var stage: Stage = .start
    @State private var startDate = Date()
    @State private var current = ""
    @State private var weightText = ""
    @State private var newDoseDate = Date()
    @State private var newDose = ""
    @State private var removing: DoseChange?
    @State private var showEarlier = false
    @State private var earlierName = ""
    @State private var earlierOther = false
    @State private var earlierDose = ""
    @State private var earlierFrequency: EarlierMedicine.Frequency = .weekly
    @State private var earlierDate = Date()
    @State private var markedNote: Int?
    @State private var showFood = false
    @State private var symptomDetail: SymptomKind?
    @State private var ready = false
    @FocusState private var weightFocused: Bool
    @FocusState private var doseFocused: Bool

    init(jumpTo: String? = nil, source: String) {
        self.jumpTo = jumpTo
        self.source = source
    }

    private var repo: Repository { Repository(context: context) }
    private var profile: Profile? { profiles.first }
    private var start: String { DayKey.of(startDate) }
    private var yesterday: String { DayKey.adding(-1, to: DayKey.today()) ?? DayKey.today() }
    private var range: [String] { PastDays.days(from: start, through: yesterday) }
    private var doseLines: [(from: String, label: String)] { doses.map { ($0.from, $0.label) } }
    /// The days of the range that can be tablet days: after an earlier medicine, from the first tablet dose on.
    private var tabletRange: [String] { EarlierMedicine.tabletDays(range, doses: doseLines) }
    private var earliestAllowed: Date { Calendar.current.date(byAdding: .day, value: -PastDays.maxBack, to: Date()) ?? Date() }
    private var latestAllowed: Date { DayKey.date(yesterday) ?? Date() }
    private var unit: String { profile?.weightUnit.rawValue ?? WeightUnit.kg.rawValue }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .start: startStage
                case .doses: dosesStage
                case .days: daysStage
                }
            }
            .animation(.easeInOut(duration: 0.25), value: stage)
            .background(Palette.bg)
            .navigationTitle("Earlier days")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    switch stage {
                    case .start: Button("Close") { finish() }
                    case .doses: Button { stage = .start } label: { Label("Back", systemImage: "chevron.left") }
                    case .days: Button { commitWeight(); stage = .doses } label: { Label("Doses", systemImage: "chevron.left") }
                    }
                }
                if stage == .days {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { finish() }.fontWeight(.bold).accessibilityIdentifier("past-done")
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        if weightFocused { commitWeight() }
                        weightFocused = false
                        doseFocused = false
                    }
                }
            }
            .sheet(isPresented: $showFood) { LogFoodView(day: current) }
            .sheet(item: $symptomDetail) { kind in SymptomDetailView(day: current, initial: kind) }
            .confirmationDialog("Remove this dose?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let r = removing { repo.removeDose(r) }
                    removing = nil
                }
            } message: {
                Text("Only this line is removed. Your days and other entries stay.")
            }
        }
        .onAppear(perform: setUp)
    }

    // MARK: Start

    private var startStage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                title("Started before Dawnwell?",
                        "Most people take their first tablet weeks before they find an app. Add those days so your history and visit report show the whole picture.")
                VStack(alignment: .leading, spacing: 8) {
                    Text("When did you take your first tablet?").font(.system(size: 17, weight: .heavy)).foregroundStyle(Palette.ink)
                    DatePicker("First tablet", selection: $startDate, in: earliestAllowed...latestAllowed, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(Palette.accent)
                        .accessibilityIdentifier("past-start-date")
                    let total = range.count
                    Text("\(total) days to fill in, up to yesterday.").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                }
                .card()
                promise
                Button("Continue") {
                    savedStart = start
                    prepareDoseForm()
                    stage = .doses
                    Analytics.send(.pastDaysStep, ["step": "doses"])
                }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("past-start-continue")
            }
            .padding(Metrics.gutter)
        }
    }

    private var promise: some View {
        Label {
            Text("Each entry is saved right away. Stop anytime and come back later from Medication.")
        } icon: {
            Image(systemName: "checkmark.shield.fill").foregroundStyle(Palette.accentText)
        }
        .font(.footnote)
        .foregroundStyle(Palette.inkSoft)
    }

    // MARK: Doses

    private var dosesStage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.gap) {
                title("Your doses", "Copy each dose from your label, with the day you started it. Dawnwell never suggests a dose.")
                VStack(alignment: .leading, spacing: 0) {
                    if doses.isEmpty {
                        Text("No doses yet. Add the one you started with below.").font(.footnote).foregroundStyle(Palette.muted)
                            .padding(.vertical, 8)
                    }
                    ForEach(Array(doses.enumerated()), id: \.offset) { i, d in
                        if i > 0 { Divider() }
                        HStack(spacing: 12) {
                            Image(systemName: EarlierMedicine.isEarlier(d.label) ? "syringe.fill" : "pills.fill")
                                .foregroundStyle(Palette.accentText).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Loc.doseDaily(d.label)).font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.ink)
                                let date = longDate(d.from)
                                Text("From \(date)").font(.footnote).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Button { removing = d } label: {
                                Image(systemName: "trash").foregroundStyle(Palette.muted).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Remove this dose")
                        }
                        .frame(minHeight: 56)
                    }
                }
                .card()

                VStack(alignment: .leading, spacing: 12) {
                    (doses.isEmpty ? Text("Your first dose") : Text("Add a dose change")).font(.system(size: 15, weight: .heavy))
                    HStack {
                        Text("Started on").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.inkSoft)
                        Spacer()
                        DatePicker("Started on", selection: $newDoseDate, in: earliestAllowed...Date(), displayedComponents: .date)
                            .labelsHidden()
                    }
                    HStack(spacing: 12) {
                        TextField("Dose, e.g. 7 mg", text: $newDose)
                            .focused($doseFocused)
                            .fieldStyle()
                            .accessibilityIdentifier("past-dose-field")
                        Button("Add") {
                            repo.addPastDose(newDose, from: DayKey.of(newDoseDate))
                            newDose = ""
                            doseFocused = false
                        }
                        .buttonStyle(FilledButtonStyle(kind: .secondary))
                        .frame(width: 88)
                        .disabled(newDose.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("past-dose-add")
                    }
                }
                .card()

                earlierMedicineCard

                everyDayQuestion
            }
            .padding(Metrics.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder
    private var everyDayQuestion: some View {
        let open = PastDays.unmarked(tabletRange, in: repo.snapshot()).count
        let date = longDate(tabletRange.first ?? start)
        VStack(alignment: .leading, spacing: 12) {
            if open > 0 {
                Text("Did you take your tablet every day since \(date)?")
                    .font(.system(size: 17, weight: .heavy)).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("One tap marks them all. You can change any single day next.").font(.footnote).foregroundStyle(Palette.muted)
                Button("Yes, every day") {
                    if let p = profile { markedNote = repo.markTaken(tabletRange, profile: p) }
                    Analytics.send(.pastDaysAllTaken)
                    openDays(at: range.first)
                }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("past-every-day")
                Button("No, I'll go day by day") { openDays(at: range.first) }
                    .buttonStyle(FilledButtonStyle(kind: .secondary))
            } else {
                Button("Continue to the days") { openDays(at: range.first) }.buttonStyle(FilledButtonStyle())
            }
        }
        .card(Palette.accentSoft)
    }

    private var earlierMedicineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation { showEarlier.toggle() } } label: {
                HStack {
                    Label("An earlier medicine?", systemImage: "syringe").font(.system(size: 15, weight: .heavy)).foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: showEarlier ? "chevron.up" : "chevron.down").foregroundStyle(Palette.muted)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("past-earlier-toggle")
            if showEarlier {
                Text("Switching from another medicine, such as an injection? Add it with the day you started, so your history and visit report show both. Copy the dose from your label.")
                    .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                FlowLayout {
                    ForEach(EarlierMedicine.names, id: \.self) { name in
                        ChipView(label: name, selected: !earlierOther && earlierName == name) { earlierOther = false; earlierName = name }
                    }
                    ChipView(label: String(localized: "Other"), selected: earlierOther) { earlierOther = true; earlierName = "" }
                }
                if earlierOther {
                    TextField("Medicine name", text: $earlierName).fieldStyle().accessibilityIdentifier("past-earlier-name")
                }
                TextField("Dose, e.g. 1 mg", text: $earlierDose).fieldStyle().accessibilityIdentifier("past-earlier-dose")
                Picker("How often", selection: $earlierFrequency) {
                    Text("Weekly").tag(EarlierMedicine.Frequency.weekly)
                    Text("Daily").tag(EarlierMedicine.Frequency.daily)
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("Started on").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.inkSoft)
                    Spacer()
                    DatePicker("Started on", selection: $earlierDate, in: earliestAllowed...Date(), displayedComponents: .date).labelsHidden()
                }
                Text("Add the day you switched to tablets as your first tablet dose above. Dawnwell never suggests a dose.")
                    .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Button("Add earlier medicine") {
                    if repo.addEarlierMedicine(name: earlierName, dose: earlierDose, frequency: earlierFrequency, from: DayKey.of(earlierDate)) {
                        Analytics.send(.featureUsed, ["feature": "earlier_medicine"])
                        earlierName = ""; earlierDose = ""; earlierOther = false; showEarlier = false
                    }
                }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
                .disabled(EarlierMedicine.label(name: earlierName, dose: earlierDose, frequency: earlierFrequency) == nil)
                .accessibilityIdentifier("past-earlier-add")
            }
        }
        .card()
    }

    // MARK: Days

    private var daysStage: some View {
        let snapshot = repo.snapshot()
        let status = PastDays.status(of: range, in: snapshot)
        return VStack(spacing: 0) {
            dayStrip(status)
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.gap) {
                    if let n = markedNote, n > 0 {
                        Label { Text("Marked \(n) days as taken. Change any day that was different.") }
                            icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accentText) }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Palette.ink)
                            .card(Palette.accentSoft)
                    }
                    dayHeading
                    tabletCard(status[current]?.tablet ?? .none)
                    weightCard(snapshot)
                    if let p = profile {
                        MiniCounter(title: String(localized: "Water"), value: dayLogs.first { $0.day == current }?.water ?? 0,
                                    goal: p.waterTarget, unit: String(localized: "glasses"), less: "Less water", more: "More water") { delta in
                            repo.updateDay(current) { $0.water = max(0, $0.water + delta) }
                            if delta > 0 { Analytics.send(.entryAdded, ["section": "water", "from": "past"]) }
                        }
                    }
                    BowelCard(count: dayLogs.first { $0.day == current }?.bowel, daysSince: nil) { n in
                        repo.setBowel(n, day: current)
                        Analytics.send(.entryAdded, ["section": "bowel", "from": "past"])
                    }
                    feelingsCard
                    mealsCard
                }
                .padding(Metrics.gutter)
                .id(current)
            }
            .scrollDismissesKeyboard(.interactively)
            pager
        }
    }

    private func dayStrip(_ status: [String: PastDays.Status]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(range, id: \.self) { key in
                        let on = key == current
                        let st = status[key] ?? PastDays.Status()
                        Button { go(to: key) } label: {
                            VStack(spacing: 3) {
                                Text(verbatim: DayKey.date(key).map { String($0.formatted(.dateTime.weekday(.abbreviated)).prefix(2)) } ?? "")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(verbatim: DayKey.date(key).map { $0.formatted(.dateTime.day()) } ?? "")
                                    .font(.system(size: 17, weight: .heavy))
                                Circle()
                                    .fill(dotColor(st, selected: on))
                                    .frame(width: 7, height: 7)
                            }
                            .foregroundStyle(on ? Palette.onInk : Palette.ink)
                            .frame(width: 46, height: 64)
                            .background(on ? Palette.ink : Palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .id(key)
                        .accessibilityLabel(stripLabel(key, st))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 10)
            }
            .frame(height: 84)
            .background(Palette.bg)
            .onChange(of: current, initial: true) { _, key in
                withAnimation { proxy.scrollTo(key, anchor: .center) }
            }
        }
    }

    private var dayHeading: some View {
        let pos = PastDays.position(of: current, from: start)
        let week = pos.week, day = pos.day, total = range.count
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: DayKey.date(current).map { $0.formatted(.dateTime.weekday(.wide).month(.wide).day()) } ?? current)
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(Palette.ink)
            Text("Week \(week) · day \(day) of \(total)").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
            SwiftUI.ProgressView(value: Double(day), total: Double(max(1, total)))
                .tint(Palette.accent)
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func tabletCard(_ tablet: PastDays.Tablet) -> some View {
        if let earlier = EarlierMedicine.on(current, doses: doseLines) {
            // Before the switch to tablets there is no tablet to mark.
            let label = Loc.doseDaily(earlier)
            Label { Text("On an earlier medicine that day: \(label)") } icon: { Image(systemName: "syringe.fill").foregroundStyle(Palette.accentText) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        } else {
            tabletButtons(tablet)
        }
    }

    private func tabletButtons(_ tablet: PastDays.Tablet) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tablet").font(.system(size: 17, weight: .heavy))
            HStack(spacing: 8) {
                tabletButton(.taken, tablet, "checkmark.circle.fill", Text("Taken"), "past-taken")
                tabletButton(.skipped, tablet, "xmark.circle", Text("Skipped"), "past-skipped")
                tabletButton(.none, tablet, "questionmark.circle", Text("Not sure"), "past-unsure")
            }
            if let dose = doseOn(current) {
                let label = Loc.doseDaily(dose)
                Text("Dose that day: \(label)").font(.footnote).foregroundStyle(Palette.muted)
            }
        }
        .card()
        .sensoryFeedback(.selection, trigger: tablet)
    }

    private func tabletButton(_ value: PastDays.Tablet, _ selected: PastDays.Tablet, _ symbol: String, _ title: Text, _ id: String) -> some View {
        let on = value == selected
        let tint: (bg: Color, fg: Color, border: Color)
        switch value {
        case .taken: tint = (Palette.accent, .white, Palette.accent)
        case .skipped: tint = (Palette.warmSoft, Palette.warmInk, Palette.warmDark)
        case .none: tint = (Palette.neutralSoft, Palette.ink, Palette.buttonBorder)
        }
        return Button {
            if let p = profile { repo.setPastTablet(value, day: current, profile: p) }
            Analytics.send(.entryAdded, ["section": "tablet", "from": "past"])
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                title.font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? tint.fg : Palette.ink)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(on ? tint.bg : Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? tint.border : Palette.fieldBorder, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func weightCard(_ snapshot: Snapshot) -> some View {
        let saved = weights.filter { $0.day == current }.max { $0.at < $1.at }?.value
        let before = PastDays.weightBefore(current, in: snapshot)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Weight").font(.system(size: 17, weight: .heavy))
                Spacer()
                if let saved, Logic.parsePositive(weightText) == saved {
                    let amount = "\(VisitSummary.num(saved)) \(unit)"
                    Label { Text("Saved: \(amount)") } icon: { Image(systemName: "checkmark") }
                        .font(.footnote.weight(.bold)).foregroundStyle(Palette.accentText)
                }
            }
            HStack(spacing: 12) {
                TextField(before.map { VisitSummary.num($0) } ?? (unit == "lb" ? "195" : "88"), text: $weightText)
                    .keyboardType(.decimalPad)
                    .focused($weightFocused)
                    .fieldStyle()
                    .onSubmit(commitWeight)
                    .onChange(of: weightFocused) { _, focused in if !focused { commitWeight() } }
                    .accessibilityLabel(unit == "kg" ? Text("Weight in kilograms") : Text("Weight in pounds"))
                    .accessibilityIdentifier("past-weight")
                Text(verbatim: unit).font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.muted)
            }
            Group {
                if let before {
                    let amount = "\(VisitSummary.num(before)) \(unit)"
                    Text("Only if you weighed yourself that day. Last entry before: \(amount).")
                } else {
                    Text("Only if you weighed yourself that day.")
                }
            }
            .font(.footnote).foregroundStyle(Palette.muted)
        }
        .card()
    }

    private var feelingsCard: some View {
        let dayEntries = symptoms.filter { $0.day == current }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("How did you feel?").font(.system(size: 17, weight: .heavy))
                Spacer()
                Button("Add details") { symptomDetail = dayEntries.first { $0.kind != .good }?.kind ?? .nausea }
                    .font(.subheadline.weight(.bold))
                    .frame(minHeight: 44)
            }
            FlowLayout {
                ForEach(SymptomKind.allCases) { kind in
                    ChipView(label: kind.label, selected: dayEntries.contains { $0.kind == kind }, warm: kind != .good) {
                        let adding = !dayEntries.contains { $0.kind == kind }
                        repo.togglePastSymptom(kind, day: current)
                        if adding { Analytics.send(.entryAdded, ["section": "feelings", "from": "past"]) }
                    }
                }
            }
        }
        .card()
    }

    private var mealsCard: some View {
        let list = foods.filter { $0.day == current }.sorted { $0.at < $1.at }
        let protein = list.reduce(0) { $0 + $1.protein }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Meals").font(.system(size: 17, weight: .heavy))
                Spacer()
                if protein > 0 {
                    Text("\(protein) g protein").font(.footnote.weight(.bold)).foregroundStyle(Palette.muted)
                }
            }
            ForEach(list, id: \.entryID) { f in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Loc.text(f.name)).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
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
            Button { showFood = true } label: { Label("Add food", systemImage: "plus") }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
        }
        .card()
    }

    private var pager: some View {
        let i = range.firstIndex(of: current) ?? 0
        let last = i >= range.count - 1
        return HStack(spacing: 12) {
            Button { go(to: range[max(0, i - 1)]) } label: { Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold)) }
                .buttonStyle(FilledButtonStyle(kind: .secondary))
                .frame(width: 64)
                .disabled(i == 0)
                .opacity(i == 0 ? 0.4 : 1)
                .accessibilityLabel("Previous day")
            if last {
                Button("Done") { finish() }.buttonStyle(FilledButtonStyle())
            } else {
                Button { go(to: range[i + 1]) } label: {
                    HStack(spacing: 6) {
                        Text("Next day")
                        Image(systemName: "chevron.right")
                    }
                }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("past-next")
            }
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: Pieces

    private func title(_ title: LocalizedStringKey, _ sub: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 28, weight: .heavy)).foregroundStyle(Palette.ink)
            Text(sub).font(.subheadline).foregroundStyle(Palette.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dotColor(_ st: PastDays.Status, selected: Bool) -> Color {
        switch st.tablet {
        case .taken: return Palette.accent
        case .skipped: return Palette.warm
        case .none: return st.isEmpty ? (selected ? Palette.onInk.opacity(0.35) : Palette.line) : Palette.muted
        }
    }

    private func stripLabel(_ key: String, _ st: PastDays.Status) -> Text {
        let date = DayKey.date(key).map { $0.formatted(date: .complete, time: .omitted) } ?? key
        switch st.tablet {
        case .taken: return Text("\(date), tablet taken")
        case .skipped: return Text("\(date), skipped")
        case .none: return Text("\(date), tablet not logged")
        }
    }

    private func longDate(_ key: String) -> String {
        DayKey.date(key).map { $0.formatted(.dateTime.month(.abbreviated).day().year()) } ?? key
    }

    /// The dose in effect on a day, from the dose lines.
    private func doseOn(_ key: String) -> String? {
        doses.last { $0.from <= key }?.label
    }

    // MARK: Actions

    private func setUp() {
        guard !ready else { return }
        ready = true
        let s = repo.snapshot()
        let today = DayKey.today()
        let jump = jumpTo.flatMap { DayKey.isValid($0) && $0 < today ? $0 : nil }
        var first = PastDays.defaultStart(saved: savedStart, s)
        if let jump { first = min(first, jump) }
        startDate = DayKey.date(first) ?? Date()
        Analytics.send(.pastDaysOpened, ["from": source])
        if let jump {
            savedStart = first
            openDays(at: jump)
        } else if !savedStart.isEmpty {
            // Coming back: straight to where they stopped.
            prepareDoseForm()
            openDays(at: range.contains(savedLast) ? savedLast : range.first)
        }
    }

    private func prepareDoseForm() {
        newDoseDate = startDate
        // Offer the current dose for the start, unless a dose already covers that day.
        let covered = doses.contains { $0.from <= start }
        newDose = covered ? "" : (profile?.doseLabel ?? "")
        if covered, let lastDose = doses.last.flatMap({ DayKey.date($0.from) }) { newDoseDate = max(startDate, lastDose) }
    }

    private func openDays(at key: String?) {
        guard let key else { return }
        if !newDose.trimmingCharacters(in: .whitespaces).isEmpty, !doses.contains(where: { $0.from <= start }) {
            // The starting dose was filled in but "Add" not tapped: keep it rather than lose it.
            repo.addPastDose(newDose, from: DayKey.of(newDoseDate))
            newDose = ""
        }
        if stage != .days { Analytics.send(.pastDaysStep, ["step": "days"]) }
        stage = .days
        go(to: key)
    }

    private func go(to key: String) {
        commitWeight()
        // The "marked N days" note belongs to the first day shown after "Yes, every day".
        if !current.isEmpty, key != current { markedNote = nil }
        current = key
        savedLast = key
        weightText = weights.filter { $0.day == key }.max { $0.at < $1.at }.map { VisitSummary.num($0.value) } ?? ""
    }

    private func commitWeight() {
        guard !current.isEmpty else { return }
        let saved = weights.filter { $0.day == current }.max { $0.at < $1.at }?.value
        if let v = Logic.parsePositive(weightText), v != saved {
            repo.logWeight(v, day: current, at: PastDays.time(on: current) ?? Date())
            Analytics.send(.entryAdded, ["section": "scale", "from": "past"])
        }
    }

    private func finish() {
        commitWeight()
        if stage == .days { Analytics.send(.pastDaysFinished) }
        dismiss()
    }
}
