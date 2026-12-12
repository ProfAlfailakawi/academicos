import Foundation

// MARK: - What leaves the app's own screens: the widget's reading, Spotlight entries, Handoff and notification buttons
//
// Pure Foundation (the unit tests in apple/NativeTests run this very file). Built from the notices the person's own
// screen already merged. The widget carries counts and a number of days: no project title, no grade, no message text.

enum AcademicBriefingBuild {
    private static func n(_ v: Int) -> String { String(v) }   // Latin digits whatever the language

    static func attention(_ count: Int, english: Bool) -> String {
        if english { return count == 0 ? "Nothing needs you now" : count == 1 ? "1 item needs your attention" : "\(n(count)) items need your attention" }
        switch count {
        case 0: return "لا شيء يحتاج انتباهك الآن"
        case 1: return "عنصر واحد يحتاج انتباهك"
        case 2: return "عنصران يحتاجان انتباهك"
        case 3...10: return "\(n(count)) عناصر تحتاج انتباهك"
        default: return "\(n(count)) عنصرًا يحتاج انتباهك"
        }
    }

    static func nextDeadline(daysLeft days: Int?, english: Bool) -> String {
        guard let days else { return english ? "No deadline ahead" : "لا مواعيد قادمة" }
        if days <= 0 { return english ? "A deadline is today or overdue" : "موعد اليوم أو متأخر" }
        if english { return days == 1 ? "Next deadline: tomorrow" : "Next deadline in \(n(days)) days" }
        switch days {
        case 1: return "أقرب موعد: غدًا"
        case 2: return "أقرب موعد بعد يومين"
        case 3...10: return "أقرب موعد بعد \(n(days)) أيام"
        default: return "أقرب موعد بعد \(n(days)) يومًا"
        }
    }

    /// The reading for the widget from the merged notices, or nil when there is no signed-in person to speak for.
    static func make(feed: APNoticeFeed, account: String?, role: String?, english: Bool, now: Date = Date()) -> AcademicBriefing? {
        guard let account, !account.isEmpty else { return nil }
        let counts = APNotices.counts(APNotices.merge(feed, english: english, now: now))
        let days = feed.upcoming.compactMap { APDate.parse($0.date) }.map { APDate.daysLeft(to: $0, now: now) }.filter { $0 >= 0 }.min()
        return AcademicBriefing(account: account, role: role ?? "", updatedAt: now,
                                headline: attention(counts.attention, english: english), detail: nextDeadline(daysLeft: days, english: english),
                                primary: counts.attention, primaryLabel: english ? "Need you" : "تحتاجك",
                                secondary: counts.unread, secondaryLabel: english ? "Unread" : "غير مقروء",
                                destination: "/app/notifications", arabic: !english)
    }
}

// MARK: Live Activity (the next deadline, in its last hours)
//
// Only a real moment from the deadlines the person's own screen already holds. No title travels to the Lock Screen.

enum AcademicLiveBuild {
    /// A stated time carries its zone (`Z` or `+03:00`); anything else is a date, whatever follows it.
    private static func hasZone(_ s: String) -> Bool {
        guard s.count > 10 else { return false }
        if s.hasSuffix("Z") || s.hasSuffix("z") { return true }
        let tail = s.suffix(6)
        return tail.range(of: #"^[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil
            || s.suffix(5).range(of: #"^[+-]\d{4}$"#, options: .regularExpression) != nil
    }

    /// When a deadline falls: a time with a zone as it is, a date alone (or a time with no zone, which the server also reads as
    /// a date) as the end of that day in the person's calendar. The server's `liveMoment` does the same and a contract test
    /// pins them together.
    static func moment(_ raw: String, calendar: Calendar = .current) -> (due: Date, hasTime: Bool)? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard s.count >= 10 else { return nil }
        if hasZone(s), let d = APDate.parse(s) { return (d, true) }
        let p = s.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let day = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              calendar.component(.day, from: day) == p[2], calendar.component(.month, from: day) == p[1],
              let end = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
        return (end.addingTimeInterval(-1), false)
    }

    /// Which entries speak for a deadline: a project's final date, and the milestones of a project not yet handed in.
    private static func entries(_ upcoming: [APUpcoming], calendar: Calendar) -> [(due: Date, hasTime: Bool, kind: String?, received: Bool, done: Int?, total: Int?)] {
        let handedIn = Set(upcoming.filter { $0.received }.compactMap { $0.projectId })
        return upcoming.prefix(60).compactMap { u -> (due: Date, hasTime: Bool, kind: String?, received: Bool, done: Int?, total: Int?)? in
            guard !(u.type == "milestone" && u.projectId.map(handedIn.contains) == true), let m = moment(u.date, calendar: calendar) else { return nil }
            return (m.due, m.hasTime, u.type == "milestone" ? nil : u.kind, u.received, u.type == "milestone" ? nil : u.done, u.type == "milestone" ? nil : u.total)
        }
    }

    /// The student's moment to show now, or nil when no deadline falls inside the window. `others`: further deadlines this week.
    static func state(upcoming: [APUpcoming], english: Bool, now: Date = Date(), calendar: Calendar = .current) -> AcademicLiveState? {
        let all = entries(upcoming, calendar: calendar).filter { !$0.received && $0.due > now }.sorted { $0.due < $1.due }
        guard let first = all.first, first.due.timeIntervalSince(now) <= AcademicLiveRules.window else { return nil }
        let others = all.dropFirst().filter { $0.due.timeIntervalSince(now) <= AcademicLiveRules.lookahead }.count
        return AcademicLiveState(due: first.due, hasTime: first.hasTime, others: others, arabic: !english, kind: first.kind,
                                 moment: AcademicLiveMoment.deadline, done: first.done, total: first.total)
    }

    /// The instructor's moment to show now: the nearest assignment of the person's own courses inside the window. The class total is
    /// said only for an individual assignment (a group submits once per group), and never reads smaller than what came in. The server
    /// sends counts for the few nearest only; the others are a date alone.
    static func teachState(teaching: [APTeaching], english: Bool, now: Date = Date(), calendar: Calendar = .current) -> AcademicLiveState? {
        let rows = teaching.prefix(40).compactMap { t -> (due: Date, hasTime: Bool, row: APTeaching)? in
            guard let m = moment(t.deadline, calendar: calendar), m.due > now else { return nil }
            return (m.due, m.hasTime, t)
        }.sorted { $0.due < $1.due }
        guard let first = rows.first, first.due.timeIntervalSince(now) <= AcademicLiveRules.window else { return nil }
        let others = rows.dropFirst().filter { $0.due.timeIntervalSince(now) <= AcademicLiveRules.lookahead }.count
        let done = first.row.delivered
        let total: Int? = first.row.groupMode == "individual" ? first.row.enrolled.map { max($0, done ?? 0) } : nil
        return AcademicLiveState(due: first.due, hasTime: first.hasTime, others: others, arabic: !english,
                                 moment: AcademicLiveMoment.teach, done: done, total: total)
    }

    /// Every moment the screen holds that could be the card (at most one per kind), for the priority engine.
    static func states(upcoming: [APUpcoming], teaching: [APTeaching], english: Bool, now: Date = Date(), calendar: Calendar = .current) -> [AcademicLiveState] {
        [state(upcoming: upcoming, english: english, now: now, calendar: calendar),
         teachState(teaching: teaching, english: english, now: now, calendar: calendar)].compactMap { $0 }
    }

    /// The deadlines the person has handed in that are still ahead: a card following one of them says «received» and goes.
    static func received(upcoming: [APUpcoming], english: Bool, now: Date = Date(), calendar: Calendar = .current) -> [AcademicLiveState] {
        entries(upcoming, calendar: calendar).filter { $0.received && $0.due > now }
            .map { AcademicLiveState(due: $0.due, hasTime: $0.hasTime, others: 0, arabic: !english, kind: $0.kind, received: true) }
    }
}

// MARK: Spotlight (the person's projects, deadlines and tasks, findable from the system search)
//
// Owner's decision (Dec 10 2026, «بحث واحد عبر التطبيقات»): Spotlight shows the person's own projects, deadlines and open
// tasks by their titles, each opening its page. What stays out: risk messages, grades, notification text, people's names.
// On iPhone and iPad the entries live in the app's own index, readable only while the device is unlocked; every entry
// expires after 14 days, the list is replaced whenever the data changes, and signing out or switching account removes it
// all (AcademicCompanion.forget). Dates are read as the Live Activity reads them (a date alone = the end of that day).
// Pure Foundation: apple/NativeTests runs this very file.

struct AcademicSpotItem: Equatable {
    var uid: String
    var title: String
    var detail: String
    var keywords: [String]
    /// When the deadline or task falls (shown by Spotlight as the item's due date), if it has one.
    var due: Date? = nil
}

/// Where a Spotlight result leads: a section the page published, then (for a project or a task) that project's own page.
struct AcademicSpotTarget: Equatable {
    var destination: String
    var page: String? = nil
}

enum AcademicSpot {
    static let prefix = "academicos:"
    static let maxProjects = 40, maxTasks = 60, maxDeadlines = 30

    /// «اليوم», «غدًا», «بعد 3 أيام» (Latin digits), or nil for a moment already past.
    static func when(_ date: Date, now: Date, english: Bool, calendar: Calendar = .current) -> String? {
        guard date > now else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        if english { return days == 0 ? "today" : days == 1 ? "tomorrow" : "in \(days) days" }
        switch days {
        case 0: return "اليوم"
        case 1: return "غدًا"
        case 2: return "بعد يومين"
        case 3...10: return "بعد \(days) أيام"
        default: return "بعد \(days) يومًا"
        }
    }

    private static func isOpen(_ task: APTask) -> Bool {
        !["done", "completed", "complete", "closed"].contains(task.status.lowercased())
    }

    static func items(from feed: APNoticeFeed, projects: [APProject] = [], english: Bool, now: Date = Date(), calendar: Calendar = .current) -> [AcademicSpotItem] {
        let brand = english ? "AcademicOS" : "أكاديمك"
        var out: [AcademicSpotItem] = []

        // Projects: active ones first, by their own order.
        let ordered = projects.filter { !$0.isCompleted } + projects.filter(\.isCompleted)
        for p in ordered.prefix(maxProjects) where AcademicIDs.isSafe(p.id) {
            let title = p.title.trimmingCharacters(in: .whitespacesAndNewlines)
            var parts = [english ? "Project" : "مشروع"]
            if !p.course.isEmpty { parts.append(p.course) }
            let final = p.finalDeadline.flatMap { AcademicLiveBuild.moment($0, calendar: calendar)?.due }
            if p.isCompleted { parts.append(english ? "completed" : "مكتمل") }
            else if let d = final, let w = when(d, now: now, english: english, calendar: calendar) {
                parts.append((english ? "due " : "التسليم ") + w)
            }
            out.append(AcademicSpotItem(uid: prefix + "project:" + p.id, title: title.isEmpty ? parts[0] : title,
                                        detail: parts.joined(separator: " · "),
                                        keywords: [brand, english ? "project" : "مشروع", p.course].filter { !$0.isEmpty },
                                        due: p.isCompleted ? nil : final))
        }

        // Deadlines still ahead, nearest first.
        let ahead = feed.upcoming.prefix(120).compactMap { u -> (APUpcoming, Date)? in
            guard AcademicIDs.isSafe(u.id), let m = AcademicLiveBuild.moment(u.date, calendar: calendar), m.due > now else { return nil }
            return (u, m.due)
        }.sorted { $0.1 < $1.1 }
        for (u, d) in ahead.prefix(maxDeadlines) {
            let project = u.projectId.flatMap { AcademicIDs.isSafe($0) ? $0 : nil }
            let label = english ? "Deadline" : "موعد تسليم"
            let title = u.title.trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(AcademicSpotItem(uid: prefix + "due:" + u.id + (project.map { ":" + $0 } ?? ""),
                                        title: title.isEmpty ? label : title,
                                        detail: [label, when(d, now: now, english: english, calendar: calendar)].compactMap { $0 }.joined(separator: " · "),
                                        keywords: [brand, english ? "deadline" : "موعد", english ? "due" : "تسليم"],
                                        due: d))
        }

        // Open tasks of active projects.
        var tasks = 0
        for p in ordered where !p.isCompleted && AcademicIDs.isSafe(p.id) {
            for t in p.tasks where tasks < maxTasks && isOpen(t) && AcademicIDs.isSafe(t.id) {
                let title = t.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }
                let due = t.dueDate.flatMap { AcademicLiveBuild.moment($0, calendar: calendar)?.due }
                var parts = [english ? "Task" : "مهمة"]
                if !p.title.isEmpty { parts[0] += english ? " in \(p.title)" : " في \(p.title)" }
                if let due, let w = when(due, now: now, english: english, calendar: calendar) { parts.append(w) }
                out.append(AcademicSpotItem(uid: prefix + "task:" + p.id + ":" + t.id, title: title,
                                            detail: parts.joined(separator: " · "),
                                            keywords: [brand, english ? "task" : "مهمة"], due: due))
                tasks += 1
            }
        }
        return out
    }

    /// Where a Spotlight result leads. Only this file's own uids, and only ids made of safe characters.
    static func target(forUID uid: String) -> AcademicSpotTarget? {
        guard uid.hasPrefix(prefix) else { return nil }
        let rest = String(uid.dropFirst(prefix.count))
        let parts = rest.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let kind = parts.first else { return nil }
        let ids = Array(parts.dropFirst())
        guard ids.allSatisfy(AcademicIDs.isSafe) else { return nil }
        switch (kind, ids.count) {
        // What an older build indexed: two generic entries, and before that one per deadline or risk.
        case ("deadline", 0), ("deadline", 1): return AcademicSpotTarget(destination: "/app/calendar")
        case ("risk", 0), ("risk", 1): return AcademicSpotTarget(destination: "/app/projects")
        case ("project", 1): return AcademicSpotTarget(destination: "/app/projects", page: AcademicIDs.projectPath(ids[0]))
        case ("task", 2): return AcademicSpotTarget(destination: "/app/projects", page: AcademicIDs.projectPath(ids[0]))
        case ("due", 1): return AcademicSpotTarget(destination: "/app/calendar")
        case ("due", 2): return AcademicSpotTarget(destination: "/app/calendar", page: AcademicIDs.projectPath(ids[1]))
        default: return nil
        }
    }
}

// MARK: Handoff (the section only)

enum AcademicHandoff {
    static let activityType = "com.dralfailakawi.academicos.section"
    /// The page's own address for a destination (its route): what another device's browser opens. Same-origin routes only.
    static func webURL(for id: String, base: URL) -> URL? {
        let path = APPageData.normalize(id)
        guard path.hasPrefix("/app"), let safe = APNotices.safeTarget(path), !safe.contains("?"), !safe.contains("#") else { return nil }
        return URL(string: base.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + safe)
    }
}

// MARK: Universal links (https://academicos-edu.web.app/... opened in the app)

/// The paths the site's apple-app-site-association hands to the app (hosting/apple-app-site-association).
/// The two lists must agree: a path the app is given but does not take would open the home page instead.
enum AcademicWebLink {
    /// The page the web view should load for a tapped link, or nil: another host, another scheme, or a path the app does not take.
    static func target(for url: URL, base: URL) -> URL? {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), host == base.host?.lowercased(),
              url.port == base.port, url.user == nil, url.password == nil else { return nil }
        let path = url.path
        guard !path.contains(".."), !path.contains("//"), !path.contains("\\") else { return nil }
        let taken = path == "/app" || path.hasPrefix("/app/") || (path.hasPrefix("/share/") && path.count > "/share/".count)
            || path == "/verify-evidence"
        return taken ? url : nil
    }
}

// MARK: Notification buttons (every one opens the app)

struct AcademicNotifyAction: Equatable { var id: String; var title: String }
struct AcademicNotifyCategory: Equatable { var id: String; var actions: [AcademicNotifyAction] }

enum AcademicNotify {
    /// The category the server names in `aps.category` for every notification it pushes.
    static let notice = "ACADEMIC_NOTICE"
    static func categories(arabic: Bool) -> [AcademicNotifyCategory] {
        [AcademicNotifyCategory(id: notice, actions: [
            AcademicNotifyAction(id: "open", title: arabic ? "فتح" : "Open"),
            AcademicNotifyAction(id: "all", title: arabic ? "كل الإشعارات" : "All notifications"),
        ])]
    }
}
