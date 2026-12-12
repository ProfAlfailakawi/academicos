import Foundation

// MARK: - What the widgets show (a reading of what the person's own screens already show)
//
// Written by the app, read by the widget extension. It holds no token, cookie or password, and no names:
// counts and a short line only (a Lock Screen is a poor place for anything more). Foundation only, so tests run it.

struct AcademicBriefing: Codable, Equatable {
    var account: String
    var role: String
    var updatedAt: Date
    /// The one line that matters now, and the quieter line under it (already in the person's language).
    var headline: String
    var detail: String
    /// Up to two numbers with their labels.
    var primary: Int
    var primaryLabel: String
    var secondary: Int
    var secondaryLabel: String
    /// Destination the widget opens (`academicos://open/<id>`).
    var destination: String
    /// The language the lines were written in: the widget lays itself out the same way.
    var arabic: Bool

    init(account: String, role: String, updatedAt: Date, headline: String, detail: String, primary: Int, primaryLabel: String,
         secondary: Int, secondaryLabel: String, destination: String, arabic: Bool) {
        self.account = account; self.role = role; self.updatedAt = updatedAt; self.headline = headline; self.detail = detail
        self.primary = primary; self.primaryLabel = primaryLabel; self.secondary = secondary; self.secondaryLabel = secondaryLabel
        self.destination = destination; self.arabic = arabic
    }

    /// A newer app may add fields and an older widget must still read it: everything has a fallback.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        account = (try? c.decode(String.self, forKey: .account)) ?? ""
        role = (try? c.decode(String.self, forKey: .role)) ?? ""
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date(timeIntervalSince1970: 0)
        headline = (try? c.decode(String.self, forKey: .headline)) ?? ""
        detail = (try? c.decode(String.self, forKey: .detail)) ?? ""
        primary = (try? c.decode(Int.self, forKey: .primary)) ?? 0
        primaryLabel = (try? c.decode(String.self, forKey: .primaryLabel)) ?? ""
        secondary = (try? c.decode(Int.self, forKey: .secondary)) ?? 0
        secondaryLabel = (try? c.decode(String.self, forKey: .secondaryLabel)) ?? ""
        destination = (try? c.decode(String.self, forKey: .destination)) ?? ""
        arabic = (try? c.decode(Bool.self, forKey: .arabic)) ?? true
    }
    enum Keys: String, CodingKey { case account, role, updatedAt, headline, detail, primary, primaryLabel, secondary, secondaryLabel, destination, arabic }
}

enum AcademicLink {
    static let scheme = "academicos"
    /// A destination id can hold «/», «:» or «?»: it travels percent-encoded so the URL always parses and round-trips.
    static func url(_ destination: String) -> URL {
        let safe = destination.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        return URL(string: "\(scheme)://open/\(safe)") ?? URL(string: "\(scheme)://open")!
    }
    /// `academicos://open/<id>` -> `<id>`; nothing for any other shape.
    static func destination(from url: URL) -> String? {
        guard url.scheme == scheme, url.host == "open" else { return nil }
        let raw = url.path.hasPrefix("/") ? String(url.path.dropFirst()) : url.path
        return raw.isEmpty ? nil : raw
    }
    /// Only destinations this app knows; a link can never name anything else.
    static func allowed(_ id: String, among known: [String]) -> String? { known.contains(id) ? id : nil }
}

// MARK: - The account's sections, for Shortcuts and Siri (App Intents)

/// A section the page published for the signed-in account (its dock), kept so Shortcuts can offer it. Signing out empties it.
struct AcademicDestinationItem: Codable, Equatable, Hashable {
    var id: String
    var label: String
    var symbol: String
}

enum AcademicDestinationStore {
    static let key = "academic.intents.destinations"
    static func save(_ list: [AcademicDestinationItem], in defaults: UserDefaults = .standard) {
        if list.isEmpty { defaults.removeObject(forKey: key); return }
        defaults.set(try? JSONEncoder().encode(list), forKey: key)
    }
    static func load(from defaults: UserDefaults = .standard) -> [AcademicDestinationItem] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([AcademicDestinationItem].self, from: data)) ?? []
    }
    /// Case- and diacritic-insensitive match on the section's name.
    static func matching(_ text: String, in list: [AcademicDestinationItem]) -> [AcademicDestinationItem] {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return list }
        return list.filter { $0.label.range(of: t, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}

// MARK: - Quick actions (interactive widget, Control Center, Siri, Mac menu bar)

/// The sections the quick actions open. The shell still checks each against the account's own dock, so a section the
/// person's role does not have simply opens the app. Never the plans/pricing page. Foundation only, so tests run it.
enum AcademicQuickOpen {
    static let notifications = "/app/notifications"
    static let calendar = "/app/calendar"
    static let projects = "/app/projects"
    static let upload = "/app/upload"
    /// Not a section: the assistant sheet (Siri, Shortcuts, the Control, `academicos://open/__assistant`). Same value as
    /// ShellScript.assistantID; the app opens the sheet for it and never hands it to the page.
    static let assistant = "__assistant"

    /// «ما يحتاجني»: where the widget's reading points (the notices), else the notices.
    static func destination(_ b: AcademicBriefing?) -> String {
        guard let b, !b.account.isEmpty, !b.destination.isEmpty else { return notifications }
        return b.destination
    }

    static func label(_ id: String, arabic: Bool = true) -> String {
        switch id {
        case calendar: return arabic ? "المواعيد" : "Deadlines"
        case projects: return arabic ? "مشاريعي" : "Projects"
        case upload: return arabic ? "حلّل واجبًا" : "Analyze"
        default: return arabic ? "ما يحتاجني" : "Needs me"
        }
    }

    static func symbol(_ id: String) -> String {
        switch id {
        case calendar: return "calendar"
        case projects: return "folder"
        case upload: return "plus.circle"
        default: return "bell.badge"
        }
    }

    /// The menu bar's count: items that need the person. Nil when there are none.
    static func badge(_ b: AcademicBriefing?) -> Int? {
        guard let b, !b.account.isEmpty, b.primary > 0 else { return nil }
        return b.primary
    }
}

// MARK: - «إخفاء» on the deadline Live Activity

/// The card's «إخفاء» ends it; the app does not start it again for the same deadline. A different deadline (or none) clears
/// the memory. Foundation only, so tests run it.
enum AcademicLiveDismissal {
    static let key = "academic.live.hiddenDue"

    static func token(_ due: Date) -> String { String(Int(due.timeIntervalSince1970)) }
    /// The key of the moment a state is about: «t» first for an instructor's.
    static func token(_ state: AcademicLiveState) -> String { state.key }

    /// Signed out or another account: nothing hidden by the last person carries over.
    static func clear(_ defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    static func decide(_ state: AcademicLiveState?, hidden: String?) -> (show: Bool, hidden: String?) {
        guard let state else { return (false, nil) }
        if let hidden, hidden == state.key { return (false, hidden) }
        return (true, nil)
    }
}
