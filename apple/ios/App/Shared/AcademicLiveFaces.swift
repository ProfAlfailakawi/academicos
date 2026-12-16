#if canImport(SwiftUI)
import SwiftUI

// MARK: - The faces of AcademicOS's Live Activity (plan 4: one hero, the app's identity, every surface)
//
// Built on LiveActivityKit's patterns and shapes (the deadline pattern, the timeline shape). Foundation and SwiftUI only (no
// ActivityKit, no WidgetKit), so the widget extension, the app and the screenshot gallery on the Mac draw the very same views.
//
// What reaches a screen: a kind word, the system's own countdown, a time of day, a count («3 of 5 ready», «12 of 40 in»), a few
// fixed phrases. Never a title, a course, a name or a grade. No image: the glyphs are SF Symbols and the colours the app's
// own indigo (AcademicPalette); no logo.

enum AcademicLiveColors {
    static let deep = Color(red: 15 / 255, green: 18 / 255, blue: 32 / 255)
    static let tint = Color(red: 166 / 255, green: 182 / 255, blue: 247 / 255)
    static let indigo = Color(red: 35 / 255, green: 52 / 255, blue: 107 / 255)
    static let amberNight = Color(red: 245 / 255, green: 190 / 255, blue: 90 / 255)
    static let amberDay = Color(red: 163 / 255, green: 98 / 255, blue: 10 / 255)
    static let redNight = Color(red: 255 / 255, green: 130 / 255, blue: 120 / 255)
    static let redDay = Color(red: 190 / 255, green: 40 / 255, blue: 40 / 255)
    static let greenNight = Color(red: 120 / 255, green: 214 / 255, blue: 160 / 255)
    static let greenDay = Color(red: 22 / 255, green: 110 / 255, blue: 62 / 255)
    static let paper = Color(red: 246 / 255, green: 247 / 255, blue: 252 / 255)
}

/// Phase 10 (charter 4.4 and 4.6): what AcademicOS asks of the kit's celebration and seasons, and the two hard switches.
///
/// The switches are compile-time constants on purpose. The card is drawn by the widget extension, which shares no App Group with the
/// app, so a per-person toggle in the app could not reach it; turning either off is a one-line revert of this constant.
///
/// What celebrates: ONLY a student's own hand-in, «تم التسليم» (`LiveCelebrationEnding.handedIn`), and only from a received card whose
/// `receivedAt` is the server store's real hand-in time (never the phone's clock, never a card without one). The instructor's card never
/// celebrates; neither does a deadline that passes, an exam, proctoring or a grade: nothing here knows or shows an outcome.
/// Seasons: Ramadan only (the kit computes it on the device). AcademicOS holds no exam-period or competition dates in the live state
/// (it carries a deadline, not an exam window), so none are injected and those two seasons never happen.
enum AcademicLiveBeauty {
    static let celebrationEnabled = true
    static let seasonsEnabled = true
    /// No exam or competition dates exist in the live state: nothing is injected.
    static let seasonWindows = LiveSeasonWindows()

    /// The kit's request for this card on this presentation (`slot` is "lock" or "expanded"), or nil when it must stay still.
    static func celebration(for s: AcademicLiveState, stale: Bool, slot: String, enabled: Bool = celebrationEnabled) -> LiveCelebrationRequest? {
        guard enabled, s.received, !s.isTeach, let at = s.receivedAt else { return nil }
        let key = "academic.handed-in." + s.key + "." + String(Int(at.timeIntervalSince1970.rounded(.down)))
        return LiveCelebrationRequest(ending: .handedIn, eventKey: key, finalAt: at, isOld: stale, slot: slot)
    }

    /// Where the card remembers what it already celebrated: the defaults of the process that draws it (the extension has its own).
    static func store() -> LiveCalmStore { LiveCalmStore(prefix: "academic.live.celebration") }
}

/// The thing that keeps ticking by itself: the system's countdown to the moment.
struct AcademicFaceTimer: Equatable {
    var since: Date
    var until: Date
}

enum AcademicLiveFace {
    /// How close the moment is «near» (amber): the hour the server alerts for.
    static let near: TimeInterval = AcademicLiveRules.nearWithin

    static func theme(for state: AcademicLiveState, dark: Bool, now: Date = Date(), timeZone: TimeZone = .current,
                      seasons: Bool = AcademicLiveBeauty.seasonsEnabled) -> LiveTheme {
        let base = LiveTheme(accent: dark ? AcademicLiveColors.tint : AcademicLiveColors.indigo,
                  symbol: state.received ? "checkmark.circle.fill" : (state.isTeach ? "person.2.fill" : "hourglass"),
                  progress: .timelineNow,
                  warm: dark ? AcademicLiveColors.amberNight : AcademicLiveColors.amberDay,
                  hot: dark ? AcademicLiveColors.redNight : AcademicLiveColors.redDay,
                  done: dark ? AcademicLiveColors.greenNight : AcademicLiveColors.greenDay)
        return LiveSeasonedTheme(base, now: now, windows: AcademicLiveBeauty.seasonWindows, timeZone: timeZone, enabled: seasons)
    }

    /// The Lock Screen's ground: the app's deep indigo by night, a pale paper by day (and black on the Always-On display).
    static func ground(dark: Bool) -> Color { dark ? AcademicLiveColors.deep : AcademicLiveColors.paper }

    /// «14:30»: the moment's clock in the person's own calendar, 24-hour, Latin digits.
    static func clock24(_ at: Date, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.timeZone = timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f.string(from: at)
    }

    static func isOver(_ s: AcademicLiveState, now: Date, stale: Bool) -> Bool { s.received || stale || now >= s.due }

    /// The countdown, or nil when the card is plain text (received, over, old): never a frozen 0:00.
    static func timer(for s: AcademicLiveState, now: Date, stale: Bool) -> AcademicFaceTimer? {
        guard !isOver(s, now: now, stale: stale) else { return nil }
        return AcademicFaceTimer(since: s.due.addingTimeInterval(-AcademicLiveRules.window), until: s.due)
    }

    static func summary(for s: AcademicLiveState, now: Date, stale: Bool, timeZone: TimeZone = .current) -> LivePatternSummary {
        let en = !s.arabic
        var out: LivePatternSummary
        let title = AcademicLiveWords.title(s)
        let others: String? = s.others > 0 ? AcademicLiveWords.others(s.others, s.arabic) : nil
        if s.received {
            out = LivePatternSummary(pattern: .sharedCard, hero: AcademicLiveWords.title(s), title: nil, footnote: nil, compactValue: "",
                                     compactGlyph: "checkmark", tone: .done, progress: LiveProgressData(fraction: 1))
        } else if isOver(s, now: now, stale: stale) {
            // A stale reading cannot establish that the deadline passed. Hide the timer and distinguish it from a confirmed time boundary.
            out = LivePatternSummary(pattern: .deadline, hero: stale ? AcademicLiveWords.outdated(s.arabic) : AcademicLiveWords.ended(s.arabic), title: title, footnote: nil, compactValue: "",
                                     compactGlyph: stale ? "clock.badge.exclamationmark" : "exclamationmark", tone: stale ? .muted : .urgent, progress: LiveProgressData(active: false))
            out.isOld = stale
        } else {
            let deadline = LiveDeadline(since: s.due.addingTimeInterval(-AcademicLiveRules.window), target: s.due,
                                        policy: LiveDeadlinePolicy(nearWithin: near))
            out = deadline.summary(now: now, english: en)
            out.title = title
            var parts: [String] = []
            if s.hasTime { parts.append(AcademicLiveWords.when(s) + " " + clock24(s.due, timeZone: timeZone)) } else { parts.append(AcademicLiveWords.when(s)) }
            if let counts = AcademicLiveWords.counts(s) { parts.append(counts) } else if let others { parts.append(others) }
            out.footnote = parts.joined(separator: " · ")
        }
        if s.waiting > 0, !s.received, !stale { out.chip = en ? "+\(s.waiting) more" : "و\(s.waiting) غيرها" }
        return out
    }
}

extension AcademicLiveRules {
    /// «Near»: inside this long before the moment the card turns amber and the server tells it once.
    static let nearWithin: TimeInterval = 3600
}

// MARK: - The card

/// One card, for every surface. The live moment is drawn by `AcademicTimedFace` with the system's own timer (a number written at
/// the last push would be old before the next); a plain moment (received, over, old) by the kit's `LivePatternView`.
/// `frozenAt` is for the screenshot gallery only: the timer pauses there so the pictures are the same on every run.
struct AcademicLiveCard<Accessory: View>: View {
    let state: AcademicLiveState
    var stale = false
    let surface: LiveSurface
    var now = Date()
    var frozenAt: Date? = nil
    var timeZone: TimeZone = .current
    /// False in the gallery and tests that must not touch the celebration memory.
    var celebrates = true
    let accessory: Accessory
    @Environment(\.colorScheme) private var scheme

    init(state: AcademicLiveState, stale: Bool = false, surface: LiveSurface, now: Date = Date(), frozenAt: Date? = nil,
         timeZone: TimeZone = .current, celebrates: Bool = true, @ViewBuilder accessory: () -> Accessory) {
        self.state = state; self.stale = stale; self.surface = surface; self.now = now; self.frozenAt = frozenAt
        self.timeZone = timeZone; self.celebrates = celebrates; self.accessory = accessory()
    }

    /// The Lock Screen (also its Always-On look) and the expanded island each play the moment once; the small family, the compact and the
    /// minimal island never do.
    private var celebrationSlot: String? {
        switch surface {
        case .lockScreen, .alwaysOn: return "lock"
        case .expanded: return "expanded"
        default: return nil
        }
    }

    var body: some View {
        let dark = scheme == .dark || surface.forcesDark
        let theme = AcademicLiveFace.theme(for: state, dark: dark, now: now, timeZone: timeZone)
        let summary = AcademicLiveFace.summary(for: state, now: now, stale: stale, timeZone: timeZone)
        let request = celebrationSlot.flatMap { AcademicLiveBeauty.celebration(for: state, stale: stale, slot: $0) }
        let face = Group {
            if let timer = AcademicLiveFace.timer(for: state, now: now, stale: stale) {
                AcademicTimedFace(summary: summary, theme: theme, surface: surface, timer: timer, english: !state.arabic,
                                  frozenAt: frozenAt, accessory: accessory.opacity(surface == .alwaysOn ? 0.55 : 1))
            } else {
                LivePatternView(summary: summary, theme: theme, surface: surface, english: !state.arabic) { accessory.opacity(surface == .alwaysOn ? 0.55 : 1) }
            }
        }
        .liveCardLanguage(english: !state.arabic)
        // The gallery and tests (`celebrates: false`) leave the phase to their caller; the shipped card always owns it.
        if celebrates { face.liveCelebration(request, store: AcademicLiveBeauty.store()) } else { face }
    }
}

extension AcademicLiveCard where Accessory == EmptyView {
    init(state: AcademicLiveState, stale: Bool = false, surface: LiveSurface, now: Date = Date(), frozenAt: Date? = nil, timeZone: TimeZone = .current,
         celebrates: Bool = true) {
        self.init(state: state, stale: stale, surface: surface, now: now, frozenAt: frozenAt, timeZone: timeZone, celebrates: celebrates) { EmptyView() }
    }
}

/// The two island regions beside the camera and the minimal island, from the same summary.
struct AcademicLiveCompactLeading: View {
    let state: AcademicLiveState
    var stale = false
    var now = Date()
    var body: some View {
        LiveCompactLeading(summary: AcademicLiveFace.summary(for: state, now: now, stale: stale), theme: AcademicLiveFace.theme(for: state, dark: true))
    }
}

struct AcademicLiveCompactTrailing: View {
    let state: AcademicLiveState
    var stale = false
    var now = Date()
    var frozenAt: Date? = nil
    @Environment(\.liveRenderStyle) private var style

    var body: some View {
        let theme = AcademicLiveFace.theme(for: state, dark: true, now: now)
        let summary = AcademicLiveFace.summary(for: state, now: now, stale: stale)
        if stale {
            Image(systemName: "clock.badge.exclamationmark").font(.system(size: 16, weight: .bold)).foregroundStyle(style.color(theme.color(.muted), level: 0.6))
        } else if let timer = AcademicLiveFace.timer(for: state, now: now, stale: stale) {
            AcademicTimerText(since: timer.since, until: timer.until, frozenAt: frozenAt)
                .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(style.color(theme.color(summary.tone)))
                .lineLimit(1).minimumScaleFactor(0.6).monospacedDigit().frame(maxWidth: 56)
        } else {
            LiveCompactTrailing(summary: summary, theme: theme)
        }
    }
}

struct AcademicLiveMinimal: View {
    let state: AcademicLiveState
    var stale = false
    var now = Date()
    var body: some View {
        LiveMinimal(summary: AcademicLiveFace.summary(for: state, now: now, stale: stale), theme: AcademicLiveFace.theme(for: state, dark: true))
    }
}

/// The system's own countdown text; paused at `frozenAt` only in the gallery.
struct AcademicTimerText: View {
    let since: Date
    let until: Date
    var frozenAt: Date? = nil
    /// A range whose start never passes its end, whatever the clock says (a range the other way round would crash).
    static func range(since: Date, until: Date, frozenAt: Date?) -> ClosedRange<Date> {
        min(frozenAt ?? max(Date(), since), until)...until
    }
    var body: some View {
        Text(timerInterval: Self.range(since: since, until: until, frozenAt: frozenAt), pauseTime: frozenAt, countsDown: true, showsHours: true)
            .multilineTextAlignment(.leading)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - The face with a countdown in it

struct AcademicTimedFace<Accessory: View>: View {
    let summary: LivePatternSummary
    let theme: LiveTheme
    let surface: LiveSurface
    let timer: AcademicFaceTimer
    let english: Bool
    var frozenAt: Date? = nil
    let accessory: Accessory

    var body: some View {
        AcademicTimedBody(summary: summary, theme: theme, surface: surface, timer: timer, frozenAt: frozenAt, accessory: accessory)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: summary.spoken(english: english)))
    }
}

struct AcademicTimedBody<Accessory: View>: View {
    let summary: LivePatternSummary
    let theme: LiveTheme
    let surface: LiveSurface
    let timer: AcademicFaceTimer
    var frozenAt: Date? = nil
    let accessory: Accessory

    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var scheme
    @Environment(\.liveRenderStyle) private var style
    @ScaledMetric(relativeTo: .body) private var unit: CGFloat = 1

    private var dimmed: Bool { surface == .alwaysOn }
    private var s: CGFloat { min(unit, 1.6) }
    /// Tinted and clear (best effort): the plain text colour instead of a saturated tone; the state is still told by the words and the shape.
    private var tint: Color { let c = style.color(theme.color(summary.tone)); return dimmed ? c.opacity(0.65) : c }
    /// The season's colour on this surface, only in full colour (the kit's rule), nil without a season.
    private var seasonColor: Color? {
        guard let season = theme.season, style.isFullColor else { return nil }
        let c = (dimmed || surface.forcesDark || scheme == .dark) ? season.dark.color : season.light.color
        return dimmed ? c.opacity(0.65) : c
    }
    private var primary: Color { dimmed ? Color.white.opacity(0.75) : (surface.forcesDark ? .white : .primary) }
    private var secondary: Color { dimmed ? Color.white.opacity(0.5) : (surface.forcesDark ? Color(white: 0.7) : .secondary) }
    private var track: Color { secondary.opacity(0.3) }

    var body: some View {
        switch surface {
        case .compact:
            HStack(spacing: 0) {
                LiveCompactLeading(summary: summary, theme: theme)
                Spacer(minLength: 70)
                AcademicTimerText(since: timer.since, until: timer.until, frozenAt: frozenAt)
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(tint)
                    .lineLimit(1).minimumScaleFactor(0.6).monospacedDigit().frame(maxWidth: 56)
            }
            .padding(.horizontal, 14)
        case .minimal: LiveMinimal(summary: summary, theme: theme)
        case .small:
            HStack(spacing: 10) {
                Image(systemName: theme.symbol).font(.system(size: 20 * s, weight: .semibold)).foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 6) {
                    hero(size: 28 * min(s, 1.3))
                    LiveTimelineNow(data: summary.progress, color: tint, track: track, rtl: direction == .rightToLeft).frame(height: 10)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
        case .lockScreen, .expanded, .alwaysOn: full(scale: 1)
        case .stand: full(scale: 2.4)
        }
    }

    private func full(scale: CGFloat) -> some View {
        ViewThatFits(in: .vertical) {
            card(scale: scale, title: true, footnote: true)
            card(scale: scale, title: true, footnote: false)
            card(scale: scale, title: false, footnote: false)
        }
    }

    private func card(scale: CGFloat, title: Bool, footnote: Bool) -> some View {
        let pad = 14 * scale
        let text = scale * s
        let heroSize: CGFloat = surface == .stand
            ? CGFloat(LiveStandScale.heroSize(width: 640 - 2 * Double(pad) - 190, height: 360, characters: max(5, summary.hero.count), floor: 40, ceiling: 140))
            : (surface == .expanded ? 30 : 34) * min(s, 1.3)
        return VStack(alignment: .leading, spacing: 8 * scale) {
            HStack(alignment: .center, spacing: 12 * scale) {
                Image(systemName: theme.symbol).font(.system(size: 20 * scale * s, weight: .semibold)).foregroundStyle(tint)
                    .frame(width: 36 * scale * s, height: 36 * scale * s)
                    .background(Circle().fill((seasonColor ?? tint).opacity(dimmed ? 0.1 : (seasonColor == nil ? 0.16 : 0.24))))
                VStack(alignment: .leading, spacing: 2 * scale) {
                    if title, let t = summary.title { Text(verbatim: t).font(.system(size: 12 * text, weight: .medium)).foregroundStyle(secondary).lineLimit(surface == .stand ? 2 : 1).minimumScaleFactor(0.75) }
                    hero(size: heroSize)
                    if footnote, let f = summary.footnote { Text(verbatim: f).font(.system(size: 11 * text)).foregroundStyle(secondary).lineLimit(1).minimumScaleFactor(0.8) }
                }
                Spacer(minLength: 8 * scale)
                if let season = theme.season {
                    Image(systemName: season.symbol).font(.system(size: 13 * text, weight: .semibold))
                        .foregroundStyle(seasonColor ?? secondary).accessibilityHidden(true)
                }
                if let chip = summary.chip {
                    Text(verbatim: chip).font(.system(size: 11 * text, weight: .semibold)).foregroundStyle(tint)
                        .padding(.horizontal, 8 * text).padding(.vertical, 3 * text).background(Capsule().fill(tint.opacity(0.16)))
                }
            }
            LiveTimelineNow(data: summary.progress, color: tint, track: track, rtl: direction == .rightToLeft).frame(height: 16 * scale)
            if Accessory.self != EmptyView.self { accessory.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(.horizontal, pad)
        .padding(.vertical, 10 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(summary.isOld ? 0.85 : 1)
    }

    /// The hero: the system's timer, in the same type as the kit's hero.
    private func hero(size: CGFloat) -> some View {
        AcademicTimerText(since: timer.since, until: timer.until, frozenAt: frozenAt)
            .font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(summary.isOld ? secondary : primary)
            .lineLimit(1).minimumScaleFactor(0.45).monospacedDigit().contentTransition(.numericText())
    }
}

// MARK: - The action: Hide (it changes nothing about a project, a submission or a grade)

/// The button's look, shared by the widget (where it is wrapped in a `Button(intent:)`) and the gallery.
struct AcademicHideLabel: View {
    let arabic: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let title = arabic ? "إخفاء" : "Hide"
        Group {
            if typeSize.isAccessibilitySize {
                Image(systemName: "eye.slash").accessibilityLabel(Text(verbatim: title))
            } else {
                Label(title, systemImage: "eye.slash").labelStyle(.titleAndIcon).lineLimit(1)
            }
        }
        .font(.caption2.weight(.semibold))
        .padding(.vertical, 4).padding(.horizontal, 12)
        .foregroundStyle(scheme == .dark ? Color.white : Color.primary)
        .background(Color.primary.opacity(0.1), in: Capsule())
    }
}
#endif
