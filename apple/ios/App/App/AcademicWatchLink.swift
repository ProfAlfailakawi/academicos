import Foundation

// MARK: - The Apple Watch: what the iPhone tells it
//
// What crosses (a `WatchSnapshot`, built by `AcademicWristBuilder`, see apple/watch/README.md):
//   • a student's next deadlines (when, whether a time was stated, the kind: assignment / project / defense / deadline, and the
//     project's ready-of-all count «3 من 5»), the same list and rule as the Lock Screen card;
//   • or an instructor's assignments about to fall (when, and «سلّم 12 من 40» for an individual assignment);
//   • the role (student or instructor) and whether the phone's own card already sounds at the hour.
// Never: an account, a cookie, a token, a title, a course name, a project name, a person's name, a grade, a question, a message.
// It is built from the dashboard reading the app already makes (`NoticesData.load`); only a live reading updates it, never the
// stored copy. How it crosses is the kit's `WatchKitPhoneLink`. The watch makes no network calls.

@MainActor
final class AcademicWatchLink {
    static let shared = AcademicWatchLink()
    static let handoffType = "com.dralfailakawi.academicos.watch.open"

    private static let keptKey = "academicos.watch.kept"
    private static let forgottenKey = "academicos.watch.forgotten"

    /// The last live reading, reduced to what the wrist may carry (no title, no id), for the account it belongs to.
    private struct Kept: Codable {
        struct Row: Codable { var date: String; var type: String?; var kind: String?; var received: Bool; var projectId: String?; var done: Int?; var total: Int? }
        struct Teach: Codable { var deadline: String; var groupMode: String?; var delivered: Int?; var enrolled: Int? }
        var account: String
        var role: String?
        var readAt: Date
        var upcoming: [Row]
        var teaching: [Teach]
    }

    private init() {
        WatchKitPhoneLink.shared.source = { [unowned self] now in self.snapshot(at: now) }
    }

    /// At launch, before anything else: the app may have been started in the background only to answer the watch.
    func activate() { WatchKitPhoneLink.shared.activate() }

    // MARK: What the app tells it

    /// A new dashboard reading. `live` is false for the stored copy or a reading whose dashboard failed: those never update the
    /// watch (it keeps the last live one and says how old it is).
    func readingChanged(upcoming: [APUpcoming], teaching: [APTeaching]?, live: Bool) {
        guard live, let account = AcademicNative.shared.account else { return }
        let kept = Kept(account: account, role: AcademicNative.shared.role, readAt: Date(),
                        upcoming: upcoming.prefix(60).map { .init(date: $0.date, type: $0.type, kind: $0.kind, received: $0.received,
                                                                  projectId: $0.projectId, done: $0.done, total: $0.total) },
                        teaching: (teaching ?? []).prefix(40).map { .init(deadline: $0.deadline, groupMode: $0.groupMode,
                                                                           delivered: $0.delivered, enrolled: $0.enrolled) })
        if let data = try? JSONEncoder().encode(kept) { UserDefaults.standard.set(data, forKey: Self.keptKey) }
        UserDefaults.standard.removeObject(forKey: Self.forgottenKey)
        WatchKitPhoneLink.shared.schedulePush()
    }

    /// A sound switch changed on the control screen (the watch taps at the hour only when the phone's card does not).
    func settingsChanged() { WatchKitPhoneLink.shared.schedulePush() }

    /// Signed out, or another account: nothing of the last person stays on the watch either.
    func signedOut() {
        UserDefaults.standard.removeObject(forKey: Self.keptKey)
        UserDefaults.standard.set(true, forKey: Self.forgottenKey)
        WatchKitPhoneLink.shared.schedulePush()
    }

    // MARK: Building the snapshot

    private var zone: TimeZone { .current }

    private func kept(account: String) -> Kept? {
        UserDefaults.standard.data(forKey: Self.keptKey).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }
            .flatMap { $0.account == account ? $0 : nil }
    }

    /// Whether the phone's own Lock Screen card already makes a sound at a student's last hour.
    private var phoneAlertsHour: Bool {
        let settings = AcademicCalm.settings
        return settings.cardAllowed(kind: AcademicCardKinds.deadline) && settings.alertsAllowed(kind: AcademicCardKinds.deadline)
            && !AcademicCalm.hideMemory.stopped.contains(AcademicCardKinds.deadline)
    }

    func snapshot(at now: Date) -> WatchSnapshot? {
        let forgotten = UserDefaults.standard.bool(forKey: Self.forgottenKey)
        guard let account = AcademicNative.shared.account, let k = kept(account: account) else {
            return WatchSnapshot.outgoing(reading: nil, forgotten: forgotten, at: now, zone: zone)
        }
        let calendar = Calendar.current
        let moment = { (raw: String) in AcademicLiveBuild.moment(raw, calendar: calendar) }
        let deadlines = AcademicWristBuilder.deadlines(
            from: k.upcoming.map { AcademicWristUpcoming(date: $0.date, type: $0.type, kind: $0.kind, received: $0.received,
                                                         projectId: $0.projectId, done: $0.done, total: $0.total) },
            moment: moment)
        let teaching = AcademicWristBuilder.teaching(
            from: k.teaching.map { AcademicWristTeaching(deadline: $0.deadline, groupMode: $0.groupMode, delivered: $0.delivered, enrolled: $0.enrolled) },
            moment: moment)
        let role = AcademicWristRole.of(role: AcademicNative.shared.role ?? k.role, hasTeaching: !k.teaching.isEmpty)
        let facts = AcademicWristFacts(role: role, phoneAlertsHour: phoneAlertsHour)
        let reading = AcademicWristBuilder.snapshot(deadlines: deadlines, teaching: teaching, facts: facts,
                                                    readAt: min(k.readAt, now), now: now, zone: zone)
        return WatchSnapshot.outgoing(reading: reading, forgotten: false, at: now, zone: zone)
    }

    // MARK: «افتح على الآيفون»

    /// The watch's handoff names a screen, never a record. Anything else is ignored.
    static let routes: [String: String] = ["calendar": "/app/calendar", "courses": "/app/professor", "notifications": "/app/notifications"]

    static func open(activity: NSUserActivity) -> Bool {
        guard activity.activityType == handoffType else { return false }
        let route = (activity.userInfo?["route"] as? String) ?? ""
        guard let destination = routes[route] else { return true }
        _ = AcademicCompanion.shared.handle(url: AcademicLink.url(destination))
        return true
    }
}
