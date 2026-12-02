import AppIntents
import Foundation

/// "I took my tablet" for Siri, Shortcuts and Spotlight. Runs in the background, the app stays closed.
struct LogTabletIntent: AppIntent {
    static let title = LocalizedStringResource("Log my tablet")
    static let description = IntentDescription(LocalizedStringResource("Marks today's tablet as taken and starts the wait timer."))
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(QuickLogText.tablet(QuickLog.tablet(from: .siri)))")
    }
}

/// "Add 20 g of protein". Siri asks for the grams when they aren't said.
struct AddProteinIntent: AppIntent {
    static let title = LocalizedStringResource("Add protein")
    static let description = IntentDescription(LocalizedStringResource("Adds grams of protein to today."))
    static let openAppWhenRun = false

    @Parameter(title: LocalizedStringResource("Grams"), inclusiveRange: (1, 200),
               requestValueDialog: IntentDialog(LocalizedStringResource("How many grams of protein?")))
    var grams: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(QuickLogText.protein(QuickLog.protein(grams: grams, from: .siri), added: grams))")
    }
}

struct DawnwellShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogTabletIntent(),
            phrases: [
                "Log my tablet in \(.applicationName)",
                "I took my tablet in \(.applicationName)",
                "\(.applicationName) I took my tablet",
            ],
            shortTitle: LocalizedStringResource("Log tablet"),
            systemImageName: "pills.fill"
        )
        AppShortcut(
            intent: AddProteinIntent(),
            phrases: [
                "Add protein in \(.applicationName)",
                "Log protein in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource("Add protein"),
            systemImageName: "fork.knife"
        )
    }
}

/// What Siri says back. Pure, so it can be tested.
enum QuickLogText {
    static func tablet(_ result: QuickLog.Tablet) -> String {
        switch result {
        case .logged(let eat?):
            let time = eat.formatted(date: .omitted, time: .shortened)
            return String(localized: "Logged. You can eat at \(time).")
        case .logged(nil):
            return String(localized: "Logged. Have a good day.")
        case .alreadyLogged(let at?):
            let time = at.formatted(date: .omitted, time: .shortened)
            return String(localized: "Already logged today at \(time).")
        case .alreadyLogged(nil):
            return String(localized: "Already logged today.")
        case .notSetUp:
            return String(localized: "Open Dawnwell to set up your tablet first.")
        }
    }

    static func protein(_ result: QuickLog.Protein, added: Int) -> String {
        switch result {
        case .added(let today, let target):
            return String(localized: "Added \(added) g. \(today) of \(target) g today.")
        case .notSetUp:
            return String(localized: "Open Dawnwell to set up your tablet first.")
        }
    }
}
