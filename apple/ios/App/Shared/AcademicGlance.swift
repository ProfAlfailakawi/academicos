import Foundation

// MARK: - What the Home Screen widgets show
//
// The server's answer (src/server/academic-widget.ts) has this shape, and the open app writes the same from its own lists
// (AcademicGlanceBuild). Opaque project ids, the kind of submission, «received» and recorded moments. Never a title, a course,
// a person's name, a grade or a price. Foundation only, so the unit tests run it.

struct AcademicStation: Codable, Equatable, Hashable, Sendable {
    /// Seconds since 1970.
    var at: Int
    /// A stated time of day (otherwise the moment is the end of that day).
    var time: Bool
    /// The project's final deadline; the others are its recorded stages.
    var final: Bool
    var date: Date { Date(timeIntervalSince1970: Double(at)) }
}

struct AcademicGlanceProject: Codable, Equatable, Hashable, Sendable {
    var id: String
    /// "assignment" | "project" | "defense"
    var kind: String? = nil
    var received: Bool
    var stations: [AcademicStation]
}

/// The nearest thing still ahead.
struct AcademicNextMoment: Equatable, Sendable {
    var station: AcademicStation
    var kind: String?
    var teach: Bool
}

struct AcademicGlance: Codable, Equatable, Sendable {
    var english: Bool
    /// "student" | "teacher"
    var role: String
    var projects: [AcademicGlanceProject]
    var teach: [AcademicStation]

    static let limits = GlanceLimits(oldMinutes: 12 * 60, expiredMinutes: 48 * 60)
    static let automatic = "auto"
    var teacher: Bool { role == "teacher" }

    func upcoming(after now: Date) -> [AcademicNextMoment] {
        let own = projects.filter { !$0.received }.flatMap { p in
            p.stations.filter { $0.date > now }.map { AcademicNextMoment(station: $0, kind: p.kind, teach: false) }
        }
        let others = teach.filter { $0.date > now }.map { AcademicNextMoment(station: $0, kind: nil, teach: true) }
        return (own + others).sorted { $0.station.at < $1.station.at }
    }

    /// The chosen project. No choice, or one that is gone, falls back to the one with the nearest moment (`missing` says why).
    func project(_ chosen: String?, now: Date) -> (project: AcademicGlanceProject?, missing: Bool) {
        let soonest = projects.compactMap { p -> (AcademicGlanceProject, Int)? in
            p.received ? nil : p.stations.first { $0.date > now }.map { (p, $0.at) }
        }.min { $0.1 < $1.1 }?.0 ?? projects.first
        guard let chosen, chosen != Self.automatic else { return (soonest, false) }
        if let found = projects.first(where: { $0.id == chosen }) { return (found, false) }
        return (soonest, true)
    }
}

enum AcademicGlanceState: Equatable {
    case signedOut
    /// No moments are known (before the first open after an update, or a role without them): the app's own counts.
    case briefing(AcademicBriefing, age: GlanceAge)
    case reading(AcademicGlance, age: GlanceAge, checkedAt: Date)

    static func of(saved: GlanceSaved<AcademicGlance>?, briefing: AcademicBriefing?, now: Date) -> AcademicGlanceState {
        if let saved { return .reading(saved.reading, age: AcademicGlance.limits.age(of: saved.checkedAt, at: now), checkedAt: saved.checkedAt) }
        guard let b = briefing, !b.account.isEmpty else { return .signedOut }
        return .briefing(b, age: AcademicGlance.limits.age(of: b.updatedAt, at: now))
    }
    var english: Bool {
        switch self {
        case .signedOut: return Locale.preferredLanguages.first?.hasPrefix("ar") != true
        case .briefing(let b, _): return !b.arabic
        case .reading(let g, _, _): return g.english
        }
    }
    var age: GlanceAge {
        switch self {
        case .signedOut: return .fresh
        case .briefing(_, let a), .reading(_, let a, _): return a
        }
    }
    var checkedAt: Date? {
        switch self {
        case .signedOut: return nil
        case .briefing(let b, _): return b.updatedAt
        case .reading(_, _, let at): return at
        }
    }
    /// The reading while its moments may still be shown.
    var shown: AcademicGlance? { if case .reading(let g, let age, _) = self, age != .expired { return g }; return nil }
}

enum AcademicGlanceWords {
    static func say(_ ar: String, _ en: String, _ english: Bool) -> String { english ? en : ar }

    static func days(to date: Date, from now: Date, calendar: Calendar = .current) -> Int {
        max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0)
    }

    /// «اليوم», «غدًا», «بعد 3 أيام». Latin digits.
    static func when(_ date: Date, now: Date, english: Bool, calendar: Calendar = .current) -> String {
        let n = days(to: date, from: now, calendar: calendar)
        if english { return n == 0 ? "Today" : n == 1 ? "Tomorrow" : "In \(n) days" }
        switch n {
        case 0: return "اليوم"
        case 1: return "غدًا"
        case 2: return "بعد يومين"
        case 3...10: return "بعد \(n) أيام"
        default: return "بعد \(n) يومًا"
        }
    }

    /// The word under the number in the seal.
    static func unit(_ n: Int, english: Bool) -> String {
        if n == 0 { return say("اليوم", "today", english) }
        if english { return n == 1 ? "day" : "days" }
        return n == 1 ? "يوم" : n == 2 ? "يومان" : n <= 10 ? "أيام" : "يومًا"
    }

    /// «24/12» or «24/12 · 14:00»: a fixed moment, so a widget drawn once never goes wrong with time.
    static func date(_ s: AcademicStation, zone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone
        f.dateFormat = s.time ? "d/M · H:mm" : "d/M"
        return f.string(from: s.date)
    }

    static func kind(_ m: AcademicNextMoment, english: Bool) -> String {
        if m.teach { return say("تسليم طلابك", "Your students' deadline", english) }
        guard m.station.final else { return say("مرحلة في المشروع", "Project stage", english) }
        switch m.kind {
        case "assignment": return say("تسليم واجب", "Assignment due", english)
        case "project": return say("تسليم مشروع", "Project due", english)
        case "defense": return say("مناقشة", "Defense", english)
        default: return say("التسليم النهائي", "Final deadline", english)
        }
    }

    /// The name of a project in the widget's choice list: its kind and its date, never its title.
    static func choice(_ p: AcademicGlanceProject, index: Int, english: Bool) -> String {
        let word: String
        switch p.kind {
        case "assignment": word = say("واجب", "Assignment", english)
        case "defense": word = say("مناقشة", "Defense", english)
        default: word = say("مشروع", "Project", english)
        }
        let due = p.stations.last { $0.final } ?? p.stations.last
        return "\(word) \(index + 1)" + (due.map { " · " + date($0) } ?? "")
    }

    /// Where the path stands, in words (shape and words carry it, not colour).
    static func path(_ p: AcademicGlanceProject, now: Date, english: Bool) -> String {
        if p.received { return say("تم استلام تسليمك", "Your submission is in", english) }
        let passed = p.stations.filter { $0.date <= now }.count, left = p.stations.count - passed
        if left == 0 { return say("مضى الموعد النهائي", "The final date has passed", english) }
        if english { return "\(passed) passed · \(left) ahead" }
        return "مضى \(passed) · بقي \(left)"
    }

    static func stale(_ at: Date, now: Date, english: Bool, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone
        f.dateFormat = calendar.isDate(at, inSameDayAs: now) ? "H:mm" : "d/M · H:mm"
        return say("آخر تحديث ", "Updated ", english) + f.string(from: at)
    }

    static func nothing(_ g: AcademicGlance) -> String {
        g.teacher ? say("لا مواعيد لطلابك خلال 7 أيام", "No student deadlines in 7 days", g.english)
                  : say("لا مواعيد قادمة", "No deadlines ahead", g.english)
    }
}
