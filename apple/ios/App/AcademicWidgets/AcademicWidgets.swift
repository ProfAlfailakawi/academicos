import WidgetKit
import SwiftUI
import AppIntents

@main
struct AcademicWidgetsBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 17.0, *) { AcademicQuickAccessWidget() }
        AcademicNowWidget()
        if #available(iOS 17.0, *) { AcademicProjectWidget() }
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) { AcademicDeadlineLiveActivity() }
        #endif
        if #available(iOS 18.0, *) {
            AcademicNeedsControl()
            AcademicCalendarControl()
            AcademicAssistantControl()
        }
    }
}

struct AcademicEntry: TimelineEntry {
    let date: Date
    let state: AcademicGlanceState
    var chosen: String? = nil
    /// Only a real moment inside a day raises the widget in a stack.
    var relevance: TimelineEntryRelevance? {
        guard state.age == .fresh, let m = state.shown?.upcoming(after: date).first else { return nil }
        let left = m.station.date.timeIntervalSince(date)
        return left < 24 * 3600 ? TimelineEntryRelevance(score: Float(100 - left / 1800), duration: left) : TimelineEntryRelevance(score: 0)
    }
}

/// One source for every widget: the reading (renewed here), else the app's own counts.
enum AcademicTimeline {
    static func entry(at date: Date = Date(), preview: Bool = false, chosen: String? = nil) -> AcademicEntry {
        var state = AcademicGlanceState.of(saved: GlanceSource<AcademicGlance>.academic.saved, briefing: AcademicShared.readBriefing(), now: date)
        if state == .signedOut, preview { state = .reading(sample, age: .fresh, checkedAt: date) }
        return AcademicEntry(date: date, state: state, chosen: chosen)
    }

    static func timeline(chosen: String? = nil) async -> Timeline<AcademicEntry> {
        let answer = await GlanceSource<AcademicGlance>.academic.renew()
        let now = Date()
        let first = entry(at: now, chosen: chosen)
        let ahead = first.state.shown?.upcoming(after: now) ?? []
        // Each moment passes by itself, and the day count turns at midnight.
        let midnight = Calendar.current.startOfDay(for: now)
        let moments = ahead.prefix(10).map(\.station.date) + (1...3).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: midnight) }
        let dates = GlanceSchedule.dates(now: now, updatedAt: first.state.checkedAt, limits: AcademicGlance.limits, moments: moments)
        let active = ahead.first.map { $0.station.date.timeIntervalSince(now) < 48 * 3600 } ?? false
        return Timeline(entries: dates.map { entry(at: $0, chosen: chosen) },
                        policy: .after(GlanceSchedule.reload(now: now, active: active, failed: answer == .failed)))
    }

    static var sample: AcademicGlance {
        let now = Int(Date().timeIntervalSince1970), day = 86_400
        return AcademicGlance(english: Locale.preferredLanguages.first?.hasPrefix("ar") != true, role: "student", projects: [
            AcademicGlanceProject(id: "a", kind: "project", received: false, stations: [
                AcademicStation(at: now - 6 * day, time: false, final: false), AcademicStation(at: now + 3 * day, time: false, final: false),
                AcademicStation(at: now + 10 * day, time: false, final: true)]),
        ], teach: [])
    }
}

struct AcademicProvider: TimelineProvider {
    func placeholder(in context: Context) -> AcademicEntry { AcademicEntry(date: Date(), state: .reading(AcademicTimeline.sample, age: .fresh, checkedAt: Date())) }
    func getSnapshot(in context: Context, completion: @escaping (AcademicEntry) -> Void) {
        completion(AcademicTimeline.entry(preview: context.isPreview))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AcademicEntry>) -> Void) {
        Task { completion(await AcademicTimeline.timeline()) }
    }
}

/// iOS 26 and later: the system hands the widgets their own push token; the next reading carries it to the server.
@available(iOS 26.0, *)
struct AcademicWidgetPush: WidgetPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {
        // Like GlancePush.changed, through `renew` so a refused key takes the old counts with it.
        let source = GlanceSource<AcademicGlance>.academic
        source.vault.set(.push, text: pushInfo.token.map { String(format: "%02x", $0) }.joined())
        Task { _ = await source.renew() }
    }
}

extension WidgetConfiguration {
    func academicPush() -> some WidgetConfiguration {
        if #available(iOS 26.0, *) { return pushHandler(AcademicWidgetPush.self) }
        return self
    }
}

/// The paper behind every Home Screen size, the Home Screen's light or dark, and whether the system took the colours away.
private struct AcademicInked<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var family
    let rightToLeft: Bool
    let content: (AcademicInk, WidgetFamily) -> Content
    var body: some View {
        AcademicModeReader(light: scheme == .light) { ink in framed(ink) }
    }

    @ViewBuilder private func framed(_ ink: AcademicInk) -> some View {
        let view = content(ink, family).environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        if family == .accessoryRectangular || family == .accessoryInline || family == .accessoryCircular {
            if #available(iOS 17.0, *) { view.containerBackground(for: .widget) { Color.clear } } else { view }
        } else if #available(iOS 17.0, *) {
            view.containerBackground(for: .widget) { AcademicPaper(ink: ink, rightToLeft: rightToLeft) }
        } else {
            view.padding(14).background(AcademicPaper(ink: ink, rightToLeft: rightToLeft))
        }
    }
}

private struct AcademicModeReader<Content: View>: View {
    @Environment(\.widgetRenderingMode) private var mode
    let light: Bool
    let content: (AcademicInk) -> Content
    var body: some View { content(AcademicInk(light: light && mode == .fullColor, plain: mode != .fullColor)) }
}

private func faceSize(_ family: WidgetFamily) -> AcademicFaceSize {
    switch family {
    case .systemMedium: return .medium
    case .systemLarge: return .large
    default: return .small
    }
}

private func buttons(english: Bool) -> AnyView? {
    if #available(iOS 17.0, *) { return AnyView(AcademicWidgetButtons(arabic: !english)) }
    return nil
}

/// «ما أقرب موعد؟»
struct AcademicNowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AcademicNow", provider: AcademicProvider()) { entry in
            AcademicNowView(entry: entry).widgetURL(AcademicLink.url(AcademicQuickOpen.calendar))
        }
        .configurationDisplayName("أقرب موعد · Next deadline")
        .description("نوع التسليم والوقت الباقي. · What is due and how long is left.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        .accountCarPlayPolicy()
        .academicPush()
    }
}

struct AcademicNowView: View {
    let entry: AcademicEntry
    var body: some View {
        AcademicInked(rightToLeft: !entry.state.english) { ink, family in
            Group {
                switch family {
                case .accessoryInline: Text(AcademicGlanceLine.words(entry.state, now: entry.date))
                case .accessoryCircular: ZStack { AccessoryWidgetBackground(); AcademicCircularFace(state: entry.state, now: entry.date).widgetAccentable() }
                case .accessoryRectangular: AcademicRectangularFace(state: entry.state, now: entry.date)
                default:
                    AcademicNowFace(state: entry.state, now: entry.date, size: faceSize(family), ink: ink,
                                    actions: family == .systemSmall ? nil : buttons(english: entry.state.english))
                }
            }
            .privacySensitive(entry.state != .signedOut)
        }
    }
}

/// «أين وصل مشروعي؟» (the kind stays, so a widget already on a Home Screen stays too).
@available(iOS 17.0, *)
struct AcademicQuickAccessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AcademicQuickAccess", provider: AcademicProvider()) { entry in
            AcademicPathView(entry: entry).widgetURL(AcademicLink.url(AcademicQuickOpen.projects))
        }
        .configurationDisplayName("مسار المشروع · Project path")
        .description("المراحل كما سجّلها النظام: ما مضى والتالي والقادم. · The recorded stages of your projects.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .accountCarPlayPolicy()
        .academicPush()
    }
}

struct AcademicPathView: View {
    let entry: AcademicEntry
    var body: some View {
        AcademicInked(rightToLeft: !entry.state.english) { ink, family in
            AcademicPathFace(state: entry.state, now: entry.date, size: faceSize(family), ink: ink, chosen: entry.chosen,
                             actions: family == .systemLarge ? buttons(english: entry.state.english) : nil)
                .privacySensitive(entry.state != .signedOut)
        }
    }
}

// MARK: - «مشروع محدد»

@available(iOS 17.0, *)
struct AcademicProjectChoice: AppEntity {
    var id: String
    var name: String
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "مشروع · Project"
    static let defaultQuery = AcademicProjectChoiceQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
    static let automatic = AcademicProjectChoice(id: AcademicGlance.automatic, name: "تلقائي (الأقرب موعدًا) · Automatic")
}

@available(iOS 17.0, *)
struct AcademicProjectChoiceQuery: EntityQuery {
    private func all() -> [AcademicProjectChoice] {
        guard let g = GlanceSource<AcademicGlance>.academic.saved?.reading else { return [.automatic] }
        return [.automatic] + g.projects.enumerated().map { AcademicProjectChoice(id: $0.element.id, name: AcademicGlanceWords.choice($0.element, index: $0.offset, english: g.english)) }
    }
    /// A saved choice stays chosen even when its project is gone: the widget then says so and shows the automatic one.
    func entities(for identifiers: [String]) async throws -> [AcademicProjectChoice] {
        let known = all()
        return identifiers.map { id in known.first { $0.id == id } ?? AcademicProjectChoice(id: id, name: "مشروع · Project") }
    }
    func suggestedEntities() async throws -> [AcademicProjectChoice] { all() }
    func defaultResult() async -> AcademicProjectChoice? { .automatic }
}

@available(iOS 17.0, *)
struct AcademicProjectIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "اختر المشروع · Choose a project"
    @Parameter(title: "المشروع · Project") var project: AcademicProjectChoice?
}

@available(iOS 17.0, *)
struct AcademicProjectProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> AcademicEntry { AcademicProvider().placeholder(in: context) }
    func snapshot(for configuration: AcademicProjectIntent, in context: Context) async -> AcademicEntry {
        AcademicTimeline.entry(preview: context.isPreview, chosen: configuration.project?.id)
    }
    func timeline(for configuration: AcademicProjectIntent, in context: Context) async -> Timeline<AcademicEntry> {
        await AcademicTimeline.timeline(chosen: configuration.project?.id)
    }
}

@available(iOS 17.0, *)
struct AcademicProjectWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "AcademicProject", intent: AcademicProjectIntent.self, provider: AcademicProjectProvider()) { entry in
            AcademicPathView(entry: entry).widgetURL(AcademicLink.url(AcademicQuickOpen.projects))
        }
        .configurationDisplayName("مشروع محدد · One project")
        .description("مسار مشروع تختاره. · The path of a project you choose.")
        .supportedFamilies([.systemMedium])
        .accountCarPlayPolicy()
        .academicPush()
    }
}

// MARK: - Interactive widget buttons (iOS 17) and Control Center controls (iOS 18)

/// «ما يحتاجني» and «المواعيد»: each opens the app on that section (the intents run in the app, which checks the section
/// against the signed-in account). The labels name a section, never the person's work.
@available(iOS 17.0, *)
private struct AcademicWidgetButtons: View {
    let arabic: Bool
    var body: some View {
        HStack(spacing: 8) {
            Button(intent: OpenAcademicNeedsIntent()) {
                Label(AcademicQuickOpen.label(AcademicQuickOpen.notifications, arabic: arabic), systemImage: "bell.badge").frame(maxWidth: .infinity)
            }
            Button(intent: OpenAcademicCalendarIntent()) {
                Label(AcademicQuickOpen.label(AcademicQuickOpen.calendar, arabic: arabic), systemImage: "calendar").frame(maxWidth: .infinity)
            }
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .buttonStyle(.bordered)
        .tint(AcademicPalette.tint)
    }
}

/// Control Center, Lock Screen and Action button: what needs the person now.
@available(iOS 18.0, *)
struct AcademicNeedsControl: ControlWidget {
    static let kind = "com.dralfailakawi.academicos.needs-control"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenAcademicNeedsIntent()) {
                Label("ما يحتاجني", systemImage: "bell.badge")
            }
        }
        .displayName("ما يحتاجني")
        .description("يفتح ما يحتاج انتباهك في أكاديمك.")
    }
}

/// Control Center: the deadlines calendar.
@available(iOS 18.0, *)
struct AcademicCalendarControl: ControlWidget {
    static let kind = "com.dralfailakawi.academicos.calendar-control"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenAcademicCalendarIntent()) {
                Label("مواعيدي", systemImage: "calendar")
            }
        }
        .displayName("مواعيدي")
        .description("يفتح تقويم مواعيدك في أكاديمك.")
    }
}

/// Control Center, Lock Screen and Action button: the assistant sheet. Nothing shows anywhere until the person adds it,
/// so the app's own screens stay as they are.
@available(iOS 18.0, *)
struct AcademicAssistantControl: ControlWidget {
    static let kind = "com.dralfailakawi.academicos.assistant-control"
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenAcademicAssistantIntent()) {
                Label("اسأل أكاديمك", systemImage: "text.bubble")
            }
        }
        .displayName("اسأل أكاديمك")
        .description("يفتح المساعد في أكاديمك: اكتب طلبك وتظهر الإجابة بطاقات.")
    }
}


/// CarPlay displays small widgets in a shared vehicle. Keep account-specific screens disfavored there.
extension WidgetConfiguration {
    func accountCarPlayPolicy() -> some WidgetConfiguration {
        if #available(iOS 17.0, *) {
            return disfavoredLocations(carPlayAccountLocations, for: [.systemSmall])
        }
        return self
    }
}

@available(iOS 17.0, *)
private var carPlayAccountLocations: [WidgetLocation] {
    if #available(iOS 26.0, *) { return [.carPlay] }
    return []
}
