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

// MARK: Spotlight (the person's own deadlines and project risks: titles stay on the device)

struct AcademicSpotItem: Equatable {
    var uid: String
    var title: String
    var detail: String
    var keywords: [String]
}

struct AcademicSpotTarget: Equatable {
    var destination: String
}

enum AcademicSpot {
    static let prefix = "academicos:"

    static func items(from feed: APNoticeFeed, english: Bool, now: Date = Date()) -> [AcademicSpotItem] {
        var out: [AcademicSpotItem] = []
        for u in feed.upcoming.prefix(15) {
            guard let date = APDate.parse(u.date), !u.title.isEmpty, AcademicIDs.isSafe(u.id) else { continue }
            let days = APDate.daysLeft(to: date, now: now)
            out.append(AcademicSpotItem(uid: prefix + "deadline:" + u.id, title: (english ? "AcademicOS — " : "أكاديمك — ") + u.title,
                                        detail: AcademicBriefingBuild.nextDeadline(daysLeft: days, english: english),
                                        keywords: [u.title, "أكاديمك", "AcademicOS"]))
        }
        for r in feed.risks.prefix(15) {
            guard AcademicIDs.isSafe(r.projectId), !r.projectTitle.isEmpty else { continue }
            out.append(AcademicSpotItem(uid: prefix + "risk:" + r.projectId, title: (english ? "AcademicOS — " : "أكاديمك — ") + r.projectTitle,
                                        detail: r.message, keywords: [r.projectTitle, "أكاديمك", "AcademicOS"]))
        }
        return out
    }

    /// Where a Spotlight result leads: the calendar for a deadline, the projects for a risk. Only this file's own uids.
    static func target(forUID uid: String) -> AcademicSpotTarget? {
        guard uid.hasPrefix(prefix) else { return nil }
        let rest = uid.dropFirst(prefix.count)
        if rest.hasPrefix("deadline:"), AcademicIDs.isSafe(String(rest.dropFirst("deadline:".count))) { return AcademicSpotTarget(destination: "/app/calendar") }
        if rest.hasPrefix("risk:"), AcademicIDs.isSafe(String(rest.dropFirst("risk:".count))) { return AcademicSpotTarget(destination: "/app/projects") }
        return nil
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
