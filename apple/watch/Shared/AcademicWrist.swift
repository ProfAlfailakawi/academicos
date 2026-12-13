import Foundation

// MARK: - What AcademicOS says on the wrist (the reading, both ends; the wrist's reading of it is AcademicWristFace.swift)
//
// The iPhone builds one `WatchSnapshot` (the shared kit's wire format) from the dashboard reading the app already holds for
// its Lock Screen card (`summary.upcoming` for a student, `summary.liveTeaching` for an instructor):
//   • a student or group leader: their own deadlines (a moment, a kind word, «3 of 5 ready» when the project lists deliverables);
//   • a professor, coordinator or teaching assistant: their students' deadlines (a moment and «12 of 40 in»).
// Nothing else crosses: no project or assignment title, no course, no name, no grade, no message. The kit's `WatchItem`
// carries each moment with an empty title; its `code` is the kind key, its `state` the shape «t|3|5» (a stated time or a
// date only, then the two counts). The role and one switch ride in `term` as `a1;r=s;h=1`. Foundation only, so the
// unit tests (apple/NativeTests, target WatchLogic) run this very file. Built into the iPhone app, the watch app and its widgets;
// it needs only the kit's WatchKitSnapshot.swift.

/// Which wrist a person gets. Decided on the iPhone from the account's role.
enum AcademicWristRole: String, Equatable {
    /// Student and group leader: their own deadlines.
    case student = "s"
    /// Professor, course coordinator, teaching assistant: the students' deadlines of their own courses.
    case teacher = "i"

    static let students: Set<String> = ["student", "student_group_leader"]
    static let teachers: Set<String> = ["professor", "course_coordinator", "teaching_assistant"]

    /// Any other role (an administrator) gets the teacher's wrist when the dashboard gave it instructor rows, else the student's.
    static func of(role: String?, hasTeaching: Bool) -> AcademicWristRole {
        let r = role ?? ""
        if students.contains(r) { return .student }
        if teachers.contains(r) || hasTeaching { return .teacher }
        return .student
    }
}

struct AcademicWristFacts: Equatable {
    var role: AcademicWristRole = .student
    /// The iPhone's Lock Screen card will itself sound the one alert an hour before a deadline with a stated time (the deadline
    /// card and its alert are both on). The wrist then does not tap again at that hour: the alert is mirrored to the watch.
    var phoneAlertsHour = false

    static let tag = "a1"

    var term: String { "\(Self.tag);r=\(role.rawValue);h=\(phoneAlertsHour ? 1 : 0)" }

    init(role: AcademicWristRole = .student, phoneAlertsHour: Bool = false) {
        self.role = role
        self.phoneAlertsHour = phoneAlertsHour
    }

    /// Anything that is not this version's term reads as nil (the plain «open on iPhone» state), never as a guess.
    init?(term: String) {
        let parts = term.split(separator: ";").map(String.init)
        guard parts.first == Self.tag else { return nil }
        var f = AcademicWristFacts()
        for p in parts.dropFirst() {
            let kv = p.split(separator: "=", maxSplits: 1).map(String.init)
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "r": f.role = AcademicWristRole(rawValue: kv[1]) ?? .student
            case "h": f.phoneAlertsHour = kv[1] == "1"
            default: break
            }
        }
        self = f
    }
}

/// One moment as it crosses: when, whether it has a stated time, its kind, and two counts. Never a title.
struct AcademicWristDeadline: Equatable {
    enum Kind: String, Equatable, CaseIterable {
        /// A student's deadline whose type the person did not choose (or a milestone).
        case deadline
        case assignment
        case project
        case defense
        /// An instructor's: an assignment of the person's own course.
        case teach

        /// Only the words the app knows; anything else is a plain deadline, so a title can never ride in this field.
        static func known(_ raw: String?) -> Kind {
            guard let raw, let k = Kind(rawValue: raw), k != .teach else { return .deadline }
            return k
        }
    }

    var due: Date
    /// False for a date alone: the moment is the end of that day on the iPhone's calendar.
    var hasTime: Bool
    var kind: Kind
    /// A student's deliverables ready, or an instructor's submissions in. Nil when the dashboard did not say.
    var done: Int?
    /// A student's deliverables in all, or the class size of an individual assignment. Nil when not said.
    var total: Int?

    init(due: Date, hasTime: Bool, kind: Kind, done: Int? = nil, total: Int? = nil) {
        self.due = due
        self.hasTime = hasTime
        self.kind = kind
        self.done = done.map { min(max($0, 0), 9999) }
        self.total = total.map { min(max($0, 0), 9999) }
    }

    var isTeach: Bool { kind == .teach }

    /// The item's `state`: «t» or «d», then the two counts (empty when not known). At most 11 characters.
    var stateKey: String { "\(hasTime ? "t" : "d")|\(done.map(String.init) ?? "")|\(total.map(String.init) ?? "")" }

    init?(item: WatchItem) {
        let parts = item.state.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == "t" || parts[0] == "d" else { return nil }
        let kind: Kind
        if item.source.hasPrefix(AcademicWristBuilder.teachPrefix) { kind = .teach }
        else if item.source.hasPrefix(AcademicWristBuilder.deadlinePrefix) { kind = Kind.known(item.code) }
        else { return nil }
        self.init(due: item.start, hasTime: parts[0] == "t", kind: kind, done: Int(parts[1]), total: Int(parts[2]))
    }
}

// MARK: - The iPhone side

/// A row of the dashboard's `upcoming` list, reduced to what the wrist may know (the app maps `APUpcoming` onto it).
struct AcademicWristUpcoming: Equatable {
    var date: String
    /// `deadline` (a project's final date) or `milestone`.
    var type: String?
    var kind: String?
    var received: Bool
    var projectId: String?
    var done: Int?
    var total: Int?
}

/// A row of the dashboard's `liveTeaching` list (the app maps `APTeaching` onto it). The server sends no title.
struct AcademicWristTeaching: Equatable {
    var deadline: String
    var groupMode: String?
    var delivered: Int?
    var enrolled: Int?
}

enum AcademicWristBuilder {
    static let deadlinePrefix = "dl:"
    static let teachPrefix = "tc:"
    /// The dashboard sends at most 8 deadlines and 20 instructor rows; the wrist keeps as many (below the kit's 60).
    static let maxDeadlines = 8
    static let maxTeaching = 20
    /// A moment stays on the wrist this long after it falls («انتهى الموعد»), as on the Lock Screen card.
    static let linger: TimeInterval = 15 * 60

    /// The student's deadlines: a project's final date and the milestones of a project not yet handed in, minus what was handed
    /// in (the same rule as the Lock Screen card, `AcademicLiveBuild.entries`). `moment` reads a date the way the card does.
    static func deadlines(from rows: [AcademicWristUpcoming], moment: (String) -> (due: Date, hasTime: Bool)?) -> [AcademicWristDeadline] {
        let handedIn = Set(rows.filter(\.received).compactMap(\.projectId))
        return rows.prefix(60).compactMap { r -> AcademicWristDeadline? in
            let milestone = r.type == "milestone"
            guard !r.received, !(milestone && r.projectId.map(handedIn.contains) == true), let m = moment(r.date) else { return nil }
            return AcademicWristDeadline(due: m.due, hasTime: m.hasTime, kind: milestone ? .deadline : .known(r.kind),
                                         done: milestone ? nil : r.done, total: milestone ? nil : r.total)
        }
    }

    /// The instructor's moments. The class total is said only for an individual assignment (a group submits once per group) and
    /// never reads smaller than what came in.
    static func teaching(from rows: [AcademicWristTeaching], moment: (String) -> (due: Date, hasTime: Bool)?) -> [AcademicWristDeadline] {
        rows.prefix(40).compactMap { r -> AcademicWristDeadline? in
            guard let m = moment(r.deadline) else { return nil }
            let total: Int? = r.groupMode == "individual" ? r.enrolled.map { max($0, r.delivered ?? 0) } : nil
            return AcademicWristDeadline(due: m.due, hasTime: m.hasTime, kind: .teach, done: r.delivered, total: total)
        }
    }

    /// A signed-in reading. Only the role's own list crosses (a student's deadlines, or an instructor's). Moments that fell more
    /// than `linger` ago are left out; the rest go in time order.
    static func snapshot(deadlines: [AcademicWristDeadline], teaching: [AcademicWristDeadline], facts: AcademicWristFacts,
                         readAt: Date, now: Date, zone: TimeZone) -> WatchSnapshot {
        let keep = { (d: AcademicWristDeadline) in d.due > now.addingTimeInterval(-linger) }
        let teacher = facts.role == .teacher
        let student = (teacher ? [] : deadlines).filter { !$0.isTeach }.filter(keep).sorted { $0.due < $1.due }.prefix(maxDeadlines)
        let teach = (teacher ? teaching : []).filter(\.isTeach).filter(keep).sorted { $0.due < $1.due }.prefix(maxTeaching)
        func items(_ list: ArraySlice<AcademicWristDeadline>, prefix: String) -> [WatchItem] {
            list.enumerated().map { i, d in
                WatchItem(id: "\(prefix.dropLast())-\(Int(d.due.timeIntervalSince1970))-\(i + 1)",
                          source: prefix + String(format: "%02d", i + 1), title: "", code: d.isTeach ? "" : d.kind.rawValue, place: "",
                          start: d.due, end: d.due.addingTimeInterval(60), state: d.stateKey)
            }
        }
        return .make(readAt: readAt, sentAt: now, zone: zone, term: facts.term, weekend: false,
                     all: items(student, prefix: deadlinePrefix) + items(teach, prefix: teachPrefix), badge: nil)
    }
}
