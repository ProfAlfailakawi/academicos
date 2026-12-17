import Foundation

// MARK: - AcademicOS on the calm charter (Live Activity phase 9, plan section 6.10)
//
// Pure rules, shared by the app and the unit tests (Foundation and the kit's calm rules only: no UIKit, no ActivityKit).
//
// Two kinds of card, one card per person on a device:
//  - `deadline` (a student's): the next submission, counted down with the system's own timer; «3 of 5 ready» when the project lists
//    deliverables. The one decisive moment is «one hour left» on a deadline with a stated time (the server says it once, with a
//    banner; the sound only outside quiet hours and only when alerts are on).
//  - `teach` (an instructor's): the next assignment deadline of the person's own courses, with «12 of 40 in» (a class total only for an
//    individual assignment; a group assignment is a count alone). Never says a name, a grade or a title.
// The sooner moment is the card; the other is the chip «و1 غيرها» and starts when the card ends. A running card follows its own kind.
// The person's choices (a kind off, the alert switch, quiet hours) travel to the server (`off`, `alerts`, `quiet`, `tz`), which
// honours them when the app is closed. Hide is remembered per moment; the third hide of a kind asks once. Counters stay on the phone.
// See apple/LIVE_ACTIVITY.md.

enum AcademicCardKinds {
    static let deadline = "deadline"
    static let teach = "teach"
    static let all: Set<String> = [deadline, teach]
    /// The kinds that may make a sound at their decisive moment (only a student's one hour).
    static let withAlert: Set<String> = [deadline]

    /// What a signed-in role can receive: a student's own deadline, a faculty member's students' deadline.
    static func of(role: String?) -> [String] {
        let students = ["student", "student_group_leader"]
        let faculty = ["professor", "course_coordinator", "department_admin", "college_admin", "university_admin", "admin", "superadmin", "root_owner"]
        guard let role else { return [deadline, teach] }
        if students.contains(role) { return [deadline] }
        return faculty.contains(role) ? [teach] : [deadline, teach]
    }
}

enum AcademicCardRules {
    /// A card's key: one per kind. The student's keeps the key it has always had, so a card from an older build is still «its» card.
    static func cardKey(kind: String) -> String { kind == AcademicCardKinds.teach ? "academic.teach" : AcademicLiveRules.cardKey }
    static func kind(forCardKey key: String) -> String { key == cardKey(kind: AcademicCardKinds.teach) ? AcademicCardKinds.teach : AcademicCardKinds.deadline }
    static func kind(of state: AcademicLiveState) -> String { state.isTeach ? AcademicCardKinds.teach : AcademicCardKinds.deadline }

    /// The written order: both end soonest-first; at the same second the student's own deadline comes first (rank 0).
    static func candidate(_ state: AcademicLiveState) -> LiveCandidate {
        let kind = kind(of: state)
        return LiveCandidate(key: cardKey(kind: kind), kind: kind, priority: .endsSoonest, endsAt: state.due,
                             rank: kind == AcademicCardKinds.teach ? 1 : 0, tiebreak: state.key, eventKey: state.key)
    }

    /// The one pick, from the moments the person's screen holds: what they switched off, stopped, or hid never competes.
    static func pick(_ states: [AcademicLiveState], hide: LiveHideMemory, settings: LiveCalmSettings) -> LivePick {
        LivePriorityEngine.pick(states.map(candidate), hide: hide, settings: settings)
    }

    /// The kinds the person has turned off in the control centre or stopped with their answer (a hide of one moment is not this).
    static func kindsOff(hide: LiveHideMemory, settings: LiveCalmSettings) -> [String] {
        AcademicCardKinds.all.sorted().filter { !settings.cardAllowed(kind: $0) || hide.stopped.contains($0) }
    }

    // MARK: What the phone tells the server

    /// The same keys the server's `parseCalm` reads (pinned by tests/academic-live-calm.test.ts). Always every key, so a choice taken
    /// back clears the server's copy: `quiet` is «start-end» in minutes since local midnight, or «off»; `off` the kinds switched off.
    static func wire(_ settings: LiveCalmSettings, hide: LiveHideMemory, timeZone: TimeZone = .current, now: Date = Date()) -> [String: String] {
        let q = settings.quiet
        let window = q.enabled && q.startMinute != q.endMinute ? "\(normal(q.startMinute))-\(normal(q.endMinute))" : "off"
        return ["quiet": window, "tz": String(timeZone.secondsFromGMT(for: now) / 60),
                "alerts": settings.alertsAllowed(kind: AcademicCardKinds.deadline) ? "1" : "0",
                "off": kindsOff(hide: hide, settings: settings).joined(separator: ",")]
    }
    private static func normal(_ minute: Int) -> Int { ((minute % 1440) + 1440) % 1440 }

    /// The alert at the decisive moment, by the kit's verdict (the app's own updates use it; the server applies the same rule).
    static func alertVerdict(settings: LiveCalmSettings, now: Date, calendar: Calendar = .current) -> LiveAlertVerdict {
        LiveAlertPolicy.verdict(decisive: true, kindAlertsOn: settings.alertsAllowed(kind: AcademicCardKinds.deadline),
                                quiet: settings.quiet, now: now, calendar: calendar)
    }
}

/// A list read from the person's own screen must not write older counts over what a server push already said.
enum AcademicLiveCounts {
    /// A reading this old may have been overtaken by a push.
    static let trustFor: TimeInterval = 120

    /// `listed` is the state the screen's list builds; `current` the card as it is now. The same moment, and a reading older than
    /// `trustFor`: the card's own counts stay. Anything else: the list as it is.
    static func merge(listed: AcademicLiveState, current: AcademicLiveState?, readAge: TimeInterval) -> AcademicLiveState {
        guard let current, current.key == listed.key, readAge > trustFor else { return listed }
        var out = listed
        out.done = current.done
        out.total = current.total
        out.waiting = current.waiting
        out.others = current.others
        return out
    }
}

enum AcademicCardWords {
    static func pick(_ english: Bool, _ ar: String, _ en: String) -> String { english ? en : ar }

    /// The one question after the third hide of a kind (the kit allows exactly one per kind, ever).
    static func stopQuestion(kind: String, english: Bool) -> (text: String, stop: String, keep: String) {
        let teach = kind == AcademicCardKinds.teach
        return (teach ? pick(english, "أخفيت بطاقة «موعد تسليم طلابك» أكثر من مرة. هل نوقفها؟", "You have hidden the students' deadline card a few times. Turn it off?")
                      : pick(english, "أخفيت بطاقة «موعد التسليم» أكثر من مرة. هل نوقفها؟", "You have hidden the deadline card a few times. Turn it off?"),
                pick(english, "أوقفها", "Turn off"), pick(english, "أبقِها", "Keep it"))
    }

    static func kindTitle(_ kind: String, english: Bool) -> String {
        kind == AcademicCardKinds.teach ? pick(english, "موعد تسليم طلابك", "Your students' deadline") : pick(english, "موعد التسليم", "Submission deadline")
    }
    static func kindDetail(_ kind: String, english: Bool) -> String {
        kind == AcademicCardKinds.teach
            ? pick(english, "في ساعاتها الأخيرة: كم سلّم من طلابك. بلا أسماء ولا درجات.", "In its last hours: how many of your students have submitted. No names, no grades.")
            : pick(english, "تظهر قبل موعد تسليمك بسبع ساعات وتنتهي عند التسليم.", "Appears seven hours before your deadline and goes when you hand in.")
    }
    static func settingsRowTitle(english: Bool) -> String { pick(english, "شاشة القفل", "Lock Screen") }

    static func summary(kinds: [String], english: Bool) -> String {
        switch kinds {
        case [AcademicCardKinds.deadline]:
            return pick(english, "قبل موعد تسليمك بسبع ساعات يظهر العدّاد، ويختفي حين تسلّم.",
                        "Seven hours before your deadline a countdown appears, and goes when you hand in.")
        case [AcademicCardKinds.teach]:
            return pick(english, "في الساعات الأخيرة قبل موعد طلابك يظهر كم سلّم منهم.",
                        "In the last hours before your students' deadline it shows how many have submitted.")
        default:
            return pick(english, "قبل موعد التسليم بسبع ساعات تظهر بطاقة بالعدّاد، ثم تختفي.",
                        "Seven hours before a deadline a countdown card appears, then goes.")
        }
    }
    static func privacy(kinds: [String], english: Bool) -> String {
        let card = pick(english, "لا أسماء ولا مواد ولا درجات على البطاقة.", "No names, courses or grades on the card.")
        guard kinds.contains(AcademicCardKinds.deadline) else { return card }
        // These two also rule the ordinary notification's sound, so the page says it.
        return card + " " + pick(english, "الصوت وساعات الهدوء يشملان إشعارات هذا الجهاز أيضاً.",
                                 "Sound and quiet hours also apply to this device's notifications.")
    }
}

// MARK: - What the phone remembers (pure, so it is tested: relaunch, hide, the one question, the counters)

/// The calm charter's memory for AcademicOS's two kinds: the person's switches, the hidden moments, the counters, the moment last
/// seen per kind, and one question waiting to be asked. Small JSON in UserDefaults through the kit's `LiveCalmStore`; a new
/// `AcademicCalmBook` over the same defaults is a relaunch. One writer, on the main actor (the app's `AcademicCalm`).
struct AcademicCalmBook {
    let store: LiveCalmStore
    init(store: LiveCalmStore) { self.store = store }

    var settings: LiveCalmSettings {
        get { store.load("settings", default: LiveCalmSettings()) }
        nonmutating set { store.save(newValue, "settings") }
    }
    var hideMemory: LiveHideMemory {
        get { store.load("hide", default: LiveHideMemory()) }
        nonmutating set { store.save(newValue, "hide") }
    }
    var metrics: LiveMetrics {
        get { store.load("metrics", default: LiveMetrics()) }
        nonmutating set { store.save(newValue, "metrics") }
    }

    private func text(_ name: String) -> String? { store.defaults.string(forKey: "\(store.prefix).calm.\(name)") }
    private func set(_ name: String, _ value: String?) {
        let key = "\(store.prefix).calm.\(name)"
        if let value { store.defaults.set(value, forKey: key) } else { store.defaults.removeObject(forKey: key) }
    }

    /// The key of the moment the card of this kind last showed (for a hide that arrives without a card).
    func lastKey(kind: String) -> String? { text("last.\(kind)") }
    private func counted(kind: String) -> String? { text("counted.\(kind)") }

    /// One question waits to be asked (the third hide came while the app was not in front): the kind it is about.
    var askPendingKind: String? {
        get { text("askPending") }
        nonmutating set { set("askPending", newValue) }
    }

    func record(_ event: LiveMetrics.Event, kind: String) {
        var m = metrics
        m.record(event, kind: kind, allowed: AcademicCardKinds.all)
        metrics = m
    }

    /// The card is on the Lock Screen for this moment (the app started it, or the server did): counted once, remembered.
    func seen(_ state: AcademicLiveState) {
        let kind = AcademicCardRules.kind(of: state)
        set("last.\(kind)", state.key)
        guard counted(kind: kind) != state.key else { return }
        set("counted.\(kind)", state.key)
        record(.shown, kind: kind)
    }

    /// «إخفاء» or a swipe of the card of `kind` (the moment last seen when `key` is nil). The third hide of the kind arms the question.
    @discardableResult
    func hide(kind: String, key: String? = nil, now: Date = Date()) -> LiveHideOutcome {
        guard let key = key ?? lastKey(kind: kind) else { return .ignored }
        var memory = hideMemory
        let outcome = memory.hide(eventKey: key, kind: kind, now: now)
        hideMemory = memory
        guard outcome != .alreadyHidden, outcome != .ignored else { return outcome }
        record(.hidden, kind: kind)
        if case .askToStop = outcome { askPendingKind = kind }
        return outcome
    }

    /// The answer to the one question. «Stop» also switches the kind off on the settings page, so the page never shows a card as on
    /// that is not coming back.
    func answer(kind: String, stop: Bool) {
        askPendingKind = nil
        var memory = hideMemory
        memory.answerStop(kind: kind, stop: stop)
        hideMemory = memory
        if stop {
            var s = settings
            s.setCard(kind, on: false)
            settings = s
        }
    }

    /// The card switches as stored (the main switch aside).
    var switches: [String: Bool] {
        let off = settings.disabledCards
        return Dictionary(uniqueKeysWithValues: AcademicCardKinds.all.map { ($0, !off.contains($0)) })
    }

    /// What the «شاشة القفل» page shows to a role that receives `kinds`: with all of them off, the main switch is off.
    func screen(kinds: [String]) -> LiveCalmSettings {
        var s = settings
        if kinds.allSatisfy(s.disabledCards.contains) { s.allOff = true }
        return s
    }

    /// The page saved an edit. The main switch going on with every kind of the role off brings them back.
    @discardableResult
    func saveScreen(_ edited: LiveCalmSettings, kinds: [String], switchesSeen: [String: Bool]) -> [String: Bool] {
        var next = edited
        if screen(kinds: kinds).allOff, !next.allOff, kinds.allSatisfy(next.disabledCards.contains) {
            for kind in kinds { next.setCard(kind, on: true) }
        }
        return saveEdit(next, switchesSeen: switchesSeen)
    }

    /// The settings page saved an edit. `switchesSeen`: the card switches as the page last showed them. An edit that did not touch a
    /// switch leaves the stored one alone, so a «stop» answered meanwhile stands; only a switch going from off to on takes a «stop»
    /// back. Returns the switches as now stored.
    @discardableResult
    func saveEdit(_ edited: LiveCalmSettings, switchesSeen: [String: Bool]) -> [String: Bool] {
        var next = edited
        var turnedOnKinds: [String] = []
        // The switches are compared without the main one, which never changes them: off then on restores them.
        for kind in AcademicCardKinds.all {
            let before = !settings.disabledCards.contains(kind)
            if !edited.disabledCards.contains(kind) == (switchesSeen[kind] ?? before) { next.setCard(kind, on: before) }
            if !before && !next.disabledCards.contains(kind) { turnedOnKinds.append(kind) }
        }
        settings = next
        for kind in turnedOnKinds { turnedOn(kind: kind) }
        return switches
    }

    /// The control centre turned a kind back on: a «stop» once answered is taken back too.
    func turnedOn(kind: String) {
        var s = settings
        if s.disabledCards.contains(kind) { s.setCard(kind, on: true); settings = s }
        var memory = hideMemory
        guard memory.stopped.contains(kind) else { return }
        memory.resume(kind: kind)
        hideMemory = memory
    }
}
