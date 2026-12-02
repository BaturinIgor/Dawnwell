import AppIntents
import Foundation

/// "I took it" from a widget or the Control Center button.
///
/// A `LiveActivityIntent` runs in the app's process, not in the widget's: the app opens its own store,
/// logs the tablet and starts the wait, exactly like the reminder's button. The widget extension only
/// needs the type to build its button; `handler` stays nil there and is never called.
/// Compiled into both the app and the widget extension.
struct TakeTabletIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "I took my tablet"
    static let description = IntentDescription("Logs today's tablet and starts the empty-stomach wait.")
    /// Siri and Shortcuts already have "Log my tablet"; this one is only for buttons.
    static let isDiscoverable = false
    static let openAppWhenRun = false

    /// "widget" or "control", sent with tablet_taken.
    @Parameter(title: "Source") var source: String

    init() { source = "widget" }
    init(source: String) { self.source = source }

    /// Set by the app at launch.
    @MainActor static var handler: ((String) async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.handler?(source)
        return .result()
    }
}
