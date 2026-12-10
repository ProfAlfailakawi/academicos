import Foundation

// MARK: - What the assistant may do (shared kit: copy this file as it is)
//
// Each app supplies its own allow-list of actions (words, phrases, parameters). The matcher below, and the on-device
// model when it is used (AssistantEngine.swift), can only ever pick one of those actions; every parameter is checked
// against what the app itself says is allowed (its published screens, a real time of day). Pure Foundation, so
// apple/NativeTests runs this very file.

/// Read-only answers show at once; opening a screen waits for the person's tap; a change waits for «تأكيد».
enum AssistantKind: String { case answer, open, change }

/// What a request may carry besides its action.
enum AssistantParam: String { case screen, time }

/// One allowed action, as the app supplies it.
struct AssistantAction: Identifiable, Equatable {
    let id: String
    let kind: AssistantKind
    /// The chip's label, which is also what the person's bubble shows when the chip is tapped.
    let chipArabic: String
    let chipEnglish: String
    let symbol: String
    /// Words that point at this action (Arabic, English, Gulf phrasings), each with its weight. A word may be several
    /// words long: then all of them must be there.
    let words: [String: Double]
    /// Whole phrases that choose this action outright.
    let phrases: [String]
    var params: Set<AssistantParam> = []
    /// Parameters without which the action cannot run (an «open» needs its screen, a new time needs the time).
    var requires: Set<AssistantParam> = []
    /// One line for the on-device model: what the action does (in English).
    var summary: String = ""
    /// Offered among the suggestion chips.
    var suggested = false

    func chip(english: Bool) -> String { english ? chipEnglish : chipArabic }
}

/// A screen the page published for the signed-in account. An «open» may name only these.
struct AssistantDestination: Equatable {
    let id: String
    let label: String
}

/// A choice from the allow-list with checked parameters: the only thing an engine hands to the app.
struct AssistantPlan: Equatable {
    var action: String
    var screen: String?
    var hour: Int?
    var minute: Int?

    init(action: String, screen: String? = nil, hour: Int? = nil, minute: Int? = nil) {
        self.action = action; self.screen = screen; self.hour = hour; self.minute = minute
    }
}

// MARK: - The rules (no model: always available, the same answer every time)

struct AssistantMatcher {
    let actions: [AssistantAction]
    let destinations: [AssistantDestination]
    /// The allow-list's words, stemmed once.
    private let prepared: [(action: AssistantAction, words: [([String], Double)], phrases: [String])]

    init(actions: [AssistantAction], destinations: [AssistantDestination]) {
        self.actions = actions
        self.destinations = destinations
        prepared = actions.map { a in
            (a, a.words.map { (AssistantText.stems($0.key), $0.value) }.filter { !$0.0.isEmpty },
             a.phrases.map(AssistantText.normalize).filter { !$0.isEmpty })
        }
    }

    /// The plan for what the person typed, or nil when nothing in the allow-list fits well enough.
    func plan(for text: String) -> AssistantPlan? {
        ranked(text).lazy.compactMap { self.build($0.action, text: text) }.first
    }

    /// Every action that the text points at, the strongest first (ties keep the allow-list's order).
    func ranked(_ text: String) -> [(action: AssistantAction, score: Double)] {
        let normalized = " " + AssistantText.normalize(text) + " "
        let stems = AssistantText.stems(text)
        guard !stems.isEmpty || normalized.count > 2 else { return [] }
        let named = screen(in: stems)
        let timed = AssistantText.time(in: text) != nil
        var out: [(action: AssistantAction, score: Double, order: Int)] = []
        for (i, p) in prepared.enumerated() {
            var score = 0.0
            for (keys, weight) in p.words where keys.allSatisfy({ k in stems.contains { AssistantText.similar($0, k) } }) {
                score += weight
            }
            for phrase in p.phrases where normalized.contains(" " + phrase + " ") { score += 3 }
            // A screen named in the text is what an «open» needs: «التقويم» alone opens the calendar, and «افتح التقويم»
            // (the action's own word with a screen) is an explicit request that outweighs an answer about that screen.
            if p.action.requires.contains(.screen), named != nil { score += score > 0 ? 4 : 1 }
            // A time of day helps an action that needs one, but only when its own words are there too.
            if p.action.requires.contains(.time), timed, score > 0 { score += 1 }
            if score >= 1 { out.append((p.action, score, i)) }
        }
        return out.sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }.map { ($0.action, $0.score) }
    }

    /// The action with its parameters read from the text, or nil when a required one is missing.
    func build(_ action: AssistantAction, text: String) -> AssistantPlan? {
        var plan = AssistantPlan(action: action.id)
        if action.params.contains(.screen) { plan.screen = screen(in: AssistantText.stems(text))?.id }
        if action.params.contains(.time), let t = AssistantText.time(in: text) { plan.hour = t.hour; plan.minute = t.minute }
        return validate(plan)
    }

    /// The screen the text names: the published screen sharing the largest part of its name with the text.
    func screen(in stems: [String]) -> AssistantDestination? {
        var best: (AssistantDestination, Double)?
        for d in destinations {
            let label = AssistantText.stems(d.label)
            guard !label.isEmpty else { continue }
            let hits = label.filter { l in stems.contains { AssistantText.similar($0, l) } }.count
            guard hits > 0 else { continue }
            let score = Double(hits) / Double(label.count) + Double(hits) * 0.01
            if best == nil || score > best!.1 { best = (d, score) }
        }
        guard let best, best.1 >= 0.5 else { return nil }
        return best.0
    }

    /// The last word on any plan, whoever made it (the rules or the on-device model): an action of this allow-list, a screen
    /// this account has, a real time of day. Anything else is dropped; an action missing a required parameter is refused.
    func validate(_ raw: AssistantPlan) -> AssistantPlan? {
        guard let action = actions.first(where: { $0.id == raw.action }) else { return nil }
        var plan = AssistantPlan(action: action.id)
        if action.params.contains(.screen), let s = raw.screen {
            guard destinations.contains(where: { $0.id == s }) else { return nil }
            plan.screen = s
        }
        if action.params.contains(.time), let h = raw.hour {
            let m = raw.minute ?? 0
            guard (0...23).contains(h), (0...59).contains(m) else { return nil }
            plan.hour = h; plan.minute = m
        }
        if action.requires.contains(.screen), plan.screen == nil { return nil }
        if action.requires.contains(.time), plan.hour == nil { return nil }
        return plan
    }
}

// MARK: - Cards (what the sheet shows: built by the app from its own data, never from model text)

/// Where a card's button leads. A destination is one the page published; a page is a route the app built itself.
enum AssistantTarget: Equatable {
    case destination(String)
    case page(String)
    case search
}

enum AssistantTone: Equatable { case neutral, done, warning, problem }

struct AssistantRow: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var detail: String
    var target: AssistantTarget?
}

struct AssistantLink: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var target: AssistantTarget
}

struct AssistantCard: Identifiable, Equatable {
    let id = UUID()
    var symbol: String
    var title: String
    var text: String
    var rows: [AssistantRow] = []
    var links: [AssistantLink] = []
    /// A change waiting for the person: «تأكيد» runs exactly this plan, «إلغاء» drops it. Nothing runs before that.
    var confirm: AssistantPlan?
    var tone: AssistantTone = .neutral
}

// MARK: - The morning brief's time (a choice kept on this device)

struct AssistantBriefSettings: Equatable {
    var enabled = false
    var hour = 7
    var minute = 0

    static let enabledKey = "assistant.brief.enabled"
    static let hourKey = "assistant.brief.hour"
    static let minuteKey = "assistant.brief.minute"

    static func load(_ d: UserDefaults = .standard) -> AssistantBriefSettings {
        var s = AssistantBriefSettings()
        s.enabled = d.bool(forKey: enabledKey)
        if let h = d.object(forKey: hourKey) as? Int, (0...23).contains(h) { s.hour = h }
        if let m = d.object(forKey: minuteKey) as? Int, (0...59).contains(m) { s.minute = m }
        return s
    }

    func save(_ d: UserDefaults = .standard) {
        d.set(enabled, forKey: Self.enabledKey)
        d.set(hour, forKey: Self.hourKey)
        d.set(minute, forKey: Self.minuteKey)
    }

    /// The next `count` moments the brief is due, from `now` on: today's if it is still ahead, then one per day.
    func fireDates(from now: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        let today = calendar.startOfDay(for: now)
        var out: [Date] = []
        var day = 0
        while out.count < count && day < count + 2 {
            if let d = calendar.date(byAdding: .day, value: day, to: today),
               let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: d), fire > now {
                out.append(fire)
            }
            day += 1
        }
        return out
    }
}
