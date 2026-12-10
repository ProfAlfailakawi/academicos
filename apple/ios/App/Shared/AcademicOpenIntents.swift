import AppIntents
import Foundation

// MARK: - Intents that open the app, shared by the app and the widget extension
//
// The interactive widget's buttons (iOS 17), the Control Center controls (iOS 18) and Siri name these intents, so they are
// compiled into both targets. They declare a foreground mode, so the system runs them in the app, where AppDelegate has
// installed `AcademicIntentRouter.handler`: the section goes through the same validated link as a widget tap
// (`AcademicCompanion.handle(url:)`, only sections the page published for the signed-in account). Nothing is written or sent;
// no dialog, nothing spoken.

@MainActor
enum AcademicIntentRouter {
    static var handler: ((String) -> Void)? {
        didSet { if let h = handler, let id = pending { pending = nil; h(id) } }
    }
    private static var pending: String?

    static func open(_ id: String) {
        if let h = handler { h(id) } else { pending = id }
    }
}

/// «ما يحتاجني»: the notices that need the person (decisions, risks, deadlines).
@available(iOS 16.0, *)
struct OpenAcademicNeedsIntent: AppIntent {
    static let title: LocalizedStringResource = "ما يحتاجني في أكاديمك"
    static let description = IntentDescription("يفتح ما يحتاج انتباهك الآن: القرارات والتنبيهات والمواعيد.")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    func perform() async throws -> some IntentResult {
        let id = AcademicQuickOpen.destination(AcademicShared.readBriefing())
        await MainActor.run { AcademicIntentRouter.open(id) }
        return .result()
    }
}

/// «مواعيدي»: the calendar of deadlines.
@available(iOS 16.0, *)
struct OpenAcademicCalendarIntent: AppIntent {
    static let title: LocalizedStringResource = "مواعيدي في أكاديمك"
    static let description = IntentDescription("يفتح تقويم مواعيدك القادمة.")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    func perform() async throws -> some IntentResult {
        await MainActor.run { AcademicIntentRouter.open(AcademicQuickOpen.calendar) }
        return .result()
    }
}

/// «مشاريعي».
@available(iOS 16.0, *)
struct OpenAcademicProjectsIntent: AppIntent {
    static let title: LocalizedStringResource = "مشاريعي في أكاديمك"
    static let description = IntentDescription("يفتح مشاريعك.")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    func perform() async throws -> some IntentResult {
        await MainActor.run { AcademicIntentRouter.open(AcademicQuickOpen.projects) }
        return .result()
    }
}

/// «المساعد»: the assistant sheet. Text and cards only (nothing is spoken), and nothing changes before «تأكيد» there.
@available(iOS 16.0, *)
struct OpenAcademicAssistantIntent: AppIntent {
    static let title: LocalizedStringResource = "المساعد في أكاديمك"
    static let description = IntentDescription("يفتح المساعد: اكتب طلبك فيظهر الجواب بطاقات، ولا يتغيّر شيء قبل أن تضغط «تأكيد».")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    func perform() async throws -> some IntentResult {
        await MainActor.run { AcademicIntentRouter.open(AcademicQuickOpen.assistant) }
        return .result()
    }
}

/// «حلّل واجبًا»: the page where a new assignment is added (only where the account has it). Nothing is uploaded by itself.
@available(iOS 16.0, *)
struct OpenAcademicUploadIntent: AppIntent {
    static let title: LocalizedStringResource = "حلّل واجبًا في أكاديمك"
    static let description = IntentDescription("يفتح صفحة إضافة واجب جديد لتحليله. لا يُرفع شيء إلا باختيارك.")
    static var openAppWhenRun: Bool { true }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    func perform() async throws -> some IntentResult {
        await MainActor.run { AcademicIntentRouter.open(AcademicQuickOpen.upload) }
        return .result()
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// «إخفاء» inside the deadline Live Activity: ends the card now and keeps this deadline's card hidden (AcademicLiveDismissal).
/// Runs in the app's process, in the background: the app does not open.
@available(iOS 17.0, *)
struct HideAcademicLiveCardIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "إخفاء بطاقة الموعد"
    static let description = IntentDescription("يخفي بطاقة الموعد القادم من شاشة القفل.")
    static var isDiscoverable: Bool { false }
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .background }

    func perform() async throws -> some IntentResult {
        let running = Activity<AcademicLiveAttributes>.activities
        if let due = running.first?.content.state.due {
            UserDefaults.standard.set(AcademicLiveDismissal.token(due), forKey: AcademicLiveDismissal.key)
        }
        for activity in running { await activity.end(nil, dismissalPolicy: .immediate) }
        return .result()
    }
}
#endif
