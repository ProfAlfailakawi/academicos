import Foundation

// MARK: - The wrist's words (أكاديمك / AcademicOS)
//
// Arabic first, with English; short lines for a glance; Latin digits. Everything here is a fixed word or a number: no project
// or assignment title, no course, no name, no grade, no message. The kind words are the Lock Screen card's own
// (`AcademicLiveKind.label`): واجب / مشروع / مناقشة, else «موعد تسليم»; an instructor's is «موعد تسليم طلابك».

struct AcademicWristText {
    let arabic: Bool

    static var current: AcademicWristText { AcademicWristText(arabic: WatchKitWords.isArabic()) }

    var appName: String { arabic ? "أكاديمك" : "AcademicOS" }

    var kit: WatchKitWords {
        WatchKitWords(arabic: arabic, appName: appName, nothingToday: nothingAhead, nothingShort: nothingShort,
                      dayDone: allPassed, holiday: arabic ? "عطلة" : "It's a day off")
    }

    // MARK: The states

    var nothingAhead: String { arabic ? "لا مواعيد قريبة" : "No deadlines ahead" }
    var nothingShort: String { arabic ? "لا مواعيد" : "No deadlines" }
    var allPassed: String { arabic ? "مرّت مواعيدك المعروفة" : "Your known deadlines have passed" }
    var allPassedDetail: String { arabic ? "افتح أكاديمك على الآيفون لتصل الجديدة." : "Open AcademicOS on your iPhone for new ones." }
    var waiting: String { arabic ? "افتح أكاديمك على الآيفون" : "Open AcademicOS on your iPhone" }
    var waitingDetail: String { arabic ? "تصل مواعيدك إلى الساعة بعد أول فتح." : "Your deadlines come over after you open it once." }
    var stale: String { arabic ? "قراءة قديمة" : "An old reading" }
    var staleDetail: String { arabic ? "افتح أكاديمك على الآيفون لتصل قراءة جديدة." : "Open AcademicOS on your iPhone for a new reading." }
    var signIn: String { kit.signIn }
    var openPhoneShort: String { kit.openPhoneShort }
    func lastUpdate(_ when: String) -> String { kit.lastUpdate(when) }

    func card(for day: WatchDay, now: Date, zone: TimeZone) -> WatchKitWords.Lines? {
        switch day {
        case .waiting: return .init(title: waiting, detail: waitingDetail, footnote: nil)
        case .stale(let read): return .init(title: stale, detail: staleDetail, footnote: lastUpdate(kit.when(read, now: now, zone: zone)))
        case .finished: return .init(title: allPassed, detail: allPassedDetail, footnote: nil)
        default: return kit.card(for: day, now: now, zone: zone)
        }
    }

    func shortLine(for day: WatchDay) -> String {
        switch day {
        case .waiting, .stale, .partial, .finished: return openPhoneShort
        default: return kit.shortLine(for: day)
        }
    }

    // MARK: A moment

    /// «واجب» / «مشروع» / «مناقشة» / «موعد تسليم» / «موعد تسليم طلابك».
    func title(_ kind: AcademicWristDeadline.Kind) -> String {
        switch kind {
        case .assignment: return arabic ? "واجب" : "Assignment"
        case .project: return arabic ? "مشروع" : "Project"
        case .defense: return arabic ? "مناقشة" : "Defense"
        case .teach: return arabic ? "موعد تسليم طلابك" : "Your students' deadline"
        case .deadline: return arabic ? "موعد تسليم" : "Deadline"
        }
    }

    /// A short word for the circle and the corner.
    func short(_ kind: AcademicWristDeadline.Kind) -> String {
        switch kind {
        case .teach: return arabic ? "طلابك" : "Class"
        case .defense: return arabic ? "مناقشة" : "Defense"
        default: return arabic ? "تسليم" : "Due"
        }
    }

    var ended: String { arabic ? "انتهى الموعد" : "Deadline passed" }
    var dueIn: String { arabic ? "يحين بعد" : "Due in" }
    var defenseToday: String { arabic ? "مناقشتك اليوم" : "Your defense is today" }
    var nextThree: String { arabic ? "المواعيد القادمة" : "Coming up" }
    var endOfDay: String { arabic ? "نهاية اليوم" : "End of day" }

    /// When it falls, on the reading's own clock: «اليوم 14:00», «غداً · نهاية اليوم», «الأحد 09:00», «بعد 12 يومًا».
    func due(_ d: AcademicWristDeadline, now: Date, zone: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d.due)).day ?? 0
        if days >= 7 { return inDays(days) }
        let when = kit.when(d.due, now: now, zone: zone)
        guard !d.hasTime else { return when }
        // A date alone: the day's word and «نهاية اليوم», never the 23:59 the moment is stored at.
        let day = when.split(separator: " ").dropLast().joined(separator: " ")
        return "\(day) · \(endOfDay)"
    }

    /// «بعد 12 يومًا» / "in 12 days" (Latin digits, Arabic plurals counted).
    func inDays(_ n: Int) -> String {
        if !arabic { return n == 1 ? "in 1 day" : "in \(n) days" }
        switch n {
        case 1: return "بعد يوم"
        case 2: return "بعد يومين"
        case 3...10: return "بعد \(n) أيام"
        default: return "بعد \(n) يومًا"
        }
    }

    /// «و2 غيرها هذا الأسبوع» / "+2 more this week".
    func others(_ n: Int) -> String? {
        guard n > 0 else { return nil }
        if !arabic { return "+\(n) more this week" }
        switch n {
        case 1: return "وموعد آخر هذا الأسبوع"
        case 2: return "وموعدان آخران هذا الأسبوع"
        case 3...10: return "و\(n) مواعيد أخرى هذا الأسبوع"
        default: return "و\(n) موعدًا آخر هذا الأسبوع"
        }
    }

    // MARK: Counts

    /// A student's deliverables: «الجاهز 3 من 5» / "3 of 5 ready".
    func ready(_ p: WatchGroupProgress) -> String { arabic ? "الجاهز \(p.done) من \(p.total)" : "\(p.done) of \(p.total) ready" }

    /// An instructor's class: «سلّم 12 من 40» / "12 of 40 in".
    func submitted(_ p: WatchGroupProgress) -> String { arabic ? "سلّم \(p.done) من \(p.total)" : "\(p.done) of \(p.total) in" }

    /// A group assignment, or no class total: «لا تسليمات بعد» / «تسليم واحد» / «تسليمان» / «5 تسليمات» / «12 تسليمًا».
    func submissions(_ n: Int) -> String {
        if !arabic { return n == 0 ? "No submissions yet" : "\(n) submitted" }
        switch n {
        case ...0: return "لا تسليمات بعد"
        case 1: return "تسليم واحد"
        case 2: return "تسليمان"
        case 3...10: return "\(n) تسليمات"
        default: return "\(n) تسليمًا"
        }
    }

    /// The count line of a moment, if it has one.
    func count(_ d: AcademicWristDeadline) -> String? {
        if let p = d.progress { return d.isTeach ? submitted(p) : ready(p) }
        if d.isTeach, let n = d.done { return submissions(n) }
        return nil
    }

    /// The face's number: «12/40», «12», «3/5».
    func countShort(_ d: AcademicWristDeadline) -> String? {
        if let p = d.progress { return "\(p.done)/\(p.total)" }
        if d.isTeach, let n = d.done { return String(n) }
        return nil
    }

    // MARK: Widget gallery

    var faceName: String { arabic ? "أقرب موعد" : "Next deadline" }
    var faceDescription: String { arabic ? "أقرب موعد تسليم بعدّاد، أو تسليمات طلابك." : "Your next deadline with a countdown, or your students' submissions." }
    var stackName: String { arabic ? "مواعيدي" : "My deadlines" }
    var stackDescription: String { arabic ? "تصعد في المجموعة الذكية قبل موعدك ويوم مناقشتك." : "Rises in the Smart Stack before a deadline and on your defense day." }
}
