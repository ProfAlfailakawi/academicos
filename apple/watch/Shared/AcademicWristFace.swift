import Foundation

// MARK: - What the wrist makes of the reading (watch app and watch widgets; the reading itself is AcademicWrist.swift)
//
// One hero: the next moment, counted by the system's own timer in its last day and in words («3 أيام») before that. The
// reading is trusted for twelve hours (the kit's counter rule); older, the wrist says when it was read and asks for the iPhone.
// Foundation only, so the unit tests run this very file.

extension AcademicWristDeadline {
    /// «3 من 5» when both counts are known and make sense; nil otherwise.
    var progress: WatchGroupProgress? {
        guard let done, let total, total > 0 else { return nil }
        return WatchGroupProgress(done: done, total: total)
    }
}

enum AcademicFace: Equatable {
    /// A student's next deadline, and how many more fall within the week.
    case deadline(AcademicWristDeadline, others: Int)
    /// An instructor's next assignment deadline, and how many more fall within the week.
    case teach(AcademicWristDeadline, others: Int)
    /// Nothing to count down to: the kit's states (waiting, signed out, stale, empty, finished).
    case state(WatchDay)
}

enum AcademicWrist {
    /// A reading older than this is too old to count from (the kit's `counterTrustFor`, twelve hours): a deadline may have been
    /// handed in, moved or deleted since.
    static let trustFor: TimeInterval = WatchKitFreshness.counterTrustFor
    /// «و2 غيرها هذا الأسبوع»: how far ahead the other moments are counted (the Lock Screen card's lookahead).
    static let lookahead: TimeInterval = 7 * 24 * 3600

    static func facts(of s: WatchSnapshot?) -> AcademicWristFacts {
        s.flatMap { AcademicWristFacts(term: $0.term) } ?? AcademicWristFacts()
    }

    static func isTrusted(_ s: WatchSnapshot, at now: Date) -> Bool {
        WatchKitFreshness.age(of: s.readAt, at: now) <= trustFor
    }

    /// Every moment of the person's role in the reading, in time order (past ones included).
    static func moments(of s: WatchSnapshot) -> [AcademicWristDeadline] {
        let teacher = facts(of: s).role == .teacher
        return s.items.compactMap(AcademicWristDeadline.init(item:))
            .filter { $0.isTeach == teacher }
            .sorted { $0.due < $1.due }
    }

    /// The moments still ahead at `now`.
    static func ahead(_ s: WatchSnapshot, at now: Date) -> [AcademicWristDeadline] {
        moments(of: s).filter { $0.due > now }
    }

    /// The one thing the face shows.
    static func face(_ s: WatchSnapshot?, at now: Date) -> AcademicFace {
        guard let s else { return .state(.waiting) }
        if s.status == .signedOut { return .state(.signedOut) }
        guard isTrusted(s, at: now) else { return .state(.stale(s.readAt)) }
        let list = ahead(s, at: now)
        guard let first = list.first else {
            return .state(moments(of: s).isEmpty ? .empty : .finished)
        }
        let others = list.dropFirst().filter { $0.due.timeIntervalSince(now) <= lookahead }.count
        return first.isTeach ? .teach(first, others: others) : .deadline(first, others: others)
    }

    /// The screen's list: the next three moments.
    static func nextThree(_ s: WatchSnapshot?, at now: Date) -> [AcademicWristDeadline] {
        guard let s, s.status == .signedIn, isTrusted(s, at: now) else { return [] }
        return Array(ahead(s, at: now).prefix(3))
    }

    /// The day of a student's defense: a «مناقشة» that falls later today.
    static func defenseToday(_ s: WatchSnapshot?, at now: Date) -> AcademicWristDeadline? {
        guard let s, s.status == .signedIn, isTrusted(s, at: now), facts(of: s).role == .student else { return nil }
        let cal = s.calendar
        return ahead(s, at: now).first { $0.kind == .defense && cal.isDate($0.due, inSameDayAs: now) }
    }

    /// A live count (the system's own timer) is drawn in the last day; further away the face says «3 أيام».
    static let liveCountWithin: TimeInterval = 24 * 3600

    static func showsLiveCount(_ d: AcademicWristDeadline, at now: Date) -> Bool {
        d.due > now && d.due.timeIntervalSince(now) <= liveCountWithin
    }

    /// When what the faces say changes: a day and an hour before each moment, the start of its day, the moment itself and the end
    /// of its linger, the moment the reading stops being trusted, and midnight.
    static func timelineDates(_ s: WatchSnapshot?, from now: Date, limit: Int = 60) -> [Date] {
        guard let s, s.status == .signedIn else { return [now] }
        var dates: Set<Date> = [s.nextDay(after: now), s.readAt.addingTimeInterval(trustFor)]
        let cal = s.calendar
        for d in moments(of: s) {
            dates.formUnion([d.due.addingTimeInterval(-liveCountWithin), d.due.addingTimeInterval(-3600), cal.startOfDay(for: d.due),
                             d.due, d.due.addingTimeInterval(AcademicWristBuilder.linger)])
        }
        return [now] + dates.filter { $0 > now }.sorted().prefix(max(limit - 1, 0))
    }

    /// How much the Smart Stack wants the card at `date`. A student: all day on the day of a defense, high in the last hour, then
    /// the last day. An instructor: their students' last seven hours (the Lock Screen card's window), lower in the last day.
    static func relevance(_ s: WatchSnapshot?, at date: Date) -> Float {
        switch face(s, at: date) {
        case .deadline(let d, _):
            if defenseToday(s, at: date) != nil { return 1 }
            let left = d.due.timeIntervalSince(date)
            if left <= 3600 { return 0.9 }
            if left <= liveCountWithin { return 0.6 }
            return left <= 3 * 24 * 3600 ? 0.2 : 0
        case .teach(let d, _):
            let left = d.due.timeIntervalSince(date)
            if left <= 7 * 3600 { return 0.6 }
            return left <= liveCountWithin ? 0.3 : 0
        case .state:
            return 0
        }
    }

    /// The spans the Smart Stack should consider: a defense's whole day, a student's last day before each deadline, an
    /// instructor's last seven hours. Only from a trusted reading.
    static func relevantSpans(_ s: WatchSnapshot?, from now: Date) -> [DateInterval] {
        guard let s, s.status == .signedIn, isTrusted(s, at: now) else { return [] }
        let cal = s.calendar
        return ahead(s, at: now).prefix(8).compactMap { d in
            let lead: Date
            switch d.kind {
            case .teach: lead = d.due.addingTimeInterval(-7 * 3600)
            case .defense: lead = min(cal.startOfDay(for: d.due), d.due.addingTimeInterval(-liveCountWithin))
            default: lead = d.due.addingTimeInterval(-liveCountWithin)
            }
            let start = max(lead, now)
            return start < d.due ? DateInterval(start: start, end: d.due) : nil
        }
    }
}
