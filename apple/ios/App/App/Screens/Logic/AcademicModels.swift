import Foundation

// MARK: - What the native screens read and decide, with no UI in it (unit-tested: apple/NativeTests)
//
// The page owns the session; these types only describe what the server answers and how the
// screens read it. Decoding is lenient on purpose: a missing or oddly typed field must never
// blank a whole list, and a number may arrive as 40, 40.0 or "40".

// MARK: Language and text

enum APLang {
    /// The native screens speak Arabic and English (the kit's `english` flag follows the page). Other page
    /// languages keep the web screens, so no person ever sees half a screen in another language.
    static func supports(_ locale: String) -> Bool {
        let l = locale.lowercased()
        return l == "ar" || l.hasPrefix("ar-") || l == "en" || l.hasPrefix("en-")
    }
    static func isEnglish(_ locale: String) -> Bool { locale.lowercased().hasPrefix("en") }
}

enum APText {
    /// Wraps text typed by people (titles, course names, messages) in a bidirectional isolate, so an English
    /// course code inside an Arabic line (or the reverse) can never reorder the words around it.
    static func isolate(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        if t.hasPrefix("\u{2068}") && t.hasSuffix("\u{2069}") { return t }
        return "\u{2068}" + t + "\u{2069}"
    }

    /// Western digits everywhere, whatever the language of the screen.
    static func number(_ n: Int) -> String { String(n) }
    /// The page writes «58%» in both languages (a template string, Western digits), so the app does too.
    static func percent(_ n: Int, english: Bool) -> String { "\(n)%" }

    /// The first line of a message, without markdown noise the server may leave in.
    static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: Lenient reading
//
// Server answers are read as loose JSON objects and picked apart field by field, so a missing or oddly typed
// field never blanks a whole list, and a number may arrive as 40, 40.0 or "40". The models themselves are plain
// Codable structs (that is what the offline cache stores).

/// Any JSON value (so an answer can be taken as a loose object through the kit's typed client).
enum APValue: Decodable {
    case null, bool(Bool), number(Double), string(String), array([APValue]), object([String: APValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([APValue].self) { self = .array(a) }
        else if let o = try? c.decode([String: APValue].self) { self = .object(o) }
        else { self = .null }
    }

    var any: Any {
        switch self {
        case .null: return NSNull()
        case .bool(let b): return b
        case .number(let n): return n
        case .string(let s): return s
        case .array(let a): return a.map(\.any)
        case .object(let o): return o.mapValues(\.any)
        }
    }
}

/// An answer taken as a loose JSON object (`{}` when it is anything else).
struct APObject: Decodable {
    var dict: [String: Any]
    init(from decoder: Decoder) throws {
        dict = (try? APValue(from: decoder).any as? [String: Any]) ?? [:]
    }
    init(_ dict: [String: Any] = [:]) { self.dict = dict }
    static func parse(_ data: Data) -> [String: Any] { (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:] }
}

enum APJSON {
    static func s(_ o: [String: Any], _ k: String) -> String? {
        if let v = o[k] as? String { return v }
        if let n = o[k] as? NSNumber, !(o[k] is Bool) { return n.stringValue }
        return nil
    }
    static func i(_ o: [String: Any], _ k: String) -> Int? {
        if let n = o[k] as? NSNumber, !(o[k] is Bool) { return Int(n.doubleValue.rounded()) }
        if let v = o[k] as? String, let d = Double(v) { return Int(d.rounded()) }
        return nil
    }
    static func b(_ o: [String: Any], _ k: String) -> Bool? {
        if let v = o[k] as? Bool { return v }
        if let n = o[k] as? NSNumber { return n.intValue != 0 }
        return nil
    }
    static func rows(_ o: [String: Any], _ k: String) -> [[String: Any]] { (o[k] as? [Any])?.compactMap { $0 as? [String: Any] } ?? [] }
    static func obj(_ o: [String: Any], _ k: String) -> [String: Any]? { o[k] as? [String: Any] }
    static func strings(_ o: [String: Any], _ k: String) -> [String] { (o[k] as? [Any])?.compactMap { $0 as? String } ?? [] }
}

// MARK: Dates

enum APDate {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let dayOnly: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]; return f
    }()

    static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        return withFraction.date(from: s) ?? plain.date(from: s) ?? dayOnly.date(from: String(s.prefix(10)))
    }

    /// Whole days from `now` to `date`, rounded up, as the web counts them (`Math.ceil(ms / 86400000)`).
    static func daysLeft(to date: Date, now: Date = Date()) -> Int {
        Int((date.timeIntervalSince(now) / 86_400).rounded(.up))
    }
}

// MARK: Roles

enum APRole {
    static let students: Set<String> = ["student", "student_group_leader"]
    /// The page's FACULTY_ROLES (src/App.tsx): who may open the courses workspace.
    static let faculty: Set<String> = ["professor", "course_coordinator", "department_admin", "college_admin", "university_admin", "admin", "superadmin", "root_owner"]
    /// Whose home («/app») is the courses workspace: the page's HomeRoute.
    static let teacherHome: Set<String> = ["professor", "course_coordinator"]

    static func isStudent(_ r: String?) -> Bool { r.map(students.contains) ?? false }
    static func isFaculty(_ r: String?) -> Bool { r.map(faculty.contains) ?? false }
    static func isTeacherHome(_ r: String?) -> Bool { r.map(teacherHome.contains) ?? false }
}

// MARK: The page's own snapshot (window.__nativeData)

struct APPageData: Equatable {
    var account: String?
    var authenticated: Bool
    var role: String?
    var locale: String
    var path: String
    var demo: Bool

    init?(_ any: Any?) {
        guard let d = any as? [String: Any], (d["v"] as? Int) == 1 else { return nil }
        let authed = (d["authenticated"] as? Bool) ?? false
        account = authed ? (d["account"] as? String) : nil
        authenticated = authed && account != nil
        role = authenticated ? d["role"] as? String : nil
        locale = (d["locale"] as? String) ?? "ar"
        path = Self.normalize((d["path"] as? String) ?? "")
        demo = authenticated && ((d["demo"] as? Bool) ?? false)
    }

    /// «/app/projects/» and «/app/projects?x» are the destination «/app/projects».
    static func normalize(_ path: String) -> String {
        var p = String(path.split(whereSeparator: { $0 == "?" || $0 == "#" }).first ?? "")
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }
}

// MARK: Which native screen owns which destination

enum APScreen: String, CaseIterable {
    /// Web-first (Dec 9 2026, owner: «كل الويب جميل… التطبيقات تلوث بصري»): every destination shows the page inside
    /// the native chrome (tab bar, Duo rail, widgets, Siri, share). A screen comes back here only once it is proven more
    /// beautiful than its page; `screen(for:role:)` still says which one it would be, so that is a one-line change.
    static let nativeScreens: Set<APScreen> = []

    case projects, calendar, notifications, courses

    /// The destination ids the page publishes (src/components/Layout.tsx): route paths.
    var root: String {
        switch self {
        case .projects: return "/app/projects"
        case .calendar: return "/app/calendar"
        case .notifications: return "/app/notifications"
        case .courses: return "/app/professor"
        }
    }

    /// The native screen for a destination id and role. Anything else stays on the web, as before.
    static func screen(for id: String?, role: String?) -> APScreen? {
        guard let id else { return nil }
        let path = APPageData.normalize(id)
        switch path {
        case "/app/projects": return APRole.isStudent(role) ? .projects : nil
        case "/app/calendar": return APRole.isStudent(role) ? .calendar : nil
        case "/app/notifications": return role == nil ? nil : .notifications
        case "/app/professor": return APRole.isFaculty(role) ? .courses : nil
        // A teacher's home is the courses workspace itself.
        case "/app": return APRole.isTeacherHome(role) ? .courses : nil
        default: return nil
        }
    }

    /// Is the page itself sitting on this destination's root? Deeper paths (a project, a course, an
    /// assignment) are web screens, so the native layer steps aside for them and comes back with the path.
    static func isAtRoot(pagePath: String, destination id: String) -> Bool {
        let p = APPageData.normalize(pagePath), d = APPageData.normalize(id)
        return !p.isEmpty && p == d
    }
}

// MARK: - Projects

enum APStatus: String, Codable {
    case notStarted = "not_started", ready, inProgress = "in_progress", blocked, needsReview = "needs_review", completed, unknown

    init(raw: String?) { self = APStatus(rawValue: raw ?? "") ?? .unknown }

    func label(english: Bool) -> String {
        switch self {
        case .notStarted: return english ? "Not started" : "لم يبدأ"
        case .ready: return english ? "Ready to start" : "جاهز للبدء"
        case .inProgress: return english ? "In progress" : "قيد العمل"
        case .blocked: return english ? "Blocked" : "متوقف"
        case .needsReview: return english ? "Needs review" : "يحتاج مراجعة"
        case .completed: return english ? "Completed" : "مكتمل"
        case .unknown: return english ? "Pending" : "معلّق"
        }
    }

    enum Tone { case neutral, brand, info, warning, danger, success }
    var tone: Tone {
        switch self {
        case .notStarted, .unknown: return .neutral
        case .ready: return .brand
        case .inProgress: return .info
        case .blocked: return .danger
        case .needsReview: return .warning
        case .completed: return .success
        }
    }
}

struct APMilestone: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var date: String

    init(id: String, title: String, date: String) { self.id = id; self.title = title; self.date = date }
    init?(json o: [String: Any]) {
        let date = APJSON.s(o, "date") ?? "", title = APJSON.s(o, "title") ?? ""
        guard !date.isEmpty else { return nil }
        self.init(id: APJSON.s(o, "id") ?? (title + date), title: title, date: date)
    }
}

struct APTask: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var dueDate: String?
    var status: String

    init(id: String, title: String, dueDate: String?, status: String = "") { self.id = id; self.title = title; self.dueDate = dueDate; self.status = status }
    init?(json o: [String: Any]) {
        let title = APJSON.s(o, "title") ?? ""
        self.init(id: APJSON.s(o, "id") ?? title, title: title, dueDate: APJSON.s(o, "dueDate"), status: APJSON.s(o, "status") ?? "")
    }
}

/// The subset of a project the lists and the calendar show. The workspace itself stays on the web.
struct APProject: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var course: String
    var instructor: String
    var status: String
    var progress: Int
    var nextAction: String
    var finalDeadline: String?
    var milestones: [APMilestone]
    var tasks: [APTask]
    var group: Bool
    var updatedAt: String
    /// `assignment`, `project` or `defense`, when the owner chose one (nil in copies stored before this field).
    var submissionType: String? = nil

    init(id: String, title: String, course: String = "", instructor: String = "", status: String = "in_progress", progress: Int = 0,
         nextAction: String = "", finalDeadline: String? = nil, milestones: [APMilestone] = [], tasks: [APTask] = [], group: Bool = false, updatedAt: String = "") {
        self.id = id; self.title = title; self.course = course; self.instructor = instructor; self.status = status
        self.progress = progress; self.nextAction = nextAction; self.finalDeadline = finalDeadline
        self.milestones = milestones; self.tasks = tasks; self.group = group; self.updatedAt = updatedAt
    }

    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id"), !id.isEmpty else { return nil }
        let d = APJSON.obj(o, "deadlines")
        self.init(id: id, title: APJSON.s(o, "title") ?? "", course: APJSON.s(o, "course") ?? "", instructor: APJSON.s(o, "instructor") ?? "",
                  status: APJSON.s(o, "status") ?? "", progress: min(100, max(0, APJSON.i(o, "progress") ?? 0)),
                  nextAction: APJSON.s(o, "nextAction") ?? "", finalDeadline: d.flatMap { APJSON.s($0, "final") },
                  milestones: d.map { APJSON.rows($0, "milestones").compactMap(APMilestone.init(json:)) } ?? [],
                  tasks: APJSON.rows(o, "tasks").compactMap(APTask.init(json:)),
                  group: (APJSON.s(o, "collaborationMode") ?? "") == "group", updatedAt: APJSON.s(o, "updatedAt") ?? "")
        submissionType = APJSON.s(o, "submissionType")
    }

    var statusKind: APStatus { APStatus(raw: status) }
    var isCompleted: Bool { statusKind == .completed }
    var finalDate: Date? { APDate.parse(finalDeadline) }
}

struct APProjectList: Codable, Equatable {
    var projects: [APProject]
    init(projects: [APProject] = []) { self.projects = projects }
    /// `{ success, projects: [...] }`. One bad row does not drop the others.
    init(json o: [String: Any]) { projects = APJSON.rows(o, "projects").compactMap(APProject.init(json:)) }
}

enum APProjectFilter: String, CaseIterable, Identifiable {
    case all, active, completed
    var id: String { rawValue }
    func title(english: Bool) -> String {
        switch self {
        case .all: return english ? "All" : "الكل"
        case .active: return english ? "Active" : "النشطة"
        case .completed: return english ? "Completed" : "المكتملة"
        }
    }
    func matches(_ p: APProject) -> Bool {
        switch self {
        case .all: return true
        case .completed: return p.isCompleted
        case .active: return !p.isCompleted
        }
    }
}

enum APProjects {
    static func visible(_ list: [APProject], filter: APProjectFilter, query: String = "") -> [APProject] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return list.filter { p in
            filter.matches(p) && (q.isEmpty || p.title.lowercased().contains(q) || p.course.lowercased().contains(q) || p.nextAction.lowercased().contains(q))
        }
    }

    struct Summary: Equatable { var active = 0, dueSoon = 0, completed = 0, average = 0 }

    /// Counted from the rows themselves: nothing here is a figure the server did not send.
    /// «Due soon»: not completed and the final deadline is within 7 days (or already passed).
    static func summary(_ list: [APProject], now: Date = Date()) -> Summary {
        var s = Summary()
        var sum = 0, n = 0
        for p in list {
            if p.isCompleted { s.completed += 1; continue }
            s.active += 1
            sum += p.progress; n += 1
            if let d = p.finalDate, APDate.daysLeft(to: d, now: now) <= 7 { s.dueSoon += 1 }
        }
        s.average = n == 0 ? 0 : Int((Double(sum) / Double(n)).rounded())
        return s
    }

    enum Urgency: Equatable { case overdue, today, soon(Int), week(Int), later(Int) }

    static func urgency(for date: Date, now: Date = Date()) -> Urgency {
        let d = APDate.daysLeft(to: date, now: now)
        if d < 0 { return .overdue }
        if d == 0 { return .today }
        if d <= 3 { return .soon(d) }
        if d <= 7 { return .week(d) }
        return .later(d)
    }

    static func urgencyText(_ u: Urgency, english: Bool) -> String {
        switch u {
        case .overdue: return english ? "Overdue" : "متأخر"
        case .today: return english ? "Due today" : "اليوم"
        case .soon(let d), .week(let d), .later(let d):
            if d == 1 { return english ? "Tomorrow" : "غدًا" }
            if english { return "\(d) days left" }
            if d == 2 { return "يومان" }
            return d <= 10 ? "\(d) أيام" : "\(d) يومًا"
        }
    }
}

// MARK: - Calendar (derived from the projects, exactly as the page derives it)

struct APEvent: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var date: String
    var projectId: String
    var isFinal: Bool

    var parsed: Date? { APDate.parse(date) }
}

struct APMonth: Identifiable, Hashable {
    var key: String   // "2026-12"
    var events: [APEvent]
    var id: String { key }
}

enum APCalendar {
    static func events(from projects: [APProject], finalLabel: String) -> [APEvent] {
        var out: [APEvent] = []
        for p in projects {
            if let f = p.finalDeadline, !f.isEmpty {
                out.append(APEvent(id: "f_" + p.id, title: p.title, subtitle: finalLabel, date: f, projectId: p.id, isFinal: true))
            }
            for m in p.milestones where !m.date.isEmpty {
                out.append(APEvent(id: m.id, title: m.title, subtitle: p.title, date: m.date, projectId: p.id, isFinal: false))
            }
            for t in p.tasks {
                if let d = t.dueDate, !d.isEmpty {
                    out.append(APEvent(id: t.id, title: t.title, subtitle: p.title, date: d, projectId: p.id, isFinal: false))
                }
            }
        }
        // Same order as the page: by the ISO text of the date (a stable sort keeps equal dates in project order).
        return out.enumerated().sorted { a, b in a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset }.map(\.element)
    }

    static func months(_ events: [APEvent]) -> [APMonth] {
        var order: [String] = []
        var map: [String: [APEvent]] = [:]
        for e in events {
            let k = String(e.date.prefix(7))
            if map[k] == nil { order.append(k) }
            map[k, default: []].append(e)
        }
        return order.map { APMonth(key: $0, events: map[$0] ?? []) }
    }

    /// The page's «MonthHeat»: for each month that has events (oldest first), how many events fall on each day,
    /// and the busiest day over all months (at least 1), which sets the darkest cell.
    struct Heat: Equatable {
        struct Month: Identifiable, Equatable { var key: String; var total: Int; var days: [Int]; var id: String { key } }
        var months: [Month]
        var busiest: Int
    }

    static func heat(_ events: [APEvent]) -> Heat {
        var perDay: [String: Int] = [:]
        for e in events { perDay[String(e.date.prefix(10)), default: 0] += 1 }
        let keys = Set(perDay.keys.map { String($0.prefix(7)) }).sorted()
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        var months: [Heat.Month] = []
        for key in keys {
            let p = key.split(separator: "-")
            guard p.count == 2, let y = Int(p[0]), let m = Int(p[1]), (1...12).contains(m),
                  let first = cal.date(from: DateComponents(year: y, month: m, day: 1)), let n = cal.range(of: .day, in: .month, for: first)?.count else { continue }
            let days = (1...n).map { perDay[key + "-" + (($0 < 10 ? "0" : "") + String($0))] ?? 0 }
            months.append(Heat.Month(key: key, total: perDay.filter { $0.key.hasPrefix(key) }.values.reduce(0, +), days: days))
        }
        return Heat(months: months, busiest: max(1, perDay.values.max() ?? 1))
    }

    /// How dark a heat cell is, 0...1 of the brand mix: empty days stay at the track colour (nil), the rest run from
    /// 25% to 90% like the page's `color-mix(... 25 + round(n / max * 65)%)`.
    static func heatStrength(_ n: Int, busiest: Int) -> Double? {
        n > 0 ? Double(25 + Int((Double(n) / Double(max(1, busiest)) * 65).rounded())) / 100 : nil
    }

    /// The month holding the next upcoming event opens first; if none is ahead, the last one.
    static func openMonth(_ months: [APMonth], now: Date = Date()) -> String? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM"; f.timeZone = TimeZone(identifier: "UTC")
        let current = f.string(from: now)
        return (months.first { $0.key >= current } ?? months.last)?.key
    }

    /// The next event that has not passed yet.
    static func next(_ events: [APEvent], now: Date = Date()) -> APEvent? {
        events.first { ($0.parsed ?? .distantPast) >= now }
    }
}

// MARK: - Notifications

struct APNotificationRecord: Codable, Hashable, Identifiable {
    var id: String
    var priority: String
    var title: String
    var body: String
    var targetPath: String?
    var requiresAction: Bool
    var readAt: String?
    var createdAt: String

    init(id: String, priority: String = "normal", title: String, body: String = "", targetPath: String? = nil, requiresAction: Bool = false, readAt: String? = nil, createdAt: String = "") {
        self.id = id; self.priority = priority; self.title = title; self.body = body; self.targetPath = targetPath
        self.requiresAction = requiresAction; self.readAt = readAt; self.createdAt = createdAt
    }
    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id"), !id.isEmpty else { return nil }
        self.init(id: id, priority: APJSON.s(o, "priority") ?? "normal", title: APJSON.s(o, "title") ?? "", body: APJSON.s(o, "body") ?? "",
                  targetPath: APJSON.s(o, "targetPath"), requiresAction: APJSON.b(o, "requiresAction") ?? false,
                  readAt: APJSON.s(o, "readAt"), createdAt: APJSON.s(o, "createdAt") ?? "")
    }
}

struct APUpcoming: Codable, Hashable {
    var id: String
    var title: String
    var date: String
    var projectId: String?
    /// `deadline` (a project's final date) or `milestone`.
    var type: String?
    /// The submission type the person chose for this deadline (`assignment`, `project`, `defense`), if any.
    var kind: String?
    /// The person already handed this project in.
    var received: Bool
    /// Deliverables ready of all (counts only), when the project lists any: the card says «3 of 5 ready».
    var done: Int?
    var total: Int?
    init(id: String, title: String, date: String, projectId: String? = nil, type: String? = nil, kind: String? = nil, received: Bool = false,
         done: Int? = nil, total: Int? = nil) {
        self.id = id; self.title = title; self.date = date; self.projectId = projectId
        self.type = type; self.kind = AcademicLiveKind.known(kind); self.received = received
        self.done = done.map { max(0, $0) }; self.total = total.map { max(0, $0) }
    }
    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id") else { return nil }
        self.init(id: id, title: APJSON.s(o, "title") ?? "", date: APJSON.s(o, "date") ?? "", projectId: APJSON.s(o, "projectId"),
                  type: APJSON.s(o, "type"), kind: APJSON.s(o, "kind"), received: APJSON.b(o, "received") ?? false,
                  done: APJSON.i(o, "done"), total: APJSON.i(o, "total"))
    }
    // Older cached copies have none of the new keys.
    private enum CodingKeys: String, CodingKey { case id, title, date, projectId, type, kind, received, done, total }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(String.self, forKey: .id), title: try c.decodeIfPresent(String.self, forKey: .title) ?? "",
                  date: try c.decodeIfPresent(String.self, forKey: .date) ?? "", projectId: try c.decodeIfPresent(String.self, forKey: .projectId),
                  type: try c.decodeIfPresent(String.self, forKey: .type), kind: try c.decodeIfPresent(String.self, forKey: .kind),
                  received: try c.decodeIfPresent(Bool.self, forKey: .received) ?? false,
                  done: try c.decodeIfPresent(Int.self, forKey: .done), total: try c.decodeIfPresent(Int.self, forKey: .total))
    }
}

/// An instructor's assignment that falls soon (counts and a date; the server sends no title): `GET /api/dashboard` `summary.liveTeaching`.
struct APTeaching: Codable, Hashable {
    var id: String
    var deadline: String
    /// `individual`, `group` or `either`; the class total is only said for `individual`.
    var groupMode: String?
    var delivered: Int?
    var enrolled: Int?
    init(id: String, deadline: String, groupMode: String? = nil, delivered: Int? = nil, enrolled: Int? = nil) {
        self.id = id; self.deadline = deadline; self.groupMode = groupMode
        self.delivered = delivered.map { max(0, $0) }; self.enrolled = enrolled.map { max(0, $0) }
    }
    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id"), let deadline = APJSON.s(o, "deadline") else { return nil }
        self.init(id: id, deadline: deadline, groupMode: APJSON.s(o, "groupMode"),
                  delivered: APJSON.i(o, "delivered"), enrolled: APJSON.i(o, "enrolled"))
    }
}

struct APRisk: Codable, Hashable {
    var projectId: String
    var projectTitle: String
    var message: String
    init(projectId: String, projectTitle: String, message: String) { self.projectId = projectId; self.projectTitle = projectTitle; self.message = message }
    init?(json o: [String: Any]) {
        guard let p = APJSON.s(o, "projectId") else { return nil }
        self.init(projectId: p, projectTitle: APJSON.s(o, "projectTitle") ?? "", message: APJSON.s(o, "message") ?? "")
    }
}

/// `GET /api/notifications` and the part of `GET /api/dashboard` the page merges into the same list.
struct APNoticeFeed: Codable, Equatable {
    var records: [APNotificationRecord]
    var risks: [APRisk]
    var upcoming: [APUpcoming]
    /// False when the dashboard call failed and `upcoming` is empty only for that reason; nil in a copy stored before this field.
    var dashboardOK: Bool?
    /// An instructor's assignments about to fall (nil in a copy stored before this field, and for everyone who teaches nothing).
    var teaching: [APTeaching]?
    /// Ids of the person's projects already handed in (nil from an older server or a stored copy).
    var handedIn: [String]?

    init(records: [APNotificationRecord] = [], risks: [APRisk] = [], upcoming: [APUpcoming] = [], dashboardOK: Bool? = nil, teaching: [APTeaching]? = nil,
         handedIn: [String]? = nil) {
        self.records = records; self.risks = risks; self.upcoming = upcoming; self.dashboardOK = dashboardOK; self.teaching = teaching
        self.handedIn = handedIn
    }

    /// May the Live Activity trust `upcoming`? Not from a stored copy, and not when the dashboard call failed (an empty list
    /// there would end a card the server started).
    func isLiveReading(stale: Bool) -> Bool { !stale && dashboardOK != false }

    static func records(from o: [String: Any]) -> [APNotificationRecord] { APJSON.rows(o, "notifications").compactMap(APNotificationRecord.init(json:)) }

    static func teaching(from o: [String: Any]) -> [APTeaching] {
        APJSON.rows(APJSON.obj(o, "summary") ?? [:], "liveTeaching").prefix(20).compactMap(APTeaching.init(json:))
    }

    static func handedIn(from o: [String: Any]) -> [String]? {
        (APJSON.obj(o, "summary")?["handedIn"] as? [String]).map { Array($0.prefix(100)) }
    }

    static func dashboard(from o: [String: Any]) -> (risks: [APRisk], upcoming: [APUpcoming]) {
        let s = APJSON.obj(o, "summary") ?? [:]
        return (APJSON.rows(s, "risks").compactMap(APRisk.init(json:)), APJSON.rows(s, "upcoming").compactMap(APUpcoming.init(json:)))
    }
}

enum APPriority: Int, Comparable {
    case critical = 0, important = 1, normal = 2
    init(raw: String) { self = raw == "critical" ? .critical : raw == "important" ? .important : .normal }
    static func < (a: APPriority, b: APPriority) -> Bool { a.rawValue < b.rawValue }
    func label(english: Bool) -> String {
        switch self {
        case .critical: return english ? "Critical" : "حرج"
        case .important: return english ? "Important" : "مهم"
        case .normal: return english ? "Normal" : "عادي"
        }
    }
}

/// One line of the merged list: a stored notification, a project risk, or a deadline.
struct APNotice: Identifiable, Hashable {
    enum Kind: Hashable { case stored, risk, deadline }
    var id: String
    var kind: Kind
    var priority: APPriority
    var title: String
    var detail: String
    var date: String?
    var read: Bool
    var targetPath: String?
    var requiresAction: Bool

    var persisted: Bool { kind == .stored }
    var needsAttention: Bool { priority != .normal || requiresAction }
}

enum APNotices {
    /// The page's own merge (src/pages/Notifications.tsx), line for line: stored notifications, then one
    /// line per risk, then one per upcoming deadline whose urgency comes from the days left; sorted by
    /// priority and then newest first.
    static func merge(_ feed: APNoticeFeed, english: Bool, now: Date = Date()) -> [APNotice] {
        var out: [APNotice] = feed.records.map { n in
            APNotice(id: n.id, kind: .stored, priority: APPriority(raw: n.priority), title: n.title, detail: n.body,
                     date: n.createdAt.isEmpty ? nil : n.createdAt, read: !(n.readAt ?? "").isEmpty, targetPath: n.targetPath, requiresAction: n.requiresAction)
        }
        for r in feed.risks {
            out.append(APNotice(id: "risk-\(r.projectId)-\(r.message)", kind: .risk, priority: .important, title: r.projectTitle, detail: r.message,
                                date: nil, read: false, targetPath: "/app/project/\(r.projectId)", requiresAction: true))
        }
        for u in feed.upcoming {
            guard let date = APDate.parse(u.date) else { continue }
            let days = APDate.daysLeft(to: date, now: now)
            let priority: APPriority = days <= 2 ? .critical : days <= 7 ? .important : .normal
            let detail = days <= 0 ? (english ? "Due today or overdue" : "موعده اليوم أو متأخر") : (english ? "\(days) days remaining" : "\(days) يوم متبقٍ")
            out.append(APNotice(id: "deadline-\(u.id)", kind: .deadline, priority: priority, title: u.title, detail: detail, date: u.date, read: false,
                                targetPath: u.projectId.map { "/app/project/\($0)" }, requiresAction: days <= 7))
        }
        return out.enumerated().sorted { a, b in
            if a.element.priority != b.element.priority { return a.element.priority < b.element.priority }
            let da = a.element.date ?? "", db = b.element.date ?? ""
            if da != db { return da > db }
            return a.offset < b.offset
        }.map(\.element)
    }

    enum View: String, CaseIterable, Identifiable {
        case attention, unread, all
        var id: String { rawValue }
        func title(english: Bool) -> String {
            switch self {
            case .attention: return english ? "Decisions" : "القرارات"
            case .unread: return english ? "Unread" : "غير المقروء"
            case .all: return english ? "All" : "الكل"
            }
        }
    }

    static func filter(_ list: [APNotice], view: View) -> [APNotice] {
        switch view {
        case .all: return list
        case .unread: return list.filter { !$0.read }
        case .attention: return list.filter(\.needsAttention)
        }
    }

    struct Counts: Equatable { var attention = 0, unread = 0, calm = 0, total = 0 }
    static func counts(_ list: [APNotice]) -> Counts {
        let attention = list.filter(\.needsAttention).count
        return Counts(attention: attention, unread: list.filter { !$0.read }.count, calm: max(0, list.count - attention), total: list.count)
    }

    /// A same-origin route the page can open itself. Anything else (another host, a script) never leaves the screen.
    static func safeTarget(_ path: String?) -> String? {
        guard let path, path.hasPrefix("/app"), !path.contains("//"), !path.contains("\\"), !path.contains("..") else { return nil }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/_-?=&#%.")
        return path.unicodeScalars.allSatisfy(allowed.contains) ? path : nil
    }
}

// MARK: Notification preferences

struct APQuietHours: Codable, Equatable {
    var enabled: Bool
    var start: String
    var end: String
}

struct APPrefs: Codable, Equatable {
    var inApp: Bool
    var email: Bool
    var push: Bool
    var smsCriticalOnly: Bool
    var digest: String
    var quietHours: APQuietHours
    var timezone: String

    static let defaults = APPrefs(inApp: true, email: true, push: false, smsCriticalOnly: false, digest: "realtime",
                                  quietHours: APQuietHours(enabled: true, start: "22:00", end: "07:00"), timezone: "UTC")

    /// Accepts both `{ preferences: {...} }` (what the server answers) and the bare object.
    init(json top: [String: Any]) {
        let o = APJSON.obj(top, "preferences") ?? top
        let d = APPrefs.defaults
        inApp = APJSON.b(o, "inApp") ?? d.inApp
        email = APJSON.b(o, "email") ?? d.email
        push = APJSON.b(o, "push") ?? d.push
        smsCriticalOnly = APJSON.b(o, "smsCriticalOnly") ?? d.smsCriticalOnly
        let digest = APJSON.s(o, "digest") ?? d.digest
        self.digest = ["realtime", "daily", "weekly"].contains(digest) ? digest : d.digest
        if let q = APJSON.obj(o, "quietHours") {
            quietHours = APQuietHours(enabled: APJSON.b(q, "enabled") ?? true, start: APJSON.s(q, "start") ?? "22:00", end: APJSON.s(q, "end") ?? "07:00")
        } else { quietHours = d.quietHours }
        timezone = APJSON.s(o, "timezone") ?? d.timezone
    }
    init(inApp: Bool, email: Bool, push: Bool, smsCriticalOnly: Bool, digest: String, quietHours: APQuietHours, timezone: String) {
        self.inApp = inApp; self.email = email; self.push = push; self.smsCriticalOnly = smsCriticalOnly
        self.digest = digest; self.quietHours = quietHours; self.timezone = timezone
    }
}

enum APPrefsPatch {
    /// Only the field that changed travels (the page's own `savePrefs` sends a partial object too).
    static func body(email: Bool? = nil, push: Bool? = nil, smsCriticalOnly: Bool? = nil, digest: String? = nil, quiet: APQuietHours? = nil) -> [String: Any] {
        var b: [String: Any] = [:]
        if let email { b["email"] = email }
        if let push { b["push"] = push }
        if let smsCriticalOnly { b["smsCriticalOnly"] = smsCriticalOnly }
        if let digest { b["digest"] = digest }
        if let quiet { b["quietHours"] = ["enabled": quiet.enabled, "start": quiet.start, "end": quiet.end] as [String: Any] }
        return b
    }
}

// MARK: - Courses (faculty)

struct APCourse: Codable, Hashable, Identifiable {
    var id: String
    var code: String
    var title: String
    var term: String
    var status: String
    var policyLevel: Int

    init(id: String, code: String, title: String, term: String = "", status: String = "active", policyLevel: Int = 2) {
        self.id = id; self.code = code; self.title = title; self.term = term; self.status = status; self.policyLevel = policyLevel
    }
    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id"), !id.isEmpty else { return nil }
        self.init(id: id, code: APJSON.s(o, "code") ?? "", title: APJSON.s(o, "title") ?? "", term: APJSON.s(o, "term") ?? "",
                  status: APJSON.s(o, "status") ?? "active", policyLevel: APJSON.obj(o, "aiPolicy").flatMap { APJSON.i($0, "level") } ?? 2)
    }
    var display: String { code.isEmpty ? title : "\(code) · \(title)" }
    var isArchived: Bool { status == "archived" }
}

struct APCourseList: Codable, Equatable {
    var courses: [APCourse]
    init(courses: [APCourse] = []) { self.courses = courses }
    init(json o: [String: Any]) { courses = APJSON.rows(o, "courses").compactMap(APCourse.init(json:)) }
}

struct APBriefAction: Codable, Hashable, Identifiable {
    var id: String
    var priority: String
    var title: String
    var detail: String
    var path: String
    init(id: String, priority: String, title: String, detail: String, path: String) { self.id = id; self.priority = priority; self.title = title; self.detail = detail; self.path = path }
    init?(json o: [String: Any]) {
        guard let id = APJSON.s(o, "id") else { return nil }
        self.init(id: id, priority: APJSON.s(o, "priority") ?? "normal", title: APJSON.s(o, "title") ?? "", detail: APJSON.s(o, "detail") ?? "", path: APJSON.s(o, "path") ?? "")
    }
}

struct APBrief: Codable, Equatable {
    var courses: Int
    var assignments: Int
    var published: Int
    var policyConfirmed: Int
    var actions: [APBriefAction]

    init(courses: Int, assignments: Int, published: Int, policyConfirmed: Int, actions: [APBriefAction]) {
        self.courses = courses; self.assignments = assignments; self.published = published; self.policyConfirmed = policyConfirmed; self.actions = actions
    }
    /// `{ success, brief: {...} }` or the bare brief.
    init(json top: [String: Any]) {
        let o = APJSON.obj(top, "brief") ?? top
        self.init(courses: APJSON.i(o, "courses") ?? 0, assignments: APJSON.i(o, "assignments") ?? 0, published: APJSON.i(o, "publishedAssignments") ?? 0,
                  policyConfirmed: APJSON.obj(o, "health").flatMap { APJSON.i($0, "policyConfirmed") } ?? 0,
                  actions: APJSON.rows(o, "actions").compactMap(APBriefAction.init(json:)))
    }

    /// The page's priority key for an action: critical, important, anything else «improve».
    static func priorityKey(_ priority: String) -> String { priority == "critical" || priority == "important" ? priority : "improve" }
    /// «حرج / مهم / تحسين», the label the page writes beside each action and in the ring's legend.
    static func priorityLabel(_ key: String, english en: Bool) -> String {
        switch priorityKey(key) {
        case "critical": return en ? "Critical" : "حرج"
        case "important": return en ? "Important" : "مهم"
        default: return en ? "Improve" : "تحسين"
        }
    }

    /// Setup gaps by weight, as the page's attention ring groups them: critical, important, everything else is «improve».
    var groups: [(key: String, count: Int)] {
        let c = actions.filter { $0.priority == "critical" }.count
        let i = actions.filter { $0.priority == "important" }.count
        return [("critical", c), ("important", i), ("improve", actions.count - c - i)].filter { $0.1 > 0 }
    }
}

/// The three AI-use policies a teacher can pick when creating a course (the page's presets, L1 / L2 / L4).
struct APPolicyPreset: Identifiable, Hashable {
    var level: Int
    var title: String
    var summary: String
    var allowed: [String]
    var prohibited: [String]
    var disclosureRequired: Bool
    var id: Int { level }

    /// «L2 · مراجعة وتحسين», as the page titles each preset.
    var labeledTitle: String { "L\(level) · \(title)" }

    static func presets(english en: Bool) -> [APPolicyPreset] {
        func s(_ ar: String, _ e: String) -> String { en ? e : ar }
        return [
            APPolicyPreset(level: 1, title: s("خطة وفهم فقط", "Plan and understand only"),
                           summary: s("يسمح بالفهم والأسئلة وبناء الخطة، ويكتب الطالب نص التسليم بنفسه.", "Allows understanding, questions, and planning; the student writes the submission themselves."),
                           allowed: [s("الشرح", "Explanation"), s("العصف الذهني", "Brainstorming"), s("خطة المشروع", "Project planning")],
                           prohibited: [s("صياغة نص التسليم", "Writing the submission text"), s("اختلاق المصادر", "Fabricating sources")], disclosureRequired: false),
            APPolicyPreset(level: 2, title: s("مراجعة وتحسين", "Review and improve"),
                           summary: s("يسمح بالمراجعة والشرح واقتراح التحسينات مع بقاء الصياغة النهائية للطالب.", "Allows review, explanation, and improvement suggestions while final wording remains the student’s."),
                           allowed: [s("مراجعة المسودة", "Draft review"), s("كشف الثغرات", "Gap finding"), s("تحسين اللغة", "Language improvement")],
                           prohibited: [s("توليد تسليم كامل", "Generating a full submission"), s("اختلاق البيانات والمصادر", "Fabricating data or sources")], disclosureRequired: true),
            APPolicyPreset(level: 4, title: s("مسودة معلنة", "Disclosed draft"),
                           summary: s("يسمح بمسودة كاملة بشرط الإفصاح والتحقق من المصادر وفهم الطالب لكل جزء.", "Allows a full draft with disclosure, source verification, and student understanding of every part."),
                           allowed: [s("خطة المشروع", "Project planning"), s("الصياغة", "Drafting"), s("مراجعة المسودة", "Draft review"), s("تدريب المناقشة", "Viva practice")],
                           prohibited: [s("اختلاق المصادر", "Fabricating sources"), s("ادعاء بيانات غير موجودة", "Claiming nonexistent data"), s("إخفاء استخدام الذكاء الاصطناعي", "Hiding AI use")], disclosureRequired: true),
        ]
    }

    /// The body `POST /api/courses` takes: the same shape the page sends.
    func courseBody(code: String, title: String, term: String) -> [String: Any] {
        var b: [String: Any] = [
            "code": String(code.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50)),
            "title": String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(220)),
            "outcomes": [String](),
            "status": "active",
            "aiPolicy": [
                "level": level, "summary": summary, "allowed": allowed, "prohibited": prohibited,
                "disclosureRequired": disclosureRequired, "needsConfirmation": false, "provenance": "course_policy"
            ] as [String: Any]
        ]
        let t = term.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty { b["term"] = String(t.prefix(100)) }
        return b
    }
}

enum APCourses {
    /// A course can be created only with a code and a title (the page disables the button otherwise).
    static func canCreate(code: String, title: String) -> Bool {
        !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The student join link: the page's own address plus the one-time code in the fragment (`#join=…`),
    /// never in a query that servers log.
    static func joinLink(base: URL, secret: String) -> URL? {
        guard !secret.isEmpty else { return nil }
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)
        comps?.path = "/app/settings"
        comps?.query = nil
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        comps?.percentEncodedFragment = "join=" + (secret.addingPercentEncoding(withAllowedCharacters: allowed) ?? secret)
        return comps?.url
    }

    static func secret(from o: [String: Any]) -> String { APJSON.s(o, "secret") ?? "" }
    static func createdCourse(from o: [String: Any]) -> APCourse? { APJSON.obj(o, "course").flatMap(APCourse.init(json:)) }

    struct Copilot: Equatable {
        var answer: String
        var suggestions: [String]
        var warnings: [String]
        init(json o: [String: Any]) {
            answer = APJSON.s(o, "answer") ?? ""
            suggestions = APJSON.strings(o, "suggestions")
            warnings = APJSON.strings(o, "warnings")
        }
    }
}

enum AcademicIDs {
    /// Ids that travel inside a path: letters, digits, «_» and «-» only (what the server issues).
    static func isSafe(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 120 && id.unicodeScalars.allSatisfy { $0.value < 128 && (CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-") }
    }
    static func projectPath(_ id: String) -> String? { isSafe(id) ? "/app/project/\(id)" : nil }
    static func coursePath(_ id: String, newAssignment: Bool = false) -> String? { isSafe(id) ? "/app/course/\(id)" + (newAssignment ? "?new=assignment" : "") : nil }
}

/// The Teacher Copilot's quick prompts, word for word the page's (prof2.promptGap / promptQuestions / promptPublish).
enum APCopilotPrompts {
    static func prompts(english en: Bool) -> [String] {
        en ? ["Review my assignments and identify requirement/rubric gaps.",
              "Suggest questions that test understanding and application, not recall.",
              "What needs my attention most before I publish the next assignment?"]
           : ["راجع تكليفاتي وحدد فجوات المتطلبات ومعايير التقييم.",
              "اقترح أسئلة تقيس الفهم والتطبيق لا الحفظ.",
              "ما أهم شيء يحتاج انتباهي قبل نشر التكليف القادم؟"]
    }
    /// The page lists at most six suggestions and only the first warning.
    static let maxSuggestions = 6
}

// MARK: - The web tab's rail capsule (iPhone Duo closed)

/// When a web tab shows its navigation bar, only so the system can lift the rail's top capsule
/// (search, alerts) above tabs set down the side. Pure, so it is tested without UIKit.
enum ShellTabRail {
    /// The tabs sit down the side only on positive evidence: a bar that is visible, in a window,
    /// and taller than it is wide. Anything unknown (no bar, hidden, not laid out) is «not on the side».
    static func tabsOnSide(barVisible: Bool, inWindow: Bool, width: Double, height: Double) -> Bool {
        barVisible && inWindow && width > 0 && height > width
    }
    /// The tabs run along the bottom only on the same kind of evidence: visible, in a window, wider than
    /// tall, and in the lower half of the screen. Never derived as «not on the side».
    static func tabsAtBottom(barVisible: Bool, inWindow: Bool, width: Double, height: Double,
                             minY: Double, midY: Double) -> Bool {
        barVisible && inWindow && height > 0 && width > height && minY > midY
    }
    /// How many buttons the capsule draws.
    static func drawn(search: Bool, alerts: Bool, extra: Int = 0) -> Int {
        (search ? 1 : 0) + (alerts ? 1 : 0) + max(0, extra)
    }
    /// What the capsule draws, as the page reads it on html[data-native-rail] to hide its own copies
    /// (header search, bell). Empty while the tabs are not on the side: the page keeps its own.
    static func mark(tabsOnSide: Bool, search: Bool, bell: Bool) -> String {
        guard tabsOnSide else { return "" }
        return [search ? "search" : nil, bell ? "bell" : nil].compactMap { $0 }.joined(separator: " ")
    }
    /// The script that sets (or clears) that mark on the page. A mark means the rail bar is up: the page
    /// sits below it (the web view is inset) and drops its own top safe gap under html[data-duo-rail="1"].
    static func markScript(_ mark: String) -> String {
        let safe = mark.filter { $0.isLetter || $0 == " " }
        return safe.isEmpty
            ? "(function(r){r.removeAttribute('data-native-rail');r.removeAttribute('data-duo-rail')})(document.documentElement)"
            : "(function(r){r.setAttribute('data-native-rail','\(safe)');r.setAttribute('data-duo-rail','1')})(document.documentElement)"
    }
    /// The bar shows only with the tabs on the side AND at least one button to lift: never an empty band.
    static func showsBar(tabsOnSide: Bool, drawn: Int) -> Bool { tabsOnSide && drawn > 0 }

    /// Split shell (iPhone Duo open, iPad): the sidebar's own «بحث» stands beside the page's header search.
    /// One search per screen: while the sidebar shows it, the page hides its copy under html[data-split-search].
    static func splitSearch(sidebarShown: Bool, canSearch: Bool, signedIn: Bool) -> Bool {
        sidebarShown && canSearch && signedIn
    }
    static func splitSearchScript(_ on: Bool) -> String {
        on ? "document.documentElement.setAttribute('data-split-search','1')"
           : "document.documentElement.removeAttribute('data-split-search')"
    }
}

/// Who set the page's rail mark (html[data-native-rail], data-duo-rail). Only a top-level web tab that is on
/// screen sets it, and it leaves with that tab: the same web view shown in «المزيد» or under a native screen's
/// titled bar never carries it (it would zero the page's top inset and slide its header under that bar).
struct ShellRailMarkOwner {
    private(set) var owner: String?
    private(set) var mark = ""
    /// A top-level web tab is on screen, or its mark changed. Returns the mark the page should have now.
    mutating func show(_ who: String, mark next: String) -> String { owner = who; mark = next; return mark }
    /// That tab left the screen. Only its own mark is cleared: another tab may already have taken over.
    mutating func hide(_ who: String) -> String {
        if owner == who { owner = nil; mark = "" }
        return mark
    }
}
