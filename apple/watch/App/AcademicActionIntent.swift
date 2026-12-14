import AppIntents

// MARK: - The Action button (Apple Watch Ultra), phase 10
//
// One shortcut the person can give to the Action button (the watch's Settings, Action Button). It only opens the watch app on
// its first page, where the item that matters now is first. It changes nothing, sends nothing to the iPhone, and says nothing aloud.

struct OpenAcademicNowIntent: AppIntent {
    static let title: LocalizedStringResource = "افتح الموعد القادم · Open the next deadline"
    static let description = IntentDescription("يفتح تطبيق الساعة على أقرب موعد تسليم. · Opens the watch app on the nearest deadline.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult { .result() }
}

struct AcademicWatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAcademicNowIntent(), phrases: ["افتح الموعد القادم في \(.applicationName)", "Open the next deadline in \(.applicationName)"],
                    shortTitle: "الموعد القادم", systemImageName: "calendar.badge.clock")
    }
}
