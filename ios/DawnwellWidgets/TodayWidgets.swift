import AppIntents
import SwiftUI
import WidgetKit

// MARK: Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// One entry now and the next one at the moment the picture changes (end of the wait, overdue, midnight).
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .placeholder) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? .placeholder : WidgetSnapshot.load() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snap = WidgetSnapshot.load()
        var entries = [SnapshotEntry(date: now, snapshot: snap)]
        if let snap {
            let next = snap.nextChange(after: now)
            entries.append(SnapshotEntry(date: next, snapshot: snap))
            completion(Timeline(entries: entries, policy: .after(snap.nextChange(after: next))))
        } else {
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
        }
    }
}

// MARK: Today (free)

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.dawnwell.app.today", provider: SnapshotProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Your tablet, the wait and protein for today.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        Group {
            if let snap = entry.snapshot?.current(now: entry.date), snap.onboarded {
                switch family {
                case .accessoryInline: inline(snap)
                case .accessoryCircular: circular(snap)
                case .accessoryRectangular: rectangular(snap)
                case .systemMedium:
                    HStack(spacing: 16) {
                        tablet(snap)
                        Divider()
                        totals(snap)
                    }
                default: tablet(snap)
                }
            } else {
                Text("Open Dawnwell to set up your tablet.")
                    .font(.footnote).foregroundStyle(Ink.muted)
            }
        }
        .containerBackground(for: .widget) { Ink.card }
    }

    private func state(_ s: WidgetSnapshot) -> TabletState { s.tabletState(now: entry.date) }

    // Home Screen

    @ViewBuilder
    private func tablet(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            switch state(s) {
            case .pending(let overdue):
                Label("Today's tablet", systemImage: "pills.fill").font(.caption.weight(.semibold))
                    .foregroundStyle(overdue ? Ink.warm : Ink.accentText)
                Spacer(minLength: 0)
                Text(due(s), style: .time).font(.title2.weight(.bold)).foregroundStyle(Ink.ink)
                Button(intent: TakeTabletIntent(source: "widget")) {
                    Text("I took it").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Ink.accent)
            case .waiting(let until):
                Label("Empty-stomach wait", systemImage: "hourglass").font(.caption.weight(.semibold)).foregroundStyle(Ink.accentText)
                Spacer(minLength: 0)
                Text(timerInterval: (s.takenAt ?? entry.date)...until, countsDown: true)
                    .font(.system(size: 34, weight: .bold).monospacedDigit()).foregroundStyle(Ink.ink)
                Text("Breakfast at").font(.caption).foregroundStyle(Ink.muted)
                + Text(" ") + Text(until, style: .time).font(.caption.weight(.semibold)).foregroundStyle(Ink.ink)
            case .clear:
                Label("Taken", systemImage: "checkmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Ink.accentText)
                Spacer(minLength: 0)
                if let t = s.takenAt { Text("Taken at \(t.formatted(date: .omitted, time: .shortened))").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.ink) }
                if s.streak > 1 { Text("\(s.streak)-day streak").font(.caption).foregroundStyle(Ink.muted) }
                proteinLine(s)
            case .skipped:
                Label("Skipped today", systemImage: "minus.circle").font(.caption.weight(.semibold)).foregroundStyle(Ink.muted)
                Spacer(minLength: 0)
                proteinLine(s)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func proteinLine(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Protein \(s.protein) of \(s.proteinTarget) g").font(.caption).foregroundStyle(Ink.muted)
            ProgressView(value: min(1, Double(s.protein) / Double(max(1, s.proteinTarget)))).tint(Ink.accent)
        }
    }

    private func totals(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            gauge(title: "Protein", value: s.protein, target: s.proteinTarget, unit: "g", icon: "fork.knife")
            gauge(title: "Water", value: s.water, target: s.waterTarget, unit: "", icon: "drop.fill")
            if s.streak > 1 {
                Text("\(s.streak)-day streak").font(.caption.weight(.semibold)).foregroundStyle(Ink.accentText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gauge(title: LocalizedStringKey, value: Int, target: Int, unit: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label(title, systemImage: icon).font(.caption).foregroundStyle(Ink.muted)
                Spacer()
                Text(verbatim: "\(value)/\(target)\(unit.isEmpty ? "" : " " + unit)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(Ink.ink)
            }
            ProgressView(value: min(1, Double(value) / Double(max(1, target)))).tint(Ink.accent)
        }
    }

    // Lock Screen

    @ViewBuilder
    private func inline(_ s: WidgetSnapshot) -> some View {
        switch state(s) {
        case .pending: Label("Tablet not logged yet", systemImage: "pills")
        case .waiting(let until): Label { Text("Breakfast at") + Text(" ") + Text(until, style: .time) } icon: { Image(systemName: "hourglass") }
        case .clear: Label("Protein \(s.protein) of \(s.proteinTarget) g", systemImage: "fork.knife")
        case .skipped: Label("Skipped today", systemImage: "pills")
        }
    }

    @ViewBuilder
    private func circular(_ s: WidgetSnapshot) -> some View {
        switch state(s) {
        case .waiting(let until):
            ProgressView(timerInterval: (s.takenAt ?? entry.date)...until, countsDown: true) { Image(systemName: "hourglass") }
                .progressViewStyle(.circular)
        case .pending:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "pills.fill").font(.title3) }
        default:
            Gauge(value: min(1, Double(s.protein) / Double(max(1, s.proteinTarget)))) {
                Image(systemName: "fork.knife")
            } currentValueLabel: { Text(verbatim: "\(s.protein)") }
            .gaugeStyle(.accessoryCircularCapacity)
        }
    }

    @ViewBuilder
    private func rectangular(_ s: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            switch state(s) {
            case .pending:
                Label("Today's tablet", systemImage: "pills.fill").font(.headline)
                Text("Not logged yet").font(.caption)
            case .waiting(let until):
                Label("Empty-stomach wait", systemImage: "hourglass").font(.headline)
                Text(timerInterval: (s.takenAt ?? entry.date)...until, countsDown: true).font(.title3.monospacedDigit())
            case .clear, .skipped:
                Label("Protein \(s.protein) of \(s.proteinTarget) g", systemImage: "fork.knife").font(.headline)
                ProgressView(value: min(1, Double(s.protein) / Double(max(1, s.proteinTarget))))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func due(_ s: WidgetSnapshot) -> Date {
        Calendar.current.date(bySettingHour: s.doseHour, minute: s.doseMinute, second: 0, of: entry.date) ?? entry.date
    }
}

// MARK: Your week (Plus)

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.dawnwell.app.week", provider: SnapshotProvider()) { entry in
            WeekWidgetView(entry: entry)
        }
        .configurationDisplayName("Your week")
        .description("Tablet, protein and water over the last 7 days. Part of Dawnwell Plus.")
        .supportedFamilies([.systemMedium])
    }
}

struct WeekWidgetView: View {
    let entry: SnapshotEntry

    var body: some View {
        Group {
            if let s = entry.snapshot?.current(now: entry.date), s.onboarded, s.isPlus {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Your week").font(.headline).foregroundStyle(Ink.ink)
                        Spacer()
                        if s.streak > 1 { Text("\(s.streak)-day streak").font(.caption.weight(.semibold)).foregroundStyle(Ink.accentText) }
                    }
                    row("Tablet", "pills.fill", s.week.taken, s.week.trackedDays)
                    row("Protein goal", "fork.knife", s.week.proteinHitDays, s.week.trackedDays)
                    row("Water goal", "drop.fill", s.week.waterHitDays, s.week.trackedDays)
                }
            } else if entry.snapshot?.onboarded == true {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Dawnwell Plus", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(Ink.accentText)
                    Text("Your week at a glance: tablet, protein and water.").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.ink)
                    Text("Tap to see Plus.").font(.caption).foregroundStyle(Ink.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .widgetURL(URL(string: "dawnwell://plus?from=week_widget"))
            } else {
                Text("Open Dawnwell to set up your tablet.").font(.footnote).foregroundStyle(Ink.muted)
            }
        }
        .containerBackground(for: .widget) { Ink.card }
    }

    private func row(_ title: LocalizedStringKey, _ icon: String, _ value: Int, _ of: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label(title, systemImage: icon).font(.caption).foregroundStyle(Ink.muted)
                Spacer()
                Text("\(value) of \(of) days").font(.caption.weight(.semibold)).foregroundStyle(Ink.ink)
            }
            ProgressView(value: Double(value), total: Double(max(1, of))).tint(Ink.accent)
        }
    }
}

// MARK: Control Center

@available(iOS 18.0, *)
struct TabletControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.dawnwell.app.tablet-control", provider: TakenProvider()) { takenAt in
            ControlWidgetButton(action: TakeTabletIntent(source: "control")) {
                if let takenAt {
                    Label("Taken at \(takenAt.formatted(date: .omitted, time: .shortened))", systemImage: "checkmark.circle.fill")
                } else {
                    Label("I took my tablet", systemImage: "pills.fill")
                }
            }
        }
        .displayName("Log tablet")
        .description("Log today's tablet without opening Dawnwell.")
    }

    struct TakenProvider: ControlValueProvider {
        var previewValue: Date? { nil }
        func currentValue() async throws -> Date? { WidgetSnapshot.load()?.current().takenAt }
    }
}
