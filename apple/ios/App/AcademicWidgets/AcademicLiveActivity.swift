import WidgetKit
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit

// MARK: - Live Activity: the next deadline (Lock Screen, Dynamic Island compact / expanded / minimal)
//
// The app's own indigo field and pale-indigo tint, white text on both (contrast above 4.5:1). Digits are Latin whatever the
// language; the layout direction follows the language the app wrote the state in. No title, no name: a moment and a count.

private enum LiveText {
    static func label(_ ar: Bool) -> String { ar ? "موعد تسليم" : "Deadline" }
    static func ended(_ ar: Bool) -> String { ar ? "انتهى الموعد" : "Deadline passed" }
    static func others(_ n: Int, _ ar: Bool) -> String {
        if ar {
            switch n {
            case 1: return "وموعد آخر هذا الأسبوع"
            case 2: return "وموعدان آخران هذا الأسبوع"
            case 3...10: return "و\(n) مواعيد أخرى هذا الأسبوع"
            default: return "و\(n) موعدًا آخر هذا الأسبوع"
            }
        }
        return n == 1 ? "1 more this week" : "\(n) more this week"
    }
    static func when(_ s: AcademicLiveState) -> String { s.arabic ? (s.hasTime ? "الموعد" : "نهاية اليوم") : (s.hasTime ? "Due at" : "End of day") }
}

/// The countdown: running down to the moment, or a plain «passed» once it has (a timer range must never run backwards).
@available(iOS 16.2, *)
private struct LiveTimer: View {
    let state: AcademicLiveState
    let stale: Bool
    var body: some View {
        if stale || Date() >= state.due {
            Text(LiveText.ended(state.arabic)).lineLimit(1).minimumScaleFactor(0.6)
        } else {
            Text(timerInterval: Date()...state.due, countsDown: true)
                .monospacedDigit()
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
        if stale || Date() >= state.due {
            Capsule().fill(AcademicPalette.tint).frame(height: 5)
        } else {
            ProgressView(timerInterval: state.due.addingTimeInterval(-AcademicLiveRules.window)...state.due, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(AcademicPalette.tint)
        }
    }
}

@available(iOS 16.2, *)
private struct LiveBadge: View {
    var body: some View {
        Image(systemName: "hourglass")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(AcademicPalette.deep)
            .frame(width: 30, height: 30)
            .background(Circle().fill(AcademicPalette.tint))
            .accessibilityHidden(true)
    }
}

/// «إخفاء»: ends the card and keeps this deadline's card hidden (HideAcademicLiveCardIntent). Shows nothing of the deadline.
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                LiveBadge()
                Text(LiveText.label(state.arabic)).font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(AcademicPalette.tint)
                Spacer(minLength: 8)
                Text(state.arabic ? "أكاديمك" : "AcademicOS").font(.system(.caption2, design: .rounded).weight(.heavy)).foregroundStyle(.white.opacity(0.78))
                if #available(iOS 17.0, *) { LiveHideButton(arabic: state.arabic) }
            }
            HStack(alignment: .firstTextBaseline) {
                LiveTimer(state: state, stale: stale)
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .minimumScaleFactor(0.6).lineLimit(1)
                Spacer(minLength: 8)
                if state.hasTime && !stale {
                    HStack(spacing: 4) {
                        Text(LiveText.when(state))
                        Text(state.due, style: .time).environment(\.locale, Locale(identifier: "en_US")).environment(\.layoutDirection, .leftToRight)
                    }
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                } else if !stale {
                    Text(LiveText.when(state)).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                }
            }
            LiveBar(state: state, stale: stale)
            if state.others > 0 {
                Text(LiveText.others(state.others, state.arabic)).font(.caption).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(AcademicPalette.field)
        .environment(\.layoutDirection, state.arabic ? .rightToLeft : .leftToRight)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
    }
}

@available(iOS 16.2, *)
struct AcademicDeadlineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AcademicLiveAttributes.self) { context in
            LockScreenDeadline(state: context.state, stale: context.isStale)
                .activityBackgroundTint(AcademicPalette.deep)
                .activitySystemActionForegroundColor(AcademicPalette.tint)
                .widgetURL(AcademicLink.url("/app/calendar"))
        } dynamicIsland: { context in
            let s = context.state
            let stale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) { LiveBadge(); Text(LiveText.label(s.arabic)).font(.subheadline.weight(.bold)).foregroundStyle(AcademicPalette.tint).lineLimit(1) }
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
                            Text(LiveText.when(s)).font(.caption.weight(.semibold))
                            if s.hasTime && !stale { Text(s.due, style: .time).font(.caption.weight(.semibold)).environment(\.locale, Locale(identifier: "en_US")).environment(\.layoutDirection, .leftToRight) }
                            Spacer()
                            if s.others > 0 { Text(LiveText.others(s.others, s.arabic)).font(.caption).lineLimit(1).minimumScaleFactor(0.7) }
                            if #available(iOS 17.0, *) { LiveHideButton(arabic: s.arabic) }
                        }
                        .foregroundStyle(.white.opacity(0.85))
                    }
                    .environment(\.layoutDirection, s.arabic ? .rightToLeft : .leftToRight)
                }
            } compactLeading: {
                Image(systemName: "hourglass").foregroundStyle(AcademicPalette.tint)
            } compactTrailing: {
                LiveTimer(state: s, stale: stale)
                    .font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(AcademicPalette.tint)
                    .frame(maxWidth: 52).minimumScaleFactor(0.6).lineLimit(1)
            } minimal: {
                Image(systemName: "hourglass").foregroundStyle(AcademicPalette.tint)
            }
            .keylineTint(AcademicPalette.tint)
            .widgetURL(AcademicLink.url("/app/calendar"))
        }
    }
}
#endif
