import WidgetKit
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
import AppIntents

// MARK: - Live Activity: the next deadline, or an instructor's students' deadline
// (Lock Screen, Dynamic Island compact / expanded / minimal, Watch Smart Stack)
//
// The faces are in Shared/AcademicLiveFaces.swift (shared with the screenshot gallery); this file only puts them inside the regions
// ActivityKit supplies and wires the one action. The app's own indigo field, Latin digits whatever the language, the layout
// direction of the language the state was written in, the system's own timer for the countdown. No title, no course, no name, no
// grade: a moment, a count, the kind of submission and «received». «إخفاء» ends this card on this device and changes nothing
// about a project, a submission or a grade.

/// «إخفاء» / "Hide": HideAcademicLiveCardIntent.
@available(iOS 16.2, *)
private struct AcademicLiveActions: View {
    let state: AcademicLiveState
    var body: some View {
        if #available(iOS 17.0, *), !state.received {
            Button(intent: HideAcademicLiveCardIntent()) { AcademicHideLabel(arabic: state.arabic) }.buttonStyle(.plain)
        }
    }
}

/// The Lock Screen banner, the Always-On display and (iOS 18) the Smart Stack and CarPlay small family.
@available(iOS 16.2, *)
private struct AcademicLiveLockCard: View {
    let state: AcademicLiveState
    let stale: Bool
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LiveFamily {
            AcademicLiveCard(state: state, stale: stale, surface: .small)
                .activityBackgroundTint(dimmed ? .black : AcademicLiveFace.ground(dark: true))
        } full: {
            AcademicLiveCard(state: state, stale: stale, surface: dimmed ? .alwaysOn : .lockScreen) { AcademicLiveActions(state: state) }
                .activityBackgroundTint(dimmed ? .black : AcademicLiveFace.ground(dark: scheme == .dark))
                .activitySystemActionForegroundColor(scheme == .dark || dimmed ? AcademicLiveColors.tint : AcademicLiveColors.indigo)
        }
    }
}

@available(iOS 16.2, *)
struct AcademicDeadlineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AcademicLiveAttributes.self) { context in
            LiveRenderStyleReader { AcademicLiveLockCard(state: context.state, stale: context.isStale) }
                .widgetURL(AcademicLink.url("/app/calendar"))
        } dynamicIsland: { context in
            let s = context.state
            let stale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    LiveRenderStyleReader {
                        AcademicLiveCard(state: s, stale: stale, surface: .expanded) { AcademicLiveActions(state: s) }
                            .environment(\.colorScheme, .dark)
                    }
                }
            } compactLeading: {
                LiveRenderStyleReader { AcademicLiveCompactLeading(state: s, stale: stale) }
            } compactTrailing: {
                LiveRenderStyleReader { AcademicLiveCompactTrailing(state: s, stale: stale) }
            } minimal: {
                LiveRenderStyleReader { AcademicLiveMinimal(state: s, stale: stale) }
            }
            .keylineTint(AcademicPalette.tint)
            .widgetURL(AcademicLink.url("/app/calendar"))
        }
        .liveSmallFamily()
    }
}
#endif
