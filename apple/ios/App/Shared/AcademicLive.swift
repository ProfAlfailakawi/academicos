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
    /// Which card this is: `deadline` (a student's, the default when absent) or `teach` (an instructor's assignment moment).
    var moment: String? = nil
    /// Counts only. A deadline: deliverables ready of all. An instructor's: submissions in of the class (`total` nil for a group
    /// assignment, where a class total would be untrue).
    var done: Int? = nil
    var total: Int? = nil
    /// Other moments waiting behind this card: the «و1 غيرها» chip.
    var waiting: Int = 0
    /// When the person's own hand-in happened, as the server's store recorded it. Present only on a «received» card whose record has a
    /// real time; never filled from the phone's clock. The one moment of «تم التسليم» is drawn only from this (see AcademicLiveBeauty).
    var receivedAt: Date? = nil

    init(due: Date, hasTime: Bool, others: Int, arabic: Bool, kind: String? = nil, received: Bool = false,
         moment: String? = nil, done: Int? = nil, total: Int? = nil, waiting: Int = 0, receivedAt: Date? = nil) {
        self.due = due; self.hasTime = hasTime; self.others = others; self.arabic = arabic
        self.kind = AcademicLiveKind.known(kind); self.received = received
        self.moment = AcademicLiveMoment.known(moment); self.done = done.map { max(0, $0) }; self.total = total.map { max(0, $0) }
        self.waiting = max(0, waiting)
        self.receivedAt = received ? receivedAt : nil
    }

    // A state pushed by an older server (none of the newer keys) must still decode: a card that fails to decode vanishes.
    // The newer keys are all optional or defaulted, so an old card also survives an app update.
    private enum CodingKeys: String, CodingKey { case due, hasTime, others, arabic, kind, received, moment, done, total, waiting, receivedAt }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        due = try c.decode(Date.self, forKey: .due)
        hasTime = (try? c.decodeIfPresent(Bool.self, forKey: .hasTime)) ?? false
        others = (try? c.decodeIfPresent(Int.self, forKey: .others)) ?? 0
        arabic = (try? c.decodeIfPresent(Bool.self, forKey: .arabic)) ?? true
        kind = AcademicLiveKind.known(try? c.decodeIfPresent(String.self, forKey: .kind))
        received = (try? c.decodeIfPresent(Bool.self, forKey: .received)) ?? false
        moment = AcademicLiveMoment.known(try? c.decodeIfPresent(String.self, forKey: .moment))
        done = (try? c.decodeIfPresent(Int.self, forKey: .done)).map { max(0, $0) }
        total = (try? c.decodeIfPresent(Int.self, forKey: .total)).map { max(0, $0) }
        waiting = max(0, (try? c.decodeIfPresent(Int.self, forKey: .waiting)) ?? 0)
        // Optional and tolerant: an older server omits it, a bad value is dropped, and only a received card may carry one.
        receivedAt = received ? (try? c.decodeIfPresent(Date.self, forKey: .receivedAt)) ?? nil : nil
    }

    /// The instructor's card.
    var isTeach: Bool { moment == AcademicLiveMoment.teach }
    /// The moment's key (the second it falls on, «t» first for an instructor's): what the server follows and the phone hides.
    var key: String { AcademicLiveMoment.key(due: due, teach: isTeach) }

    /// The share of the countdown window already spent, 0...1 (for the bar).
    func spent(now: Date = Date(), window: TimeInterval = AcademicLiveRules.window) -> Double {
        let left = due.timeIntervalSince(now)
        guard left > 0 else { return 1 }
        return min(max(1 - left / window, 0), 1)
    }
}

/// The two moments a card can be about. Anything else is dropped, so nothing but these two words can ride in that field.
enum AcademicLiveMoment {
    static let deadline = "deadline"
    static let teach = "teach"
    static func known(_ raw: String?) -> String? { raw == teach ? teach : (raw == deadline ? deadline : nil) }
    /// The key of a moment: seconds since 1970 of the second it falls on, «t» first for an instructor's.
    static func key(due: Date, teach: Bool) -> String { (teach ? "t" : "") + String(Int(due.timeIntervalSince1970.rounded(.down))) }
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
        if s.isTeach { return s.arabic ? "موعد تسليم طلابك" : "Your students' deadline" }
        return AcademicLiveKind.label(s.kind, arabic: s.arabic) ?? (s.arabic ? "موعد تسليم" : "Deadline")
    }
    static func ended(_ ar: Bool) -> String { ar ? "انتهى الموعد" : "Deadline passed" }
    static func outdated(_ ar: Bool) -> String { ar ? "آخر تحديث قديم" : "Update is old" }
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
    /// Counts, and only counts: «3 من 5 جاهزة» / «12 من 40 سلّموا». A group assignment (no class total) says how many came in.
    static func counts(_ s: AcademicLiveState) -> String? {
        guard let done = s.done else { return nil }
        if s.isTeach {
            guard let total = s.total, total > 0 else { return s.arabic ? submissions(done) : "\(done) submitted" }
            return s.arabic ? "\(done) من \(max(total, done)) سلّموا" : "\(done) of \(max(total, done)) in"
        }
        guard let total = s.total, total > 0 else { return nil }
        return s.arabic ? "\(min(done, total)) من \(total) جاهزة" : "\(min(done, total)) of \(total) ready"
    }
    /// «تسليم» with its Arabic number forms: 0 «لا تسليمات بعد», 1 «تسليم واحد», 2 «تسليمان», 3-10 «N تسليمات», 11+ «N تسليمًا».
    static func submissions(_ n: Int) -> String {
        switch n {
        case ...0: return "لا تسليمات بعد"
        case 1: return "تسليم واحد"
        case 2: return "تسليمان"
        case 3...10: return "\(n) تسليمات"
        default: return "\(n) تسليمًا"
        }
    }
    static func when(_ s: AcademicLiveState) -> String { s.arabic ? (s.hasTime ? "الموعد" : "نهاية اليوم") : (s.hasTime ? "Due at" : "End of day") }

    /// The whole card as one sentence for VoiceOver (time left as a duration, never a title).
    static func spoken(_ s: AcademicLiveState, now: Date = Date(), stale: Bool = false) -> String {
        if s.received { return title(s) }
        let ar = s.arabic
        var parts = [title(s)]
        if stale { parts.append(outdated(ar)) }
        else if now >= s.due { parts.append(ended(ar)) }
        else {
            let minutes = max(1, Int((s.due.timeIntervalSince(now) / 60).rounded(.up)))
            let h = minutes / 60, m = minutes % 60
            if ar { parts.append("متبقّي " + [h > 0 ? "\(h) ساعة" : nil, m > 0 ? "\(m) دقيقة" : nil].compactMap { $0 }.joined(separator: " و")) }
            else { parts.append("Time left " + [h > 0 ? "\(h) h" : nil, m > 0 ? "\(m) min" : nil].compactMap { $0 }.joined(separator: " ")) }
        }
        if !stale, let c = counts(s) { parts.append(c) }
        if !stale, s.others > 0 { parts.append(others(s.others, ar)) }
        if !stale, s.waiting > 0 { parts.append(ar ? "و\(s.waiting) غيرها" : "+\(s.waiting) more") }
        return parts.joined(separator: ar ? "، " : ". ")
    }
}

#if canImport(ActivityKit) && os(iOS)
@available(iOS 16.1, *)
struct AcademicLiveAttributes: ActivityAttributes {
    typealias ContentState = AcademicLiveState
    /// `teach` for an instructor's card; nil (absent in older cards and in a student's start) is the deadline card. Names the card's key.
    var kind: String? = nil
    init(kind: String? = nil) { self.kind = kind == AcademicLiveMoment.teach ? kind : nil }
}

/// «إخفاء» on the card runs in the app's process; the widget extension has no handler and does nothing.
enum AcademicLiveHideHook {
    nonisolated(unsafe) static var handler: (@Sendable () async -> Void)?
}
#endif
