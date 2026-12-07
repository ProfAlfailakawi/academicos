import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

// MARK: - Live Activity: the next deadline, counted down on the Lock Screen and in the Dynamic Island
//
// Shared by the app and the widget extension (one file, two targets). Started and ended locally by the app
// (no push token, no server, no App Group). It carries a moment, a count and a language flag: never a project
// title, a message or a grade, because a Lock Screen is read by whoever holds the phone. Foundation only, so the
// unit tests run the state; the ActivityKit part is compiled for iOS alone.

struct AcademicLiveState: Codable, Hashable {
    /// When the deadline falls. A whole-day deadline (the server sends a date only) falls at the end of that day.
    var due: Date
    /// False when `due` is the end of a whole day rather than a stated time.
    var hasTime: Bool
    /// Further deadlines inside the next seven days.
    var others: Int
    var arabic: Bool

    /// The share of the countdown window already spent, 0...1 (for the bar).
    func spent(now: Date = Date(), window: TimeInterval = AcademicLiveRules.window) -> Double {
        let left = due.timeIntervalSince(now)
        guard left > 0 else { return 1 }
        return min(max(1 - left / window, 0), 1)
    }
}

enum AcademicLiveRules {
    /// The Live Activity starts this long before the deadline (iOS ends any activity after eight hours, so the window stays inside that).
    static let window: TimeInterval = 7 * 3600
    /// How far ahead «further deadlines» counts.
    static let lookahead: TimeInterval = 7 * 24 * 3600
}

#if canImport(ActivityKit) && os(iOS)
@available(iOS 16.1, *)
struct AcademicLiveAttributes: ActivityAttributes {
    typealias ContentState = AcademicLiveState
}
#endif
