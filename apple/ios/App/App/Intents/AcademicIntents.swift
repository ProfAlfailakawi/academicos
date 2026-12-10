import AppIntents
import SwiftUI

// MARK: - App Intents and App Shortcuts (Shortcuts, Siri, Spotlight, Action button)
//
// Every intent opens the app on a section through the validated link the widgets use (only sections the page published for
// the signed-in account; see Shared/AcademicOpenIntents.swift). Nothing is written or sent. No dialog, nothing spoken.
// Arabic phrases are in ar.lproj/AppShortcuts.strings.

@available(iOS 16.0, *)
struct AcademicScreenEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "قسم في أكاديمك"
    static let defaultQuery = AcademicScreenQuery()

    /// The page's own section path (stable for an account and role).
    let id: String
    let title: String
    let symbol: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", image: .init(systemName: symbol))
    }

    init(_ d: AcademicDestinationItem) { id = d.id; title = d.label; symbol = d.symbol }
}

@available(iOS 16.0, *)
struct AcademicScreenQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [AcademicScreenEntity] {
        let all = AcademicDestinationStore.load()
        return identifiers.compactMap { id in all.first { $0.id == id } }.map(AcademicScreenEntity.init)
    }
    func suggestedEntities() async throws -> [AcademicScreenEntity] { AcademicDestinationStore.load().map(AcademicScreenEntity.init) }
    func entities(matching string: String) async throws -> [AcademicScreenEntity] {
        AcademicDestinationStore.matching(string, in: AcademicDestinationStore.load()).map(AcademicScreenEntity.init)
    }
}

/// Opens one of the account's sections; without one, what needs the person now.
@available(iOS 16.0, *)
struct OpenAcademicScreenIntent: AppIntent {
    static let title: LocalizedStringResource = "افتح قسمًا في أكاديمك"
    static let description = IntentDescription("يفتح أكاديمك على قسم من أقسام حسابك.")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "القسم")
    var screen: AcademicScreenEntity?

    static var parameterSummary: some ParameterSummary { Summary("افتح \(\.$screen)") }

    init() {}
    init(screen: AcademicScreenEntity) { self.screen = screen }

    func perform() async throws -> some IntentResult {
        let id = screen?.id ?? AcademicQuickOpen.destination(AcademicShared.readBriefing())
        await MainActor.run { AcademicIntentRouter.open(id) }
        return .result()
    }
}

@available(iOS 16.0, *)
struct AcademicShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAcademicNeedsIntent(), phrases: [
            "What needs me in \(.applicationName)",
            "Open \(.applicationName) notifications",
        ], shortTitle: "ما يحتاجني", systemImageName: "bell.badge")
        AppShortcut(intent: OpenAcademicCalendarIntent(), phrases: [
            "My deadlines in \(.applicationName)",
            "Open \(.applicationName) calendar",
        ], shortTitle: "مواعيدي", systemImageName: "calendar")
        AppShortcut(intent: OpenAcademicProjectsIntent(), phrases: [
            "My projects in \(.applicationName)",
        ], shortTitle: "مشاريعي", systemImageName: "folder")
        AppShortcut(intent: OpenAcademicUploadIntent(), phrases: [
            "Analyze an assignment in \(.applicationName)",
        ], shortTitle: "حلّل واجبًا", systemImageName: "plus.circle")
        AppShortcut(intent: OpenAcademicScreenIntent(), phrases: [
            "Open \(\.$screen) in \(.applicationName)",
        ], shortTitle: "افتح قسمًا", systemImageName: "square.grid.2x2")
        AppShortcut(intent: OpenAcademicAssistantIntent(), phrases: [
            "Ask \(.applicationName)",
            "Open the \(.applicationName) assistant",
        ], shortTitle: "المساعد", systemImageName: "text.bubble")
    }
}

/// The shell calls this when the account's sections change, so Siri's parameterised phrase follows them.
enum AcademicIntentsRefresh {
    static func destinationsChanged() {
        if #available(iOS 16.0, *) { AcademicShortcuts.updateAppShortcutParameters() }
    }
}
