import SwiftData
import SwiftUI

/// Plus: the user's own reminders. Saved and rescheduled on every change.
struct CustomRemindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var list = CustomReminder.load()

    var body: some View {
        NavigationStack {
            List {
                if list.isEmpty {
                    Section {
                        Text("Add reminders for the things that help you most, at the times that suit you.")
                            .font(.subheadline).foregroundStyle(Palette.inkSoft)
                    }
                }
                ForEach($list) { $r in
                    Section {
                        Toggle(isOn: $r.on) {
                            Label { Text(r.kind == .other && !r.text.isEmpty ? r.text : r.kind.label).fontWeight(.bold) }
                                icon: { Image(systemName: r.kind.symbol).foregroundStyle(Palette.accentText) }
                        }
                        DatePicker("Time", selection: time($r), displayedComponents: .hourAndMinute)
                        Picker("Repeat", selection: $r.weekday) {
                            Text("Every day").tag(Int?.none)
                            ForEach(1...7, id: \.self) { d in
                                Text(verbatim: Calendar.current.weekdaySymbols[d - 1]).tag(Int?.some(d))
                            }
                        }
                        TextField(r.kind == .other ? String(localized: "What should it say?") : String(localized: "Your own words (optional)"),
                                  text: $r.text)
                        Button("Remove reminder", role: .destructive) {
                            list.removeAll { $0.id == r.id }
                        }
                    }
                }
                if list.count < CustomReminder.maxCount {
                    Section("Add a reminder") {
                        ForEach(CustomReminder.Kind.allCases) { kind in
                            Button {
                                list.append(CustomReminder(kind: kind, hour: defaultHour(kind), minute: 0,
                                                           weekday: kind == .weighIn ? Calendar.current.firstWeekday : nil))
                                Analytics.send(.featureUsed, ["feature": "custom_reminder"])
                            } label: {
                                Label { Text(kind.label).foregroundStyle(Palette.ink) }
                                    icon: { Image(systemName: kind.symbol).foregroundStyle(Palette.accentText) }
                            }
                            .accessibilityIdentifier("reminder-add-\(kind.rawValue)")
                        }
                    }
                } else {
                    let n = CustomReminder.maxCount
                    Text("You can have up to \(n) reminders.").font(.footnote).foregroundStyle(Palette.muted)
                }
            }
            .navigationTitle("Your reminders")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) } }
            .onChange(of: list) { _, now in
                CustomReminder.save(now)
                let repo = Repository(context: context)
                Task { await ReminderScheduler.sync(repo: repo) }
            }
        }
    }

    private func time(_ r: Binding<CustomReminder>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: r.wrappedValue.hour, minute: r.wrappedValue.minute, second: 0, of: Date()) ?? Date() },
            set: { d in
                let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                r.wrappedValue.hour = c.hour ?? 9
                r.wrappedValue.minute = c.minute ?? 0
            })
    }

    private func defaultHour(_ k: CustomReminder.Kind) -> Int {
        switch k {
        case .water: return 11
        case .protein: return 13
        case .vitamins: return 9
        case .weighIn: return 7
        case .other: return 18
        }
    }
}
