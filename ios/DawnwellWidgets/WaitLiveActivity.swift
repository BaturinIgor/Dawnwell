import ActivityKit
import SwiftUI
import WidgetKit

@main
struct DawnwellWidgets: WidgetBundle {
    var body: some Widget {
        WaitLiveActivity()
        TodayWidget()
        WeekWidget()
        if #available(iOS 18.0, *) { TabletControl() }
    }
}

/// Colors from the "Morning" palette (PaletteHex in Theme.swift). The widget can't see the app's theme file.
enum Ink {
    static let accent = Color(red: 15 / 255, green: 107 / 255, blue: 92 / 255)
    static let mint = Color(red: 92 / 255, green: 200 / 255, blue: 174 / 255)
    static let card = pair(0xFFFFFF, 0x1C2320)
    static let ink = pair(0x16201B, 0xE9EEEA)
    static let muted = pair(0x56615A, 0x98A39C)
    static let accentText = pair(0x0F6B5C, 0x5CC8AE)
    static let accentSoft = pair(0xE6F1EE, 0x173A32)
    static let warm = pair(0xE07B39, 0xE88A4C)

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
    }

    private static func rgb(_ hex: Int) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct WaitLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WaitAttributes.self) { context in
            LockScreenWait(state: context.state, medication: context.attributes.medication)
                .activityBackgroundTint(Ink.accent)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Wait", systemImage: "fork.knife").font(.headline).foregroundStyle(Ink.mint)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: s.takenAt...s.endsAt, countsDown: true)
                        .font(.title2.weight(.heavy)).monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(timerInterval: s.takenAt...s.endsAt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(Ink.mint)
                        Text("Breakfast at \(s.endsAt.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: "fork.knife").foregroundStyle(Ink.mint)
            } compactTrailing: {
                Text(timerInterval: s.takenAt...s.endsAt, countsDown: true)
                    .monospacedDigit().frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "fork.knife").foregroundStyle(Ink.mint)
            }
            .keylineTint(Ink.mint)
        }
    }
}

private struct LockScreenWait: View {
    let state: WaitAttributes.ContentState
    let medication: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Wait before food").font(.subheadline.weight(.bold)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(medication).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
            }
            if state.endsAt > Date() {
                Text(timerInterval: state.takenAt...state.endsAt, countsDown: true)
                    .font(.system(size: 40, weight: .heavy)).monospacedDigit().foregroundStyle(.white)
                ProgressView(timerInterval: state.takenAt...state.endsAt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(.white)
                Text("Breakfast at \(state.endsAt.formatted(date: .omitted, time: .shortened)). No food, coffee or other medicines yet.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.85))
            } else {
                Text("You can eat now").font(.system(size: 28, weight: .heavy)).foregroundStyle(.white)
                Text("Start with protein.").font(.footnote).foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(16)
    }
}
