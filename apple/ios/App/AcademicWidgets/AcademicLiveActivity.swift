import WidgetKit
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit

// MARK: - Live Activity: the next deadline (Lock Screen, Dynamic Island compact / expanded / minimal, Watch Smart Stack)
//
// The app's own indigo field and pale-indigo tint, white text on both (contrast above 4.5:1). Digits are Latin whatever the
// language; the layout direction follows the language the state was written in. The words are AcademicLiveWords' (shared with
// the tests). No title, no course, no name, no grade: a moment, a count, the kind of submission and «received».
// The numbers roll (liveNumeric), the type size is capped at the first accessibility size, the whole card is one sentence to
// VoiceOver, and Always-On uses quieter colours (LiveActivityKit's views).

/// The countdown: running down to the moment, or a plain «passed» once it has (a timer range must never run backwards).
@available(iOS 16.2, *)
private struct LiveTimer: View {
    let state: AcademicLiveState
    let stale: Bool
    var body: some View {
        if state.received {
            Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
        } else if stale || Date() >= state.due {
            Text(AcademicLiveWords.ended(state.arabic)).lineLimit(1).minimumScaleFactor(0.6)
        } else {
            Text(timerInterval: Date()...state.due, countsDown: true)
                .liveNumeric()
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

@available(iOS 16.2, *)
private struct LiveBar: View {
    let state: AcademicLiveState
    let stale: Bool
    var body: some View {
        if state.received || stale || Date() >= state.due {
            Capsule().fill(AcademicPalette.tint).frame(height: 5)
        } else {
            ProgressView(timerInterval: state.due.addingTimeInterval(-AcademicLiveRules.window)...state.due, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(AcademicPalette.tint)
        }
    }
}

@available(iOS 16.2, *)
private struct LiveBadge: View {
    let received: Bool
    var body: some View {
        Image(systemName: received ? "checkmark" : "hourglass")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(AcademicPalette.deep)
            .frame(width: 30, height: 30)
            .background(Circle().fill(AcademicPalette.tint))
            .accessibilityHidden(true)
    }
}

/// «إخفاء» / "Hide": hides the card (HideAcademicLiveCardIntent). It marks nothing submitted and shows nothing of the deadline.
@available(iOS 17.0, *)
private struct LiveHideButton: View {
    let arabic: Bool
    var body: some View {
        Button(intent: HideAcademicLiveCardIntent()) {
            Label(arabic ? "إخفاء" : "Hide", systemImage: "eye.slash")
        }
        .font(.caption2.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(AcademicPalette.tint)
    }
}

@available(iOS 16.2, *)
private struct LockScreenDeadline: View {
    let state: AcademicLiveState
    let stale: Bool
    @Environment(\.isLuminanceReduced) private var dim

    var body: some View {
        let ended = state.received || stale || Date() >= state.due
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LiveBadge(received: state.received)
                Text(AcademicLiveWords.title(state)).font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(LiveDim.color(AcademicPalette.tint, dim))
                Spacer(minLength: 8)
                Text(state.arabic ? "أكاديمك" : "AcademicOS").font(.system(.caption2, design: .rounded).weight(.heavy)).foregroundStyle(.white.opacity(0.78))
                if #available(iOS 17.0, *), !state.received { LiveHideButton(arabic: state.arabic) }
            }
            HStack(alignment: .firstTextBaseline) {
                LiveTimer(state: state, stale: stale)
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .minimumScaleFactor(0.6).lineLimit(1)
                Spacer(minLength: 8)
                if state.hasTime && !ended {
                    HStack(spacing: 4) {
                        Text(AcademicLiveWords.when(state))
                        Text(state.due, style: .time).environment(\.locale, Locale(identifier: "en_US")).environment(\.layoutDirection, .leftToRight)
                    }
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                } else if !ended {
                    Text(AcademicLiveWords.when(state)).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                }
            }
            LiveBar(state: state, stale: stale)
            if state.others > 0 && !state.received {
                Text(AcademicLiveWords.others(state.others, state.arabic)).font(.caption).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(LiveDim.background(AcademicPalette.deep, dim))
        .liveDirection(english: !state.arabic)
        .liveTypeCap()
        .liveSpoken(AcademicLiveWords.spoken(state, stale: stale))
    }
}

/// The designed small view (Apple Watch Smart Stack, CarPlay): the kind, the countdown and nothing else.
@available(iOS 16.2, *)
private struct SmallDeadline: View {
    let state: AcademicLiveState
    let stale: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                LiveBadge(received: state.received)
                Text(AcademicLiveWords.title(state)).font(.caption.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            LiveTimer(state: state, stale: stale)
                .font(.system(.title3, design: .rounded).weight(.heavy)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .foregroundStyle(.white)
        .padding(10)
        .liveDirection(english: !state.arabic)
        .liveTypeCap()
        .liveSpoken(AcademicLiveWords.spoken(state, stale: stale))
    }
}

@available(iOS 16.2, *)
struct AcademicDeadlineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AcademicLiveAttributes.self) { context in
            LiveFamily {
                SmallDeadline(state: context.state, stale: context.isStale)
            } full: {
                LockScreenDeadline(state: context.state, stale: context.isStale)
            }
            .activityBackgroundTint(AcademicPalette.deep)
            .activitySystemActionForegroundColor(AcademicPalette.tint)
            .widgetURL(AcademicLink.url("/app/calendar"))
        } dynamicIsland: { context in
            let s = context.state
            let stale = context.isStale
            let ended = s.received || stale || Date() >= s.due
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) { LiveBadge(received: s.received); Text(AcademicLiveWords.title(s)).font(.subheadline.weight(.bold)).foregroundStyle(AcademicPalette.tint).lineLimit(1) }
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTimer(state: s, stale: stale)
                        .font(.system(.title2, design: .rounded).weight(.heavy)).foregroundStyle(.white)
                        .minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: 110, alignment: .trailing).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        LiveBar(state: s, stale: stale)
                        HStack {
                            if !s.received { Text(AcademicLiveWords.when(s)).font(.caption.weight(.semibold)) }
                            if s.hasTime && !ended { Text(s.due, style: .time).font(.caption.weight(.semibold)).environment(\.locale, Locale(identifier: "en_US")).environment(\.layoutDirection, .leftToRight) }
                            Spacer()
                            if s.others > 0 && !s.received { Text(AcademicLiveWords.others(s.others, s.arabic)).font(.caption).lineLimit(1).minimumScaleFactor(0.7) }
                            if #available(iOS 17.0, *), !s.received { LiveHideButton(arabic: s.arabic) }
                        }
                        .foregroundStyle(.white.opacity(0.85))
                    }
                    .liveDirection(english: !s.arabic)
                    .liveTypeCap()
                }
            } compactLeading: {
                Image(systemName: s.received ? "checkmark" : "hourglass").foregroundStyle(AcademicPalette.tint).accessibilityHidden(true)
            } compactTrailing: {
                LiveTimer(state: s, stale: stale)
                    .font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(AcademicPalette.tint)
                    .frame(maxWidth: 52).minimumScaleFactor(0.6).lineLimit(1)
                    .accessibilityLabel(AcademicLiveWords.spoken(s, stale: stale))
            } minimal: {
                Image(systemName: s.received ? "checkmark" : "hourglass").foregroundStyle(AcademicPalette.tint)
                    .accessibilityLabel(AcademicLiveWords.spoken(s, stale: stale))
            }
            .keylineTint(AcademicPalette.tint)
            .widgetURL(AcademicLink.url("/app/calendar"))
        }
        .liveSmallFamily()
    }
}
#endif
