import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Starts, updates and ends the deadline Live Activity from the app itself. Local only: no push token, no server.
/// It runs a Live Activity for a deadline that really falls inside the next hours (from the deadlines the person's own
/// screen already loaded) and ends it as soon as there is none. iOS limits what an app can do here: a local
/// activity can only be started while the app is in the foreground, and the system ends it by itself after eight hours.
@MainActor
enum AcademicLive {
    static func sync(_ state: AcademicLiveState?) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        // The person hid this deadline's card («إخفاء» on the card): not started again for the same deadline.
        let hidden = UserDefaults.standard.string(forKey: AcademicLiveDismissal.key)
        let decision = AcademicLiveDismissal.decide(state, hidden: hidden)
        if decision.hidden != hidden { UserDefaults.standard.set(decision.hidden, forKey: AcademicLiveDismissal.key) }
        guard decision.show, let state, ActivityAuthorizationInfo().areActivitiesEnabled else { end(); return }
        let content = ActivityContent(state: state, staleDate: state.due)
        let all = Activity<AcademicLiveAttributes>.activities
        // An ended or dismissed activity can linger in the list; it is never shown again, so start afresh.
        for gone in all where gone.activityState != .active { Task { await gone.end(nil, dismissalPolicy: .immediate) } }
        let running = all.filter { $0.activityState == .active }
        if let current = running.first {
            for extra in running.dropFirst() { Task { await extra.end(nil, dismissalPolicy: .immediate) } }
            if current.content.state != state { Task { await current.update(content) } }
        } else {
            do { _ = try Activity.request(attributes: AcademicLiveAttributes(), content: content, pushType: nil) }
            catch { NSLog("[Live] request failed: %@", String(describing: error)) }
        }
        #endif
    }

    /// The deadline passed, there is none left, or the person signed out: nothing stays on the Lock Screen.
    static func end() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        for a in Activity<AcademicLiveAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        #endif
    }
}
