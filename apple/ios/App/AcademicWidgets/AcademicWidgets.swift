import WidgetKit
import SwiftUI
import AppIntents

@main
struct AcademicWidgetsBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 17.0, *) { AcademicQuickAccessWidget() }
        AcademicNowWidget()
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
    let briefing: AcademicBriefing?
}

struct AcademicProvider: TimelineProvider {
    func placeholder(in context: Context) -> AcademicEntry { AcademicEntry(date: Date(), briefing: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (AcademicEntry) -> Void) {
        completion(AcademicEntry(date: Date(), briefing: AcademicShared.readBriefing() ?? (context.isPreview ? Self.sample : nil)))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AcademicEntry>) -> Void) {
        let now = Date()
        completion(Timeline(entries: [AcademicEntry(date: now, briefing: AcademicShared.readBriefing())], policy: .after(now.addingTimeInterval(30 * 60))))
    }
    static let sample = AcademicBriefing(account: "", role: "", updatedAt: Date(), headline: "عنصران يحتاجان انتباهك", detail: "أقرب موعد بعد 3 أيام",
                                    primary: 2, primaryLabel: "تحتاجك", secondary: 3, secondaryLabel: "غير مقروء", destination: "", arabic: true)
}

struct AcademicNowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AcademicNow", provider: AcademicProvider()) { entry in
            AcademicNowView(entry: entry).widgetURL(entry.briefing.flatMap { $0.destination.isEmpty ? nil : AcademicLink.url($0.destination) })
        }
        .configurationDisplayName("أكاديمك")
        .description("ما يحتاج انتباهك الآن: القرارات والمواعيد القادمة.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        .accountCarPlayPolicy()
    }
}

private extension View {
    /// iOS 17+: containerBackground for every size (clear on the Lock Screen). iOS 16: a padded background on the Home Screen sizes only.
    @ViewBuilder func fieldBackground(_ family: WidgetFamily) -> some View {
        let isAccessory = family == .accessoryRectangular || family == .accessoryInline || family == .accessoryCircular
        if #available(iOS 17.0, *) {
            if isAccessory { self.containerBackground(for: .widget) { Color.clear } }
            else { self.containerBackground(for: .widget) { AcademicPalette.field } }
        } else {
            if isAccessory { self } else { self.padding(14).background(AcademicPalette.field) }
        }
    }
}

struct AcademicNowView: View {
    let entry: AcademicEntry
    @Environment(\.widgetFamily) private var family

    private var arabic: Bool { entry.briefing?.arabic ?? AcademicShared.deviceIsArabic }
    private var openLabel: String { arabic ? "افتح أكاديمك" : "Open AcademicOS" }
    private var name: String { arabic ? "أكاديمك" : "AcademicOS" }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            case .systemMedium: medium
            default: small
            }
        }
        .environment(\.layoutDirection, arabic ? .rightToLeft : .leftToRight)
        .fieldBackground(family)
    }

    private var inline: some View {
        if let b = entry.briefing { Text(b.headline) } else { Text(name) }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(verbatim: String(entry.briefing?.primary ?? 0)).font(.title3.weight(.bold).monospacedDigit())
                Image(systemName: "bell").font(.caption2)
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let b = entry.briefing {
                Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                Text(b.headline).font(.headline).lineLimit(2)
                if !b.detail.isEmpty { Text(b.detail).font(.caption).lineLimit(1) }
            } else { Text(openLabel).font(.headline) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(name, systemImage: "graduationcap").font(.caption.weight(.semibold)).foregroundStyle(AcademicPalette.tint)
            Spacer(minLength: 0)
            if let b = entry.briefing {
                Text(b.headline).font(.headline).foregroundStyle(.white).lineLimit(3)
                if !b.detail.isEmpty { Text(b.detail).font(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(2) }
                if b.primary > 0 { Text(verbatim: "\(b.primary) \(b.primaryLabel)").font(.caption2.weight(.semibold)).foregroundStyle(AcademicPalette.tint).lineLimit(1) }
            } else { Text(openLabel).font(.headline).foregroundStyle(.white) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(name, systemImage: "graduationcap").font(.caption.weight(.semibold)).foregroundStyle(AcademicPalette.tint)
                    Spacer(minLength: 0)
                    if let b = entry.briefing {
                        Text(b.headline).font(.title3.weight(.bold)).foregroundStyle(.white).lineLimit(2)
                        if !b.detail.isEmpty { Text(b.detail).font(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(hasButtons ? 1 : 2) }
                    } else { Text(openLabel).font(.title3.weight(.bold)).foregroundStyle(.white) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let b = entry.briefing {
                    VStack(alignment: .leading, spacing: 10) {
                        stat(b.primary, b.primaryLabel)
                        if !b.secondaryLabel.isEmpty { stat(b.secondary, b.secondaryLabel) }
                    }
                    .frame(width: 112, alignment: .leading)
                }
            }
            if #available(iOS 17.0, *) { AcademicWidgetButtons(arabic: arabic) }
        }
    }

    private var hasButtons: Bool { if #available(iOS 17.0, *) { return true } else { return false } }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: String(n)).font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(n > 0 ? AcademicPalette.tint : .white)
            Text(label).font(.caption2).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
        }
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


// Home Screen reading of the app's existing, role-scoped briefing.
@available(iOS 17.0, *)
struct AcademicQuickAccessWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AcademicQuickAccess", provider: AcademicProvider()) { entry in
            QuickPanel(title: "أكاديمك", tint: Color(red: 0.1451, green: 0.2980, blue: 0.3490),
                first: ("التقويم", "calendar", AcademicLink.url("/app/calendar")),
                second: ("ما يحتاج انتباهك", "list.bullet", AcademicLink.url("/app/notifications")), reading: reading(entry), symbol: "graduationcap")
        }
        .configurationDisplayName("أكاديمك · نظرة موجزة")
        .description("نظرة على المعلومات المتاحة في التطبيق.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .accountCarPlayPolicy()
    }

    private func reading(_ entry: AcademicEntry) -> QuickReading? {
        guard let b = entry.briefing, !b.account.isEmpty else { return nil }
        return QuickReading(headline: b.headline, detail: b.detail,
            metrics: [(b.primaryLabel, b.primary), (b.secondaryLabel, b.secondary)],
            url: AcademicLink.url(b.destination), date: b.updatedAt, english: !b.arabic)
    }
}

@available(iOS 17.0, *)
private struct QuickReading {
    var headline: String
    var detail: String
    var metrics: [(String, Int)]
    var url: URL
    var date: Date?
    var english = false
    var progress: Double? = nil
}

@available(iOS 17.0, *)
private struct QuickPanel: View {
    let title: String
    let tint: Color
    let first: (String, String, URL)
    let second: (String, String, URL)
    let reading: QuickReading?
    let symbol: String
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.caption.weight(.semibold))
                    .padding(6).background(.white.opacity(0.17), in: Circle())
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                if let date = reading?.date {
                    Text(date, style: .relative).font(.caption2).foregroundStyle(.white.opacity(0.8))
                }
            }
            if let reading {
                Link(destination: reading.url) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reading.headline).font(.headline.weight(.semibold)).lineLimit(family == .systemLarge ? 4 : 2)
                        if !reading.detail.isEmpty {
                            Text(reading.detail).font(.caption).foregroundStyle(.white.opacity(0.84)).lineLimit(2)
                        }
                        if let progress = reading.progress {
                            ProgressView(value: progress).tint(.white)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.privacySensitive()
                if !reading.metrics.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(reading.metrics.prefix(2).enumerated()), id: \.offset) { _, metric in
                            HStack(spacing: 5) {
                                Text("\(metric.1)").font(.subheadline.monospacedDigit().weight(.bold))
                                Text(metric.0).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 9))
                        }
                    }.privacySensitive()
                }
            }
            if family == .systemLarge || reading == nil {
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    shortcut(first)
                    shortcut(second)
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.layoutDirection, reading?.english == true ? .leftToRight : .rightToLeft)
        .containerBackground(for: .widget) {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [tint, tint.opacity(0.85), Color(white: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().stroke(.white.opacity(0.08), lineWidth: 20).frame(width: 120, height: 120).offset(x: 35, y: -65)
            }.clipped()
        }
    }

    private func shortcut(_ item: (String, String, URL)) -> some View {
        Link(destination: item.2) {
            HStack(spacing: 6) {
                Image(systemName: item.1).font(.caption.weight(.semibold))
                Text(item.0).font(.caption.weight(.semibold)).lineLimit(2)
                Spacer(minLength: 0)
            }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 11))
        }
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
