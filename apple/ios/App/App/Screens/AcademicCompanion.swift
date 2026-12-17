import UIKit
import WidgetKit
import Combine
@preconcurrency import CoreSpotlight
import UserNotifications

/// Everything that lives outside the app's own screens: the widget's reading, Spotlight entries for what the person
/// has, Handoff of the section they are on, notification action buttons, and `academicos://open/<screen>` links.
/// No audio, no speech: only what the person sees on screen. Home Screen quick actions and the destinations'
/// Spotlight entries stay with the shell (ShellModel).
@MainActor
final class AcademicCompanion {
    static let shared = AcademicCompanion()
    static let spotlightDomain = "academicos.data"
    /// The person's projects, deadlines and tasks live in their own index, readable only while the device is unlocked.
    /// (Builds before Dec 2026 wrote two generic entries to the default index; they are removed on the first indexing.)
    private static let spotlight = CSSearchableIndex(name: "academicos.private", protectionClass: .complete)
    private var legacySpotlightCleared = false
    private var lastBriefing: AcademicBriefing?
    private var activity: NSUserActivity?
    private var bag = Set<AnyCancellable>()
    private var started = false
    /// The deadlines the screen last loaded, so the Live Activity can be re-judged whenever the app comes back to the front.
    private var liveUpcoming: [APUpcoming] = []
    private var liveEnglish = false
    /// An instructor's assignments about to fall, from the same dashboard reading.
    private var liveTeaching: [APTeaching] = []
    /// When `liveUpcoming` was read live from the server (nil: never, or only from the stored copy). See AcademicLiveFreshness.
    private var liveLoadedAt: Date?

    /// Once, when the scene connects: categories for notification buttons, and Handoff follows the section on screen.
    func start() {
        guard !started else { return }
        started = true
        AcademicNotify.install()
        ShellModel.shared.$active.removeDuplicates()
            .sink { [weak self] id in self?.advertise(id) }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.syncLive()
                // The one stop question waits for the app to be in front, and must not wait on a list that failed to load.
                Task { @MainActor in await AcademicCalm.askIfPending() }
                // Web-first: no native screen reads the notices any more, so the widget, Spotlight and the Live Activity
                // are refreshed here when the app comes back (at most once a minute).
                Task { @MainActor in await AcademicWidgetLink.shared.refresh() }
                guard let self, AcademicNative.shared.isSignedIn, Date().timeIntervalSince(self.lastOutsideRead) > 60 else { return }
                self.lastOutsideRead = Date()
                Task { @MainActor in await NoticesData.shared.load(force: true) }
            }
            .store(in: &bag)
    }
    private var lastOutsideRead = Date()

    // MARK: Live Activity (the next deadline, in its last hours)

    /// A new list of deadlines from the person's own screen.
    func updateLive(upcoming: [APUpcoming], english: Bool, fromCache: Bool = false) {
        liveUpcoming = upcoming; liveEnglish = english
        liveLoadedAt = fromCache ? nil : Date()
        syncLive()
    }

    func updateTeaching(_ teaching: [APTeaching]) { liveTeaching = teaching }

    /// A switch changed on the control screen: judge the card again from the last reading (a stale one still writes nothing).
    func resyncLive() { syncLive(); AcademicWatchLink.shared.settingsChanged() }

    private func syncLive() {
        guard ShellModel.shared.signedIn else { AcademicLive.forget(); return }
        AcademicLive.sync(upcoming: liveUpcoming, teaching: liveTeaching, english: liveEnglish,
                          trusted: AcademicLiveFreshness.canWrite(loadedAt: liveLoadedAt, fromCache: false),
                          readAge: liveLoadedAt.map { Date().timeIntervalSince($0) } ?? .infinity)
    }

    // MARK: A new reading

    /// nil means «nothing to say from this screen» (another role's screen, no person): the reading already there is left alone.
    /// Signing out or changing account is `forget()`.
    func update(_ b: AcademicBriefing?) {
        guard let b else { return }
        // A different person than the one the widget shows must never see it: replace it whole.
        var previous = lastBriefing
        previous?.updatedAt = b.updatedAt
        guard previous != b else { return }
        lastBriefing = b
        AcademicShared.writeBriefing(b)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Signed out (or another account): nothing of the last person remains outside the app.
    func forget() {
        AcademicLiveDismissal.clear()
        lastBriefing = nil
        liveUpcoming = []; liveTeaching = []; liveLoadedAt = nil
        AcademicLive.forget()
        AcademicShared.clear()
        AcademicWidgetLink.shared.signedOut()
        WidgetCenter.shared.reloadAllTimelines()
        Self.spotlight.deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in }
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in }
        activity?.invalidate(); activity = nil
        AcademicAssistant.shared.forget()
        AcademicWatchLink.shared.signedOut()
    }

    // MARK: Spotlight (what the person's own screens already hold; the previous list goes first)

    func index(_ items: [AcademicSpotItem]) {
        let mapped = items.prefix(AcademicSpot.maxProjects + AcademicSpot.maxDeadlines + AcademicSpot.maxTasks).map { i -> CSSearchableItem in
            let a = CSSearchableItemAttributeSet(contentType: .content)
            a.title = i.title; a.contentDescription = i.detail; a.keywords = i.keywords
            if let due = i.due { a.dueDate = due }
            let it = CSSearchableItem(uniqueIdentifier: i.uid, domainIdentifier: Self.spotlightDomain, attributeSet: a)
            it.expirationDate = Date().addingTimeInterval(14 * 24 * 3600)
            return it
        }
        if !legacySpotlightCleared {
            legacySpotlightCleared = true
            CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in }
        }
        let index = Self.spotlight
        index.deleteSearchableItems(withDomainIdentifiers: [Self.spotlightDomain]) { _ in
            if !mapped.isEmpty { index.indexSearchableItems(mapped) { _ in } }
        }
    }

    // MARK: Handoff (the section only: never a record, so nothing private rides along)

    static var activityType: String { AcademicHandoff.activityType }

    private func advertise(_ id: String?) {
        let shell = ShellModel.shared
        guard let id, shell.signedIn, let item = shell.destinations.first(where: { $0.id == id }) else {
            activity?.invalidate(); activity = nil
            return
        }
        let a = NSUserActivity(activityType: Self.activityType)
        a.title = item.label
        a.userInfo = ["id": id]
        a.requiredUserInfoKeys = ["id"]
        a.isEligibleForHandoff = true
        a.isEligibleForSearch = false
        a.isEligibleForPublicIndexing = false
        a.webpageURL = AcademicHandoff.webURL(for: id, base: AcademicConfig.baseURL)
        a.becomeCurrent()
        activity?.invalidate()
        activity = a
    }

    // MARK: Entering from outside

    /// `academicos://open/<id>` (widgets): opens a destination once the person is signed in. Unknown ids are ignored.
    func handle(url: URL) -> Bool {
        guard url.scheme == AcademicLink.scheme else { return false }
        if let id = AcademicLink.destination(from: url) {
            if id == AcademicQuickOpen.assistant { AcademicAssistant.shared.present() } else { open(id) }
        }
        return true
    }

    /// A Handoff continuation or a Spotlight result of this file's own. Anything else is left to the shell.
    func handle(activity: NSUserActivity) -> Bool {
        // «افتح على الآيفون» from the watch: a screen name only.
        if AcademicWatchLink.open(activity: activity) { return true }
        if activity.activityType == NSUserActivityTypeBrowsingWeb {
            guard let url = activity.webpageURL, let target = AcademicWebLink.target(for: url, base: AcademicConfig.baseURL) else { return false }
            MainViewController.openLink(target, in: ShellModel.shared.bridge)
            return true
        }
        if activity.activityType == Self.activityType {
            if let id = activity.userInfo?["id"] as? String { open(id) }
            return true
        }
        if activity.activityType == CSSearchableItemActionType,
           let uid = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String, let target = AcademicSpot.target(forUID: uid) {
            go(target)
            return true
        }
        return false
    }

    private func open(_ id: String) {
        let shell = ShellModel.shared
        shell.whenSignedIn { if let ok = AcademicLink.allowed(id, among: shell.destinations.map(\.id)) { shell.open(ok) } }
    }

    /// A Spotlight result: its section must be one this account has; a project or a task then opens its own page.
    private func go(_ target: AcademicSpotTarget) {
        let shell = ShellModel.shared
        shell.whenSignedIn {
            guard let ok = AcademicLink.allowed(target.destination, among: shell.destinations.map(\.id)) else { return }
            if let page = target.page.flatMap(APNotices.safeTarget) { shell.open(page) } else { shell.open(ok) }
        }
    }
}

// MARK: Notification buttons

extension AcademicNotify {
    /// Registers the categories once. A button only shows when the server's push names its category; older pushes are unchanged.
    @MainActor static func install() {
        let arabic = Locale.preferredLanguages.first?.hasPrefix("ar") ?? true
        let set = Set(categories(arabic: arabic).map { c in
            UNNotificationCategory(identifier: c.id,
                                   actions: c.actions.map { UNNotificationAction(identifier: $0.id, title: $0.title, options: [.foreground]) },
                                   intentIdentifiers: [], options: [])
        })
        UNUserNotificationCenter.current().setNotificationCategories(set)
    }
}

