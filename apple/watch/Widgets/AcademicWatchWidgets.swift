import RelevanceKit
import SwiftUI
import WidgetKit

// MARK: - Complications and the Smart Stack
//
// Both widgets read the reading the watch app keeps in the shared keychain item (WatchVault): no network, no App Group.
// The face says one thing: the next deadline («5 ساعات», then the live count in its last day), or for an instructor the
// students' count («12/40»). The Smart Stack card «مواعيدي» rises before a deadline and all day on a defense day.
// The timeline has an entry at each moment the meaning changes; each carries its relevance.

@main
struct AcademicWatchWidgets: WidgetBundle {
    var body: some Widget {
        AcademicFaceComplication()
        AcademicStackWidget()
    }
}

struct AcademicEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot?
    let relevance: TimelineEntryRelevance?
}

struct AcademicProvider: TimelineProvider {
    private var sample: WatchSnapshot? { AcademicWristSample.snapshot("student", at: Date()) }

    func placeholder(in context: Context) -> AcademicEntry {
        AcademicEntry(date: Date(), snapshot: sample, relevance: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (AcademicEntry) -> Void) {
        let kept = WatchVault.read()
        completion(AcademicEntry(date: Date(), snapshot: context.isPreview && kept == nil ? sample : kept, relevance: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AcademicEntry>) -> Void) {
        let now = Date()
        guard let s = WatchVault.read() else {
            completion(Timeline(entries: [AcademicEntry(date: now, snapshot: nil, relevance: nil)], policy: .never))
            return
        }
        let entries = AcademicWrist.timelineDates(s, from: now).map { date in
            AcademicEntry(date: date, snapshot: s, relevance: TimelineEntryRelevance(score: AcademicWrist.relevance(s, at: date)))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    func relevance() async -> WidgetRelevance<Void> {
        WidgetRelevance(AcademicWrist.relevantSpans(WatchVault.read(), from: Date()).map { span in
            if #available(watchOS 26.0, *) { return WidgetRelevanceAttribute(context: .date(interval: span, kind: .scheduled)) }
            return WidgetRelevanceAttribute(context: .date(from: span.start, to: span.end))
        })
    }
}

struct AcademicFaceComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AcademicWristKinds.face, provider: AcademicProvider()) { entry in
            FaceView(entry: entry)
        }
        .configurationDisplayName(AcademicWristText.current.faceName)
        .description(AcademicWristText.current.faceDescription)
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct AcademicStackWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AcademicWristKinds.stack, provider: AcademicProvider()) { entry in
            StackView(entry: entry)
        }
        .configurationDisplayName(AcademicWristText.current.stackName)
        .description(AcademicWristText.current.stackDescription)
        .supportedFamilies([.accessoryRectangular])
    }
}

// MARK: - What an entry says

private struct Glance {
    let face: AcademicFace
    let snapshot: WatchSnapshot?
    let date: Date
    let text = AcademicWristText.current

    init(_ entry: AcademicEntry) {
        face = AcademicWrist.face(entry.snapshot, at: entry.date)
        snapshot = entry.snapshot
        date = entry.date
    }

    var zone: TimeZone { snapshot?.timeZone ?? .current }

    var moment: AcademicWristDeadline? {
        switch face {
        case .deadline(let d, _), .teach(let d, _): return d
        case .state: return nil
        }
    }

    var symbol: String {
        if let d = moment { return AcademicWristStyle.symbol(for: d.kind) }
        if case .state(let day) = face { return AcademicWristStyle.symbol(for: day) }
        return AcademicWristStyle.symbol(for: .waiting)
    }

    /// The coarse time left: «5 ساعات», «3 أيام».
    var left: String? { moment.map { WatchDeadline.coarse($0.due.timeIntervalSince(date), words: text.kit) } }

    /// The one line a face may carry: «واجب · 5 ساعات», «موعد تسليم طلابك · سلّم 12 من 40», or the state's short line.
    var line: String {
        guard let d = moment else {
            if case .state(let day) = face { return text.shortLine(for: day) }
            return text.openPhoneShort
        }
        if d.isTeach, let count = text.count(d) { return count }
        return [text.title(d.kind), left].compactMap { $0 }.joined(separator: " · ")
    }

    /// A big short value for the circle and the corner: an instructor's count, else the time left in its shortest form.
    var number: String? {
        guard let d = moment else { return nil }
        if d.isTeach, let n = text.countShort(d) { return n }
        return left
    }

    var tone: WatchTone { moment.map { WatchDeadline.tone(deadline: $0.due, now: date) } ?? .comfortable }

    /// The live count, only in the last day and only from a trusted reading.
    var countdown: ClosedRange<Date>? {
        guard let d = moment, AcademicWrist.showsLiveCount(d, at: date), let s = snapshot, AcademicWrist.isTrusted(s, at: date) else { return nil }
        return date...d.due
    }
}

struct FaceView: View {
    let entry: AcademicEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let g = Glance(entry)
        content(g)
            .watchLanguage(arabic: g.text.arabic)
            .containerBackground(for: .widget) { AcademicWristStyle.field }
    }

    @ViewBuilder
    private func content(_ g: Glance) -> some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: g.symbol).font(.system(size: 10)).widgetAccentable()
                    if let r = g.countdown, g.moment?.isTeach == false {
                        Text(timerInterval: r, countsDown: true)
                            .font(.system(.caption, design: .rounded).weight(.semibold).monospacedDigit())
                            .multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(1).clockDirection()
                    } else if let n = g.number {
                        Text(n).font(.system(.caption, design: .rounded).weight(.semibold).monospacedDigit())
                            .multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(2)
                    }
                }
            }
        case .accessoryCorner:
            Image(systemName: g.symbol)
                .font(.title3)
                .widgetAccentable()
                .widgetLabel { Text(g.line) }
        case .accessoryInline:
            Text(g.line)
        default:
            RectLines(g: g)
        }
    }
}

struct StackView: View {
    let entry: AcademicEntry

    var body: some View {
        let g = Glance(entry)
        RectLines(g: g)
            .watchLanguage(arabic: g.text.arabic)
            .containerBackground(for: .widget) { AcademicWristStyle.field }
    }
}

/// Three lines: what the moment is, the count (live in the last day), and when it falls with its count.
private struct RectLines: View {
    let g: Glance
    @Environment(\.isLuminanceReduced) private var dimmed

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let d = g.moment {
                Label(AcademicWrist.defenseToday(g.snapshot, at: g.date) != nil ? g.text.defenseToday : g.text.title(d.kind), systemImage: g.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AcademicWristStyle.brand)
                    .widgetAccentable()
                    .lineLimit(1)
                if let r = g.countdown, !dimmed {
                    Text(timerInterval: r, countsDown: true).font(.headline).monospacedDigit().clockDirection().lineLimit(1)
                } else {
                    Text(g.left ?? "").font(.headline).lineLimit(1)
                }
                Text([g.text.due(d, now: g.date, zone: g.zone), g.text.countShort(d)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Label(g.text.appName, systemImage: g.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AcademicWristStyle.brand)
                    .widgetAccentable()
                    .lineLimit(1)
                Text(g.line).font(.headline).lineLimit(2)
                if case .state(.stale(let read)) = g.face {
                    Text(g.text.lastUpdate(g.text.kit.when(read, now: g.date, zone: g.zone))).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
