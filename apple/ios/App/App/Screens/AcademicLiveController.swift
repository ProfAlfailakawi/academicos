import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(ActivityKit)
import ActivityKit
#endif

/// The deadline Live Activity: which deadline it follows and what it says. Starting, updating, ending, orphan cleanup, push
/// tokens and retries are LiveActivityKit's. The card starts by itself seven hours before a deadline: here, when the app
/// is open, and from the server through the push-to-start token (apple/LIVE_ACTIVITY.md) when it is not. It never carries a
/// title, a course, a name or a grade. No audio, no speech.
@MainActor
enum AcademicLive {
    private enum Key {
        static let hidden = AcademicLiveDismissal.key
        static let lastDue = "academic.live.lastDue"
        static let device = "academic.live.deviceId"
        static let deviceKey = "academic.live.deviceKey"
        static let english = "academic.live.english"
        static let teachRequested = "academic.live.teachRequested"
    }
    private static var defaults: UserDefaults { .standard }

    /// A random id for this install: the server starts at most one card per device and deadline.
    static var deviceID: String {
        if let id = defaults.string(forKey: Key.device) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: Key.device)
        return id
    }

    #if canImport(ActivityKit)
    @available(iOS 16.2, *)
    private static let host = AcademicLiveHost()
    #endif

    /// From `didFinishLaunching`: cleans up after a forced quit, and receives the tokens of cards the server started.
    static func start() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        AcademicLiveHideHook.handler = { await AcademicLive.hide() }
        host.kit.start()
        postSettings()
        // Switched off stays off: a card the server started before it heard, and the start registration, go at launch.
        if AcademicCalm.settings.allOff { stopAll() }
        #endif
    }

    /// True while a card of the app is on the Lock Screen / Dynamic Island.
    static var running: Bool {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return false }
        return host.kit.cards().contains { $0.phase.isLive }
        #else
        return false
        #endif
    }

    /// The main switch is off: every card ends and the server stops starting them on this phone.
    private static func stopAll() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        host.kit.endAll()
        host.kit.removeStartRegistration(extra: ["deviceId": deviceID])
        #endif
    }

    /// The moments the person's own screen holds (deadlines as a student, assignments as an instructor). The kit's priority engine
    /// picks the one card; the other is a chip. Starts, updates or ends the card to match; the server does the same when the app is
    /// closed.
    /// `trusted` is false when the lists are a stored copy or were read long ago (AcademicLiveFreshness): the server may have
    /// started, updated or ended the card since, so such a list never starts, updates or ends it. `readAge` is how long ago the
    /// lists were read: an older reading never writes its counts over a card's own (AcademicLiveCounts).
    static func sync(upcoming: [APUpcoming], teaching: [APTeaching] = [], english: Bool, now: Date = Date(), trusted: Bool = true, readAge: TimeInterval = 0) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let kit = host.kit
        guard kit.enabled else { kit.endAll(); return }
        guard trusted else { return }
        defaults.set(english, forKey: Key.english)
        let calm = AcademicCalm.settings, memory = AcademicCalm.hideMemory
        Task { await AcademicCalm.askIfPending() }
        let states = AcademicLiveBuild.states(upcoming: upcoming, teaching: teaching, english: english, now: now)
        // The kit's engine: what the person hid, switched off or stopped never competes. The sooner moment is the card.
        let pick = AcademicCardRules.pick(states, hide: memory, settings: calm)
        // Handed in: a card following that deadline says «received» for a while, then goes.
        let handedIn = AcademicLiveBuild.received(upcoming: upcoming, english: english, now: now)
        var finishing: Set<String> = []
        for card in kit.activities where card.activityState == .active || card.activityState == .stale {
            let was = card.content.state
            if !was.isTeach, !was.received, let done = handedIn.first(where: { $0.key == was.key }) {
                kit.end(card, final: done, linger: AcademicLiveRules.linger)
                finishing.insert(card.id)
            } else if was.received {
                finishing.insert(card.id)   // already saying «received»: left to go by itself
            }
        }
        // A card that is saying «received» is not touched again, and no new one starts over it.
        let live = kit.cards().filter { !finishing.contains($0.id) }
        let plan = LiveReconcile.plan(live, picking: pick)
        for id in plan.forget { kit.unregister(id) }
        for id in plan.end {
            guard let card = kit.activity(id) else { continue }
            let was = card.content.state
            // The moment passed: the card says so for a few minutes. Otherwise (deleted, moved away, hidden, switched off) it goes now.
            let left = was.due.addingTimeInterval(AcademicLiveRules.linger).timeIntervalSince(now)
            if was.due <= now, !was.received, left > 0 { kit.end(card, final: was, linger: left) } else { kit.end(card) }
        }
        if let primary = pick.primary, finishing.isEmpty,
           var state = states.first(where: { AcademicCardRules.candidate($0).key == primary.key }) {
            state.waiting = pick.othersCount
            let current = kit.activity(plan.keep)
            state = AcademicLiveCounts.merge(listed: state, current: current?.content.state, readAge: readAge)
            let content = ActivityContent(state: state, staleDate: state.due, relevanceScore: 80)
            defaults.set(state.key, forKey: Key.lastDue)
            if let current {
                if current.content.state != state { kit.update(current, content: content) }
            } else if mayRequest(state, now: now) {
                kit.request(AcademicLiveAttributes(kind: state.moment), content: content)
            }
            AcademicCalm.seen(state)
        }
        kit.refreshStartRegistration()
        #endif
    }

    /// A card may only be requested with the app in front (ActivityKit refuses it otherwise on a real phone; a list that finished
    /// loading after the app resigned active waits for the next time it comes back). An instructor's moment is asked for at most once
    /// per 20 minutes: against a server that does not know that card yet (it would end it at its first look) this is a quiet retry, not a loop.
    private static func mayRequest(_ state: AcademicLiveState, now: Date) -> Bool {
        #if canImport(UIKit)
        guard UIApplication.shared.applicationState == .active else { return false }
        #endif
        guard state.isTeach else { return true }
        let last = defaults.string(forKey: Key.teachRequested)?.split(separator: "|").map(String.init) ?? []
        if last.count == 2, last[0] == state.key, let at = Double(last[1]), now.timeIntervalSince1970 - at < 20 * 60 { return false }
        defaults.set("\(state.key)|\(now.timeIntervalSince1970)", forKey: Key.teachRequested)
        return true
    }

    /// The APNs token arrives a moment before the web layer tells the server about it: the choices follow a little later.
    static func resendSettingsSoon() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        Task { try? await Task.sleep(nanoseconds: 10_000_000_000); postSettings() }
        #endif
    }

    /// The control screen changed a switch (or the person answered «stop»): the server hears it, and a card of a kind that is now off
    /// leaves at once. The next reading brings back what is wanted.
    static func settingsChanged() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let off = Set(AcademicCardRules.kindsOff(hide: AcademicCalm.hideMemory, settings: AcademicCalm.settings))
        for card in host.kit.activities where off.contains(AcademicCardRules.kind(of: card.content.state)) { host.kit.end(card) }
        postSettings()
        if AcademicCalm.settings.allOff { stopAll() } else { host.kit.refreshStartRegistration() }
        AcademicCompanion.shared.resyncLive()
        #endif
    }

    /// The choices reach the server again (a change made offline, a new time zone); the server writes nothing when they are the same.
    static func postSettings() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *), signedIn || storedDeviceKey != nil else { return }
        var body = AcademicCalm.settingsBody()
        body["deviceId"] = deviceID
        // One retry after a failed post: a kind turned back on must not stay off at the server until the next launch.
        Task {
            let transport = LiveTransport(baseURL: AcademicConfig.baseURL, send: AcademicLiveSend.send)
            func ok(_ status: Int?) -> Bool { status.map { (200..<300).contains($0) } ?? false }
            if ok(await transport.post("/api/academic-live/settings", body)) { return }
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            _ = await transport.post("/api/academic-live/settings", body)
        }
        #endif
    }

    /// Signed out or another account: nothing of the last person stays on the Lock Screen or at the server.
    static func forget() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        host.kit.endAll()
        host.kit.removeStartRegistration(extra: ["deviceId": deviceID])
        for key in [Key.hidden, Key.lastDue, Key.deviceKey, Key.teachRequested] { defaults.removeObject(forKey: key) }
        AcademicCalm.forgetPerson()
        #endif
    }

    /// The card's «إخفاء» button: ends this card on this device and unregisters its token, remembers the moment (a third hide of a
    /// kind asks once), and keeps it from being started again. It changes nothing about the project, its submission or any grade.
    /// Waits for the server, since the app may be running only for this.
    static func hide() async {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let kit = host.kit
        var waits: [Task<Void, Never>] = []
        var hidden: [(kind: String, key: String)] = []
        for card in kit.activities {
            let state = card.content.state
            defaults.set(state.key, forKey: Key.hidden)
            hidden.append((AcademicCardRules.kind(of: state), state.key))
            if let wait = kit.end(card) { waits.append(wait) }
        }
        for wait in waits { await wait.value }
        for h in hidden { AcademicCalm.hide(kind: h.kind, key: h.key) }
        kit.refreshStartRegistration()
        await AcademicCalm.askIfPending()
        #endif
    }

    #if canImport(ActivityKit)
    fileprivate static var signedIn: Bool { ShellModel.shared.signedIn }
    fileprivate static var englishNow: Bool { defaults.bool(forKey: Key.english) }
    fileprivate static var lastDue: String? { defaults.string(forKey: Key.lastDue) }
    fileprivate static var hiddenDue: String? { defaults.string(forKey: Key.hidden) }
    fileprivate static var storedDeviceKey: String? {
        get { defaults.string(forKey: Key.deviceKey) }
        set { if let newValue { defaults.set(newValue, forKey: Key.deviceKey) } }
    }
    /// A swipe is a hide of this card's moment, the same as the button: remembered, counted, and the third one asks.
    fileprivate static func swiped(cardKey: String) {
        let kind = AcademicCardRules.kind(forCardKey: cardKey)
        if let key = AcademicCalm.book.lastKey(kind: kind) { defaults.set(key, forKey: Key.hidden) }
        AcademicCalm.hide(kind: kind, key: nil)
        Task { await AcademicCalm.askIfPending() }
    }
    #endif
}

#if canImport(ActivityKit)
/// This app's side of LiveActivityKit: the card's key and the bodies its server takes.
@available(iOS 16.2, *)
@MainActor
final class AcademicLiveHost: LiveHost {
    typealias Attributes = AcademicLiveAttributes

    private(set) lazy var kit = LiveCoordinator(
        host: self,
        paths: LivePaths(register: "/api/academic-live/register", unregister: "/api/academic-live/unregister",
                         registerStart: "/api/academic-live/start-token", removeStart: "/api/academic-live/start-token/remove",
                         prefix: "academic.live"),
        transport: LiveTransport(baseURL: AcademicConfig.baseURL, send: AcademicLiveSend.send))

    func liveKey(_ attributes: AcademicLiveAttributes) -> String {
        AcademicCardRules.cardKey(kind: attributes.kind == AcademicLiveMoment.teach ? AcademicCardKinds.teach : AcademicCardKinds.deadline)
    }

    func registration(_ activity: Activity<AcademicLiveAttributes>, token: String) -> [String: String]? {
        guard !AcademicCalm.settings.allOff, AcademicLive.signedIn || AcademicLive.storedDeviceKey != nil else { return nil }
        let s = activity.content.state
        return ["activityId": activity.id, "token": token, "deviceId": AcademicLive.deviceID, "arabic": s.arabic ? "true" : "false",
                "due": s.key, "tzOffset": String(TimeZone.current.secondsFromGMT(for: s.due))]
            .merging(AcademicCalm.wireBody()) { a, _ in a }
    }

    func startRegistration(token: String) -> [String: String]? {
        guard AcademicLive.signedIn, !AcademicCalm.settings.allOff else { return nil }
        var body = ["token": token, "deviceId": AcademicLive.deviceID, "arabic": AcademicLive.englishNow ? "false" : "true",
                    "tzOffset": String(TimeZone.current.secondsFromGMT()),
                    "os": String(ProcessInfo.processInfo.operatingSystemVersion.majorVersion)]
        if let key = AcademicLive.storedDeviceKey { body["deviceKey"] = key }
        // A deadline the person hid is already handled on this device: the server does not start it again.
        if let due = AcademicLive.hiddenDue { body["due"] = due }
        return body.merging(AcademicCalm.wireBody()) { a, _ in a }
    }

    func dismissedByPerson(key: String) { AcademicLive.swiped(cardKey: key) }
}

/// The native requests of the card. Registering a token and the start token go through the signed-in page (its token and
/// App Check are the page's); «unregister» and «remove start» need neither, and go straight out. A card the server started
/// while the app is closed has no page: its token is registered with the device key the server gave at the start token.
enum AcademicLiveSend {
    static let send: @Sendable (URLRequest) async -> Int? = { original in
        var request = original
        let path = request.url?.path ?? ""
        if path.hasSuffix("/unregister") || path.hasSuffix("/start-token/remove") { request.setValue("1", forHTTPHeaderField: "X-Kit-Direct") }
        let first = await fetch(request)
        if path.hasSuffix("/start-token"), let status = first.status, (200..<300).contains(status),
           let json = first.data.flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }), let key = json["deviceKey"] as? String {
            await MainActor.run { AcademicLive.storedDeviceKey = key }
        }
        // No page to speak through: the device key stands in for the person's session.
        if first.status == nil, path.hasSuffix("/settings"), let key = await MainActor.run(body: { AcademicLive.storedDeviceKey }),
           var body = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }),
           let url = URL(string: "/api/academic-live/settings-device", relativeTo: request.url) {
            body["deviceKey"] = key
            var direct = URLRequest(url: url.absoluteURL, timeoutInterval: 20)
            direct.httpMethod = "POST"
            direct.setValue("application/json", forHTTPHeaderField: "Content-Type")
            direct.setValue("1", forHTTPHeaderField: "X-Kit-Direct")
            direct.httpBody = try? JSONSerialization.data(withJSONObject: body)
            return await fetch(direct).status
        }
        if first.status == nil, path.hasSuffix("/register"), let key = await MainActor.run(body: { AcademicLive.storedDeviceKey }),
           var body = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }),
           let url = URL(string: "/api/academic-live/register-device", relativeTo: request.url) {
            body["deviceKey"] = key
            var direct = URLRequest(url: url.absoluteURL, timeoutInterval: 20)
            direct.httpMethod = "POST"
            direct.setValue("application/json", forHTTPHeaderField: "Content-Type")
            direct.setValue("1", forHTTPHeaderField: "X-Kit-Direct")
            direct.httpBody = try? JSONSerialization.data(withJSONObject: body)
            return await fetch(direct).status
        }
        return first.status
    }

    /// `URLSession.shared` never consults `AcademicWebTransport` (a protocol class is only used by a session whose own
    /// configuration lists it), so a request sent through it left with no session and the server answered 401. This session
    /// lists it: a request to the app's host goes through the signed-in page, and one marked `X-Kit-Direct` goes straight out.
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.protocolClasses = [AcademicWebTransport.self] + (cfg.protocolClasses ?? [])
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    private static func fetch(_ request: URLRequest) async -> (status: Int?, data: Data?) {
        guard let (data, response) = try? await session.data(for: request) else { return (nil, nil) }
        return ((response as? HTTPURLResponse)?.statusCode, data)
    }
}
#endif

// MARK: - What the calm charter remembers on this phone

/// The person's switches, the hidden moments, the counters, and one question waiting to be asked: small JSON in UserDefaults (the
/// kit's `LiveCalmStore`). Nothing leaves the phone except the choices the server needs to keep a sound away from a quiet hour and
/// to honour a kind switched off when the app is closed (`quiet`, `tz`, `alerts`, `off`).
@MainActor
enum AcademicCalm {
    static let book = AcademicCalmBook(store: LiveCalmStore(prefix: "academic.live"))
    static var settings: LiveCalmSettings {
        get { book.settings }
        set { book.settings = newValue }
    }
    static var hideMemory: LiveHideMemory { book.hideMemory }

    /// This phone's APNs token (the app delegate keeps it), so the server can give the ordinary notification the same sound choices.
    static var apnsToken: String? { UserDefaults.standard.string(forKey: "academic.apnsToken") }

    static func wireBody() -> [String: String] { AcademicCardRules.wire(settings, hide: hideMemory) }
    /// The settings call also names the token; registrations do not.
    static func settingsBody() -> [String: String] {
        var body = wireBody()
        if let token = apnsToken { body["apns"] = token }
        return body
    }
    static func seen(_ state: AcademicLiveState) { book.seen(state) }
    static func hide(kind: String, key: String?) { book.hide(kind: kind, key: key) }
    static func record(_ event: LiveMetrics.Event, kind: String) { book.record(event, kind: kind) }

    /// Signed out or another account: what the last person hid is not this person's. The switches are the device's own and stay.
    static func forgetPerson() {
        book.hideMemory = LiveHideMemory()
        book.askPendingKind = nil
    }

    #if canImport(UIKit)
    /// The one question, once ever per kind. Only with the app in front (a hide from the Lock Screen waits for the next time it opens).
    static func askIfPending() async {
        guard let kind = book.askPendingKind, UIApplication.shared.applicationState == .active, let top = topController() else { return }
        book.askPendingKind = nil
        let q = AcademicCardWords.stopQuestion(kind: kind, english: UserDefaults.standard.bool(forKey: "academic.live.english"))
        let stop: Bool = await withCheckedContinuation { cont in
            let alert = UIAlertController(title: nil, message: q.text, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: q.keep, style: .cancel) { _ in cont.resume(returning: false) })
            alert.addAction(UIAlertAction(title: q.stop, style: .destructive) { _ in cont.resume(returning: true) })
            top.present(alert, animated: true)
        }
        book.answer(kind: kind, stop: stop)
        if stop { AcademicLive.settingsChanged() }
    }

    private static func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
    #else
    static func askIfPending() async {}
    #endif
}
