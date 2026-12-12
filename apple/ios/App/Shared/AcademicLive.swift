import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

// MARK: - Live Activity: the next deadline, counted down on the Lock Screen and in the Dynamic Island
//
// Shared by the app and the widget extension (one file, two targets). Started and ended by the app, and by the server
// through ActivityKit push tokens (apple/LIVE_ACTIVITY.md). It carries a moment, a count, the kind of submission
// (assignment / project / defense, chosen by the person) and «received»: never a project title, a course, a message,
// a name or a grade, because a Lock Screen is read by whoever holds the phone. Foundation only outside the iOS branch,
// so the unit tests run the state; `server/academic-live.ts` builds the same state and a contract test pins both.

struct AcademicLiveState: Codable, Hashable {
    /// When the deadline falls. A whole-day deadline (the server sends a date only) falls at the end of that day.
    var due: Date
    /// False when `due` is the end of a whole day rather than a stated time.
    var hasTime: Bool
    /// Further deadlines inside the next seven days.
    var others: Int
    var arabic: Bool
    /// `assignment`, `project` or `defense` when the person chose one for this deadline; nil otherwise.
    var kind: String? = nil
    /// The person handed it in: the card says so for a few minutes, then goes.
    var received: Bool = false

    init(due: Date, hasTime: Bool, others: Int, arabic: Bool, kind: String? = nil, received: Bool = false) {
        self.due = due; self.hasTime = hasTime; self.others = others; self.arabic = arabic
        self.kind = AcademicLiveKind.known(kind); self.received = received
    }

    // A state pushed by an older server (no `kind`, no `received`) must still decode: a card that fails to decode vanishes.
    private enum CodingKeys: String, CodingKey { case due, hasTime, others, arabic, kind, received }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        due = try c.decode(Date.self, forKey: .due)
        hasTime = (try? c.decodeIfPresent(Bool.self, forKey: .hasTime)) ?? false
        others = (try? c.decodeIfPresent(Int.self, forKey: .others)) ?? 0
        arabic = (try? c.decodeIfPresent(Bool.self, forKey: .arabic)) ?? true
        kind = AcademicLiveKind.known(try? c.decodeIfPresent(String.self, forKey: .kind))
        received = (try? c.decodeIfPresent(Bool.self, forKey: .received)) ?? false
    }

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
    /// «Received» and «deadline passed» stay this long.
    static let linger: TimeInterval = 15 * 60
    /// The one key of the card: there is only ever one, and it follows the nearest deadline.
    static let cardKey = "academic.next-deadline"
}

/// A list of deadlines read from the person's own screen may only start, update or end the card while it is a recent, live
/// reading. A stored copy (offline) or a list read long ago (or none yet, as at launch) can be older than what the server
/// already did to the card (started it, ended it because the deadline was deleted, said «received»), and would write over it.
enum AcademicLiveFreshness {
    /// Inside the server's own 15-minute check.
    static let maxAge: TimeInterval = 10 * 60
    static func canWrite(loadedAt: Date?, fromCache: Bool, now: Date = Date()) -> Bool {
        guard !fromCache, let loadedAt else { return false }
        let age = now.timeIntervalSince(loadedAt)
        return age >= -60 && age <= maxAge
    }
}

/// The words for the kinds a person can choose. Anything else is dropped, so a title can never ride in this field.
enum AcademicLiveKind {
    static let all = ["assignment", "project", "defense"]
    static func known(_ raw: String?) -> String? { raw.flatMap { all.contains($0) ? $0 : nil } }
    static func label(_ kind: String?, arabic: Bool) -> String? {
        switch known(kind) {
        case "assignment": return arabic ? "واجب" : "Assignment"
        case "project": return arabic ? "مشروع" : "Project"
        case "defense": return arabic ? "مناقشة" : "Defense"
        default: return nil
        }
    }
}

/// What the card says, in one place: the views, the spoken sentence and the tests read the same words.
enum AcademicLiveWords {
    static func title(_ s: AcademicLiveState) -> String {
        if s.received { return s.arabic ? "تم الاستلام" : "Received" }
        return AcademicLiveKind.label(s.kind, arabic: s.arabic) ?? (s.arabic ? "موعد تسليم" : "Deadline")
    }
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

    /// The whole card as one sentence for VoiceOver (time left as a duration, never a title).
    static func spoken(_ s: AcademicLiveState, now: Date = Date(), stale: Bool = false) -> String {
        if s.received { return title(s) }
        let ar = s.arabic
        var parts = [title(s)]
        if stale || now >= s.due { parts.append(ended(ar)) }
        else {
            let minutes = max(1, Int((s.due.timeIntervalSince(now) / 60).rounded(.up)))
            let h = minutes / 60, m = minutes % 60
            if ar { parts.append("متبقّي " + [h > 0 ? "\(h) ساعة" : nil, m > 0 ? "\(m) دقيقة" : nil].compactMap { $0 }.joined(separator: " و")) }
            else { parts.append("Time left " + [h > 0 ? "\(h) h" : nil, m > 0 ? "\(m) min" : nil].compactMap { $0 }.joined(separator: " ")) }
        }
        if s.others > 0 { parts.append(others(s.others, ar)) }
        return parts.joined(separator: ar ? "، " : ". ")
    }
}

#if canImport(ActivityKit) && os(iOS)
@available(iOS 16.1, *)
struct AcademicLiveAttributes: ActivityAttributes {
    typealias ContentState = AcademicLiveState
}

/// «إخفاء» on the card runs in the app's process; the widget extension has no handler and does nothing.
enum AcademicLiveHideHook {
    nonisolated(unsafe) static var handler: (@Sendable () async -> Void)?
}
#endif
