import SwiftUI
import AppKit
import WebKit
import Combine
@preconcurrency import CoreSpotlight

// MARK: - The Mac shell's model
//
// The same contract as the iOS shell (NativeShell.swift), on AppKit: one web view holds the page and its session;
// the page publishes the signed-in account's own destinations and the Mac window shows them as a sidebar, a menu
// and ⌘1…⌘9. Choosing one presses the page's own control. Roles, routes and rules stay in the web app and the server.

@MainActor
final class ShellModel: ObservableObject {
    static let shared = ShellModel()

    /// The web container (the page, its session, uploads, downloads, printing, child windows).
    let bridge = MacWebHost()

    @Published private(set) var destinations: [ShellNavItem] = []
    @Published private(set) var active: String?
    @Published private(set) var canSearch = false
    @Published var pageReady = false
    @Published private(set) var english = false
    @Published var request: ShellRequest?
    /// «المظهر» as the page (or the Mac settings) last said it: auto / light / dark.
    @Published private(set) var themePref: String

    private static let themeKey = "mac.theme.pref"
    private static let themePendingKey = "mac.theme.pending"
    private var pending: [() -> Void] = []

    var signedIn: Bool { !destinations.isEmpty }

    init() {
        themePref = MacTheme.normalize(UserDefaults.standard.string(forKey: Self.themeKey))
    }

    /// Called once the app has a window: the theme of the last run, before the page says anything.
    func start() {
        applyAppearance(themePref)
        bridge.start()
    }

    func grouped(_ list: [ShellNavItem]) -> [(title: String, items: [ShellNavItem])] {
        var out: [(title: String, items: [ShellNavItem])] = []
        for item in list {
            if let i = out.firstIndex(where: { $0.title == item.group }) { out[i].items.append(item) }
            else { out.append((item.group, [item])) }
        }
        return out
    }

    func label(for id: String?) -> String {
        guard let id else { return ShellBrand.name }
        if id == ShellScript.accountID { return ShellText.account }
        if id == ShellScript.searchID { return ShellText.search }
        return destinations.first { $0.id == id }?.label ?? ShellBrand.name
    }

    /// The Mac window always has its own sidebar once someone is signed in, so the page hides its own.
    var placement: ShellPlacement = .bare {
        didSet { if placement != oldValue { pushPlacement() } }
    }

    // MARK: Web → native

    func receive(_ body: Any) {
        guard let dict = body as? [String: Any] else { return }
        if (dict["kind"] as? String) == "ready" {
            if !pageReady { pageReady = true }
            pushPendingTheme()
            syncSplitSearch(force: true)
            return
        }
        AcademicNative.shared.receive(dict["data"])
        let wasSignedIn = signedIn
        let pageEnglish = ((dict["lang"] as? String) ?? "").lowercased().hasPrefix("en")
        if pageEnglish != english {
            ShellText.english = pageEnglish
            english = pageEnglish
        }
        let list: [ShellNavItem] = (dict["dock"] as? [[String: Any]] ?? []).compactMap { d in
            guard let id = d["id"] as? String, !id.isEmpty else { return nil }
            return ShellNavItem(id: id, label: (d["label"] as? String) ?? id, badge: (d["badge"] as? Int) ?? 0,
                                symbol: (d["symbol"] as? String) ?? "square.grid.2x2",
                                tab: (d["tab"] as? Bool) ?? false, group: (d["group"] as? String) ?? "")
        }
        // A choice made in the Mac settings while the page could not hear it is told first; until then the page's
        // older answer must not undo it.
        if UserDefaults.standard.string(forKey: Self.themePendingKey) == nil {
            adoptTheme(dict["themePref"] as? String)
        }
        let search = (dict["search"] as? Bool) ?? false
        if search != canSearch { canSearch = search }
        if list != destinations { destinations = list }
        let a = dict["active"] as? String
        if a != active { active = a }
        placement = signedIn ? .split : .bare
        syncSplitSearch()
        if !wasSignedIn && signedIn {
            pageReady = true
            let queue = pending
            pending = []
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { queue.forEach { $0() } }
        }
    }

    /// The window toolbar's «بحث» (shown whenever search is offered, beside the signed-in sidebar) stands in for
    /// the page header's copy: one search per screen (html[data-split-search], ShellTabRail.splitSearch).
    private var splitSearchApplied = false
    private func syncSplitSearch(force: Bool = false) {
        let on = ShellTabRail.splitSearch(sidebarShown: true, canSearch: canSearch, signedIn: signedIn)
        guard force || on != splitSearchApplied else { return }
        splitSearchApplied = on
        run(ShellTabRail.splitSearchScript(on))
    }

    // MARK: Theme (auto / light / dark)

    private func adoptTheme(_ pref: String?) {
        let p = MacTheme.normalize(pref)
        guard p != themePref else { return }
        themePref = p
        UserDefaults.standard.set(p, forKey: Self.themeKey)
        applyAppearance(p)
    }

    /// The Mac settings: the window changes at once and the page is told, so both always agree.
    func chooseTheme(_ pref: String) {
        let p = MacTheme.normalize(pref)
        themePref = p
        UserDefaults.standard.set(p, forKey: Self.themeKey)
        applyAppearance(p)
        UserDefaults.standard.set(p, forKey: Self.themePendingKey)
        pushPendingTheme()
    }

    private func pushPendingTheme() {
        guard pageReady, let p = UserDefaults.standard.string(forKey: Self.themePendingKey),
              let webView = bridge.webView, MacRestore.shouldRemember(webView.url, site: AcademicConfig.baseURL) else { return }
        webView.evaluateJavaScript(MacTheme.pushScript(p)) { _, error in
            if error == nil { UserDefaults.standard.removeObject(forKey: Self.themePendingKey) }
        }
    }

    /// Under «تلقائي» the app has no appearance of its own, so the page's prefers-color-scheme keeps following macOS.
    private func applyAppearance(_ pref: String) {
        NSApp?.appearance = pref == "dark" ? NSAppearance(named: .darkAqua) : pref == "light" ? NSAppearance(named: .aqua) : nil
    }

    // MARK: Native → web

    func openDestination(_ id: String) {
        if id == ShellScript.accountID { run("window.__nativeShell && window.__nativeShell.account()") }
        else if id == ShellScript.searchID { openSearch() }
        else {
            AcademicNative.shared.expect(id)
            run("window.__nativeShell && window.__nativeShell.dock(\(Self.quote(id)))")
        }
    }

    /// The page's own quick search opens over the page, so the native layer steps aside for it.
    func openSearch() {
        if let a = active, AcademicNative.shared.showsNative(for: a) != nil { AcademicNative.shared.forceWeb(a) }
        run("window.__nativeShell && window.__nativeShell.search()")
    }

    /// A destination asked for from outside the page (menu bar, ⌘ shortcut, Spotlight). The assistant is a sheet.
    func open(_ id: String) {
        if id == ShellScript.assistantID { AcademicAssistant.shared.present(); return }
        whenSignedIn { self.request = ShellRequest(id: id) }
    }

    func whenSignedIn(_ action: @escaping () -> Void) {
        if signedIn { action() } else { pending.append(action) }
    }

    func pushPlacement() {
        ShellScript.placement = placement
        run("window.__nativeShell && window.__nativeShell.place(\(Self.quote(placement.rawValue)))")
    }

    private func run(_ js: String) {
        bridge.webView?.evaluateJavaScript(js, completionHandler: nil)
    }

    static func quote(_ s: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        let arr = String(decoding: data, as: UTF8.self)
        return String(arr.dropFirst().dropLast())
    }
}

// MARK: - What lives outside the window, on the Mac

/// The Mac has no widget or Live Activity target: what leaves the window here is Spotlight (the person's own projects,
/// deadlines and open tasks, erased with the account), the morning brief (local notifications, off unless turned on),
/// the Dock badge and the menu bar's status (MacMenuBar.swift, in memory). No audio, no speech.
@MainActor
final class AcademicCompanion {
    static let shared = AcademicCompanion()
    static let spotlightDomain = "academicos.data"
    private var bag = Set<AnyCancellable>()
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        AcademicNative.shared.$unread.removeDuplicates()
            .sink { n in NSApp?.dockTile.badgeLabel = n > 0 ? (n > 99 ? "99+" : String(n)) : nil }
            .store(in: &bag)
    }

    func update(_ briefing: AcademicBriefing?) { if let briefing { MacMenuStatus.shared.set(briefing) } }
    func updateLive(upcoming: [APUpcoming], english: Bool, fromCache: Bool = false) {}
    func updateTeaching(_ teaching: [APTeaching]) {}

    func index(_ items: [AcademicSpotItem]) {
        let mapped = items.prefix(AcademicSpot.maxProjects + AcademicSpot.maxDeadlines + AcademicSpot.maxTasks).map { i -> CSSearchableItem in
            let a = CSSearchableItemAttributeSet(contentType: .content)
            a.title = i.title; a.contentDescription = i.detail; a.keywords = i.keywords
            if let due = i.due { a.dueDate = due }
            let it = CSSearchableItem(uniqueIdentifier: i.uid, domainIdentifier: Self.spotlightDomain, attributeSet: a)
            it.expirationDate = Date().addingTimeInterval(14 * 24 * 3600)
            return it
        }
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in
            if !mapped.isEmpty { CSSearchableIndex.default().indexSearchableItems(mapped) { _ in } }
        }
    }

    /// Signed out (or another account): nothing of the last person remains outside the window.
    func forget() {
        NSApp?.dockTile.badgeLabel = nil
        MacMenuStatus.shared.set(nil)
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in }
        AcademicAssistant.shared.forget()
    }

    /// A Spotlight result of this app: opens its destination once the person is signed in.
    func handle(activity: NSUserActivity) {
        guard activity.activityType == CSSearchableItemActionType,
              let uid = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
              let target = AcademicSpot.target(forUID: uid) else { return }
        let shell = ShellModel.shared
        shell.whenSignedIn {
            guard let ok = AcademicLink.allowed(target.destination, among: shell.destinations.map(\.id)) else { return }
            // A project or a task opens its own page; a deadline its section.
            if let page = target.page.flatMap(APNotices.safeTarget) { shell.open(page) } else { shell.open(ok) }
        }
    }
}
