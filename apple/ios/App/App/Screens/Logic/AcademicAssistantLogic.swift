import Foundation

// MARK: - أكاديمك's side of the assistant: its allow-list and its morning brief (pure Foundation, tested in apple/NativeTests)
//
// The actions below are the only things the assistant can do in this app. Each maps to something the app already does:
// the App Intents (ما يحتاجني، مواعيدي، مشاريعي، حلّل واجبًا، افتح قسمًا، إخفاء بطاقة الموعد), the page's own quick search,
// «تعليم الكل كمقروء» from the notifications screen (the page's allow-listed POST), and the brief's own switch and time.

enum AcademicAssistantCatalog {
    /// What decides the allow-list right now.
    struct Context: Equatable {
        /// The destinations the page published for this account (route ids).
        var destinations: [String]
        var canSearch: Bool
        /// The deadline card is on the Lock Screen now (iPhone only).
        var liveShowing: Bool
        var briefOn: Bool
        var unread: Int

        init(destinations: [String], canSearch: Bool = false, liveShowing: Bool = false, briefOn: Bool = false, unread: Int = 0) {
            self.destinations = destinations; self.canSearch = canSearch; self.liveShowing = liveShowing
            self.briefOn = briefOn; self.unread = unread
        }
    }

    // Ids (stable: tests and the README refer to them).
    static let brief = "brief", needs = "needs", deadlines = "deadlines", search = "search", projects = "projects",
               upload = "upload", markRead = "markRead", hideLive = "hideLive", briefTime = "briefTime",
               briefOn = "briefOn", briefOff = "briefOff", open = "open", help = "help"

    private static let briefNames: [String: Double] = [
        "ملخص الصباح": 1.5, "الملخص الصباحي": 1.5, "ملخص صباحي": 1.5, "الملخص اليومي": 1.5,
        "morning brief": 1.5, "daily brief": 1.5, "morning summary": 1.5,
    ]

    /// The allow-list, strongest-first on ties. Only what this account, this device and this moment allow is in it.
    static func actions(_ c: Context) -> [AssistantAction] {
        var out: [AssistantAction] = []
        let has = Set(c.destinations)

        out.append(AssistantAction(
            id: brief, kind: .answer, chipArabic: "ملخص اليوم", chipEnglish: "Today's brief", symbol: "sun.max",
            words: ["ملخص": 1.5, "ملخصي": 1.5, "اليوم": 0.7, "يومي": 0.6, "summary": 1.5, "brief": 1.2, "overview": 1.2, "today": 0.7],
            phrases: ["ملخص اليوم", "شنو عندي اليوم", "وش عندي اليوم", "ايش عندي اليوم", "شو عندي اليوم", "ماذا لدي اليوم",
                      "شلون يومي", "what do i have today", "what's on today", "what is on today", "my day", "today's brief", "brief me"],
            summary: "A short written summary of today: tasks due today, the next deadline, what needs attention.",
            suggested: true))

        out.append(AssistantAction(
            id: needs, kind: .answer, chipArabic: "ما الذي يحتاجني؟", chipEnglish: "What needs me?", symbol: "bell.badge",
            words: ["يحتاجني": 2.0, "يحتاج": 1.2, "تحتاج": 1.2, "انتباه": 1.2, "انتباهي": 1.2, "مطلوب": 1.2, "متاخر": 1.0,
                    "عاجل": 1.0, "ينتظرني": 1.2, "need": 1.5, "attention": 1.2, "pending": 1.2, "urgent": 1.0, "overdue": 1.0],
            phrases: ["ما الذي يحتاجني", "ما يحتاجني", "شنو يبي مني", "وش يبي مني", "وش المطلوب مني", "شنو المطلوب مني",
                      "ايش المطلوب مني", "what needs me", "what needs my attention", "what's pending", "anything urgent"],
            summary: "What needs the person now: decisions, risks, notices and deadlines that ask for action.",
            suggested: true))

        out.append(AssistantAction(
            id: deadlines, kind: .answer, chipArabic: "مواعيدي", chipEnglish: "My deadlines", symbol: "calendar",
            words: ["مواعيد": 1.6, "موعد": 1.5, "تسليم": 1.3, "ديدلاين": 1.6, "متى": 0.6, "باقي": 0.6, "واجب": 0.6, "واجبات": 0.6,
                    "تكليف": 0.6, "تكاليف": 0.6, "قادم": 0.4, "اسبوع": 0.4, "تقويم": 0.8, "مهمه": 1.0, "مهام": 1.0,
                    "deadline": 1.6, "due": 1.3, "upcoming": 1.0, "submission": 1.0, "calendar": 0.8, "when": 0.5, "week": 0.4,
                    "task": 1.0, "assignment": 0.6],
            phrases: ["متى التسليم", "متى موعد التسليم", "كم باقي على التسليم", "وش عندي هالاسبوع", "شنو عندي هالاسبوع",
                      "what's due", "what is due", "when is it due", "my deadlines"],
            summary: "The upcoming deadlines, nearest first.",
            suggested: true))

        if c.canSearch {
            out.append(AssistantAction(
                id: search, kind: .open, chipArabic: "بحث سريع", chipEnglish: "Quick search", symbol: "magnifyingglass",
                words: ["ابحث": 1.5, "بحث": 1.5, "دور": 1.0, "search": 1.5, "find": 1.2, "look up": 1.2],
                phrases: ["ابحث عن", "دور لي", "search for"],
                summary: "Opens the app's quick search."))
        }

        if has.contains(AcademicQuickOpen.projects) {
            out.append(AssistantAction(
                id: projects, kind: .answer, chipArabic: "مشاريعي", chipEnglish: "My projects", symbol: "folder",
                words: ["مشروع": 1.5, "مشاريع": 1.5, "مشاريعي": 1.5, "project": 1.5],
                phrases: [],
                summary: "The person's projects with their next step.",
                suggested: true))
        }

        if has.contains(AcademicQuickOpen.upload) {
            out.append(AssistantAction(
                id: upload, kind: .open, chipArabic: "حلّل واجبًا", chipEnglish: "Analyze an assignment", symbol: "plus.circle",
                words: ["حلل": 1.5, "تحليل": 1.2, "ارفع": 1.3, "رفع": 1.2, "واجب جديد": 1.5, "تكليف جديد": 1.5,
                        "upload": 1.5, "analyze": 1.5, "analyse": 1.5, "new assignment": 1.5],
                phrases: ["حلل واجب", "حلل واجبا", "ارفع واجب", "ارفع تكليف", "analyze an assignment", "upload an assignment"],
                summary: "Opens the page where a new assignment is added for analysis. Nothing is uploaded by itself."))
        }

        if has.contains(AcademicQuickOpen.notifications) {
            out.append(AssistantAction(
                id: markRead, kind: .change, chipArabic: "اجعل التنبيهات مقروءة", chipEnglish: "Mark all as read", symbol: "checkmark.circle",
                words: ["مقروء": 2.0, "قرات": 0.8, "شفتها": 0.8, "كل": 0.3, "تنبيه": 0.3, "تنبيهات": 0.3, "اشعار": 0.3, "اشعارات": 0.3,
                        "mark": 1.0, "read": 0.7, "seen": 0.8, "clear": 0.6, "all": 0.3, "notification": 0.3],
                phrases: ["اجعل التنبيهات مقروءه", "اجعل الكل مقروء", "خل التنبيهات مقروءه", "خل الكل مقروء", "علمها مقروءه",
                          "mark all as read", "mark all read", "mark everything as read", "mark notifications as read"],
                summary: "Marks every unread notification as read (asks the person to confirm first).",
                suggested: c.unread > 0))
        }

        if c.liveShowing {
            out.append(AssistantAction(
                id: hideLive, kind: .change, chipArabic: "أخفِ بطاقة الموعد", chipEnglish: "Hide the deadline card", symbol: "eye.slash",
                words: ["اخف": 1.0, "اخفي": 1.0, "اخفاء": 1.0, "شيل": 0.8, "بطاقه": 2.0, "شاشه القفل": 1.0,
                        "hide": 1.2, "dismiss": 1.0, "card": 1.5, "live": 0.8, "lock screen": 1.0],
                phrases: ["اخف بطاقه الموعد", "اخفي بطاقه الموعد", "hide the deadline card", "hide live activity"],
                summary: "Hides the deadline card from the Lock Screen until the next deadline (asks to confirm)."))
        }

        out.append(AssistantAction(
            id: briefTime, kind: .change, chipArabic: "وقت ملخص الصباح", chipEnglish: "Morning brief time", symbol: "clock",
            words: ["ساعه": 1.0, "وقت": 1.0, "غير": 0.5, "خل": 0.3, "اجعل": 0.3, "ملخص": 0.8, "صباح": 0.2,
                    "time": 1.0, "change": 0.5, "set": 0.5, "at": 0.3, "brief": 0.8, "summary": 0.6],
            phrases: [], params: [.time], requires: [.time],
            summary: "Sets the time of the daily morning brief (and turns it on). Needs a time."))

        var on = briefNames; on.merge(["شغل": 1.0, "فعل": 1.0, "تشغيل": 1.0, "ذكرني": 0.8, "يوميا": 0.6, "كل يوم": 0.6, "ملخص": 0.5,
                                       "turn on": 1.0, "enable": 1.0, "remind": 0.8, "every day": 0.6, "daily": 0.6]) { $1 }
        out.append(AssistantAction(
            id: briefOn, kind: .change, chipArabic: "شغّل ملخص الصباح", chipEnglish: "Turn on the morning brief", symbol: "sunrise",
            words: on,
            phrases: ["شغل الملخص", "فعل الملخص", "شغل ملخص الصباح", "فعل ملخص الصباح", "turn on the brief", "turn on morning brief",
                      "enable morning brief", "enable the brief"],
            params: [.time],
            summary: "Turns on the daily written morning brief as a notification (optionally at a time).",
            suggested: !c.briefOn))

        var off = briefNames; off.merge(["وقف": 1.0, "اوقف": 1.0, "طفي": 1.0, "سكر": 1.0, "الغي": 1.0, "عطل": 1.0, "بطل": 1.0, "ملخص": 0.5,
                                         "turn off": 1.0, "disable": 1.0, "stop": 1.0]) { $1 }
        out.append(AssistantAction(
            id: briefOff, kind: .change, chipArabic: "أوقف ملخص الصباح", chipEnglish: "Turn off the morning brief", symbol: "moon.zzz",
            words: off,
            phrases: ["اوقف الملخص", "وقف الملخص", "طفي الملخص", "turn off the brief", "disable the brief", "stop the brief"],
            summary: "Turns off the daily morning brief."))

        out.append(AssistantAction(
            id: open, kind: .open, chipArabic: "افتح قسمًا", chipEnglish: "Open a section", symbol: "arrow.up.forward.app",
            words: ["افتح": 1.0, "روح": 0.8, "ودني": 0.9, "وديني": 0.9, "خذني": 0.9, "انتقل": 0.9,
                    "open": 1.0, "go to": 0.9, "take me": 0.9, "navigate": 0.9, "switch to": 0.8],
            phrases: [], params: [.screen], requires: [.screen],
            summary: "Opens one of the person's screens (needs the screen)."))

        out.append(AssistantAction(
            id: help, kind: .answer, chipArabic: "ماذا أطلب؟", chipEnglish: "What can I ask?", symbol: "questionmark.circle",
            words: ["مساعده": 1.0, "ساعدني": 1.0, "اوامر": 1.0, "امثله": 1.0, "تسوي": 0.8, "help": 1.5, "commands": 1.0, "examples": 1.0],
            phrases: ["ماذا تستطيع", "ماذا تستطيع ان تفعل", "وش تقدر تسوي", "شنو تقدر تسوي", "ايش تقدر تسوي", "what can you do", "what can i ask"],
            summary: "Lists what the assistant can do.",
            suggested: true))
        return out
    }
}

// MARK: - The morning brief (written, short; Latin digits; no project title in a notification)

/// One upcoming deadline's moment, without its title: what the notifications are built from.
struct AcademicBriefDue: Codable, Equatable {
    var due: Date
    var hasTime: Bool
}

/// The last known numbers for the brief, kept on this device for the next mornings (no titles, no text of the person's).
struct AcademicBriefFacts: Codable, Equatable {
    var account: String
    var updatedAt: Date
    var attention: Int
    var dues: [AcademicBriefDue]
}

enum AcademicBrief {
    static let key = "academicos.brief.facts"
    private static func n(_ v: Int) -> String { String(v) }

    /// From the same merged notices the widget and the Live Activity read.
    static func facts(feed: APNoticeFeed, account: String, english: Bool, now: Date = Date(), calendar: Calendar = .current) -> AcademicBriefFacts {
        let counts = APNotices.counts(APNotices.merge(feed, english: english, now: now))
        let start = calendar.startOfDay(for: now)
        let dues = feed.upcoming.prefix(120).compactMap { AcademicLiveBuild.moment($0.date, calendar: calendar) }
            .filter { $0.due >= start }
            .sorted { $0.due < $1.due }
            .prefix(60)
            .map { AcademicBriefDue(due: $0.due, hasTime: $0.hasTime) }
        return AcademicBriefFacts(account: account, updatedAt: now, attention: counts.attention, dues: Array(dues))
    }

    static func greeting(hour: Int, english: Bool) -> String {
        if english { return hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening" }
        return hour < 12 ? "صباح الخير" : "مساء الخير"
    }

    static func dueToday(_ count: Int, english: Bool) -> String {
        if english { return count == 1 ? "You have 1 task due today" : "You have \(n(count)) tasks due today" }
        switch count {
        case 1: return "عندك مهمة واحدة مستحقة اليوم"
        case 2: return "عندك مهمتان مستحقتان اليوم"
        case 3...10: return "عندك \(n(count)) مهام مستحقة اليوم"
        default: return "عندك \(n(count)) مهمة مستحقة اليوم"
        }
    }

    static func nothingToday(nextInDays days: Int?, english: Bool) -> String {
        guard let days else { return english ? "Nothing is due today and no deadlines are coming up" : "لا مهام مستحقة اليوم ولا مواعيد قادمة" }
        if english { return days <= 1 ? "Nothing is due today; the next deadline is tomorrow" : "Nothing is due today; the next deadline is in \(n(days)) days" }
        switch days {
        case ...1: return "لا مهام مستحقة اليوم، وأقرب موعد غدًا"
        case 2: return "لا مهام مستحقة اليوم، وأقرب موعد بعد يومين"
        case 3...10: return "لا مهام مستحقة اليوم، وأقرب موعد بعد \(n(days)) أيام"
        default: return "لا مهام مستحقة اليوم، وأقرب موعد بعد \(n(days)) يومًا"
        }
    }

    /// The brief for `moment` (the time it is read or delivered): the greeting, today's tasks (and the earliest one's time),
    /// or the nearest deadline, then what needs attention when those numbers are fresh for that moment.
    static func compose(_ facts: AcademicBriefFacts, at moment: Date, english: Bool, withAttention: Bool, calendar: Calendar = .current) -> String {
        let dues = facts.dues.filter { $0.due > moment }.sorted { $0.due < $1.due }
        let today = dues.filter { calendar.isDate($0.due, inSameDayAs: moment) }
        var first: String
        if !today.isEmpty {
            first = dueToday(today.count, english: english)
            if let timed = today.first(where: \.hasTime) {
                let c = calendar.dateComponents([.hour, .minute], from: timed.due)
                let clock = AssistantText.clock(hour: c.hour ?? 0, minute: c.minute ?? 0, english: english)
                first += english ? ", the first at \(clock)" : "، أقربها الساعة \(clock)"
            }
        } else {
            let days = dues.first.flatMap {
                calendar.dateComponents([.day], from: calendar.startOfDay(for: moment), to: calendar.startOfDay(for: $0.due)).day
            }
            first = nothingToday(nextInDays: days, english: english)
        }
        var text = greeting(hour: calendar.component(.hour, from: moment), english: english) + " — " + first + "."
        if withAttention, facts.attention > 0 { text += " " + AcademicBriefingBuild.attention(facts.attention, english: english) + "." }
        return text
    }

    /// Numbers older than this are not stated as today's: deadlines may have been added, moved or handed in since.
    static let freshFor: TimeInterval = 36 * 3600

    /// The notification's text for the brief due at `fire`. Counts are said only while the kept numbers are fresh for that
    /// morning; otherwise a hedged line that sends the person to the app, never stale numbers. What needs attention changes
    /// by the hour, so it is said only for the very next brief.
    static func notification(_ facts: AcademicBriefFacts, at fire: Date, first: Bool, english: Bool, calendar: Calendar = .current) -> String {
        guard fire.timeIntervalSince(facts.updatedAt) <= freshFor else { return stale(at: fire, english: english, calendar: calendar) }
        return compose(facts, at: fire, english: english, withAttention: first, calendar: calendar)
    }

    static func stale(at fire: Date, english: Bool, calendar: Calendar = .current) -> String {
        greeting(hour: calendar.component(.hour, from: fire), english: english) + " — "
            + (english ? "Open AcademicOS to see what is due today." : "افتح أكاديمك لترى ما يستحق اليوم.")
    }

    static func title(english: Bool) -> String { english ? "Today's brief" : "ملخص اليوم" }

    // MARK: Kept on this device

    static func save(_ facts: AcademicBriefFacts, in defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(facts), forKey: key)
    }

    /// The facts kept for this account only (another account's are never used).
    static func load(account: String?, from defaults: UserDefaults = .standard) -> AcademicBriefFacts? {
        guard let account, let data = defaults.data(forKey: key),
              let facts = try? JSONDecoder().decode(AcademicBriefFacts.self, from: data), facts.account == account else { return nil }
        return facts
    }

    static func clear(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}
