import Foundation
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
        #endif
    }

    /// The deadlines the person's own screen holds. Starts, updates or ends the card to match; the server does the same when
    /// the app is closed.
    /// `trusted` is false when `upcoming` is a stored copy or was read long ago (AcademicLiveFreshness): the server may have
    /// started, updated or ended the card since, so such a list never starts, updates or ends it.
    static func sync(upcoming: [APUpcoming], english: Bool, now: Date = Date(), trusted: Bool = true) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let kit = host.kit
        guard kit.enabled else { kit.endAll(); return }
        guard trusted else { return }
        defaults.set(english, forKey: Key.english)
        let state = AcademicLiveBuild.state(upcoming: upcoming, english: english, now: now)
        // The person hid or swiped this deadline's card: not started again for the same deadline.
        let hidden = defaults.string(forKey: Key.hidden)
        let decision = AcademicLiveDismissal.decide(state, hidden: hidden)
        if decision.hidden != hidden {
            if let value = decision.hidden { defaults.set(value, forKey: Key.hidden) } else { defaults.removeObject(forKey: Key.hidden) }
        }
        // Handed in: a card following that deadline says «received» for a while, then goes.
        let handedIn = AcademicLiveBuild.received(upcoming: upcoming, english: english, now: now)
        var finishing: Set<String> = []
        for card in kit.activities where card.activityState == .active || card.activityState == .stale {
            if let done = handedIn.first(where: { AcademicLiveDismissal.token($0.due) == AcademicLiveDismissal.token(card.content.state.due) }), !card.content.state.received {
                kit.end(card, final: done, linger: AcademicLiveRules.linger)
                finishing.insert(card.id)
            } else if card.content.state.received {
                finishing.insert(card.id)   // already saying «received»: left to go by itself
            }
        }
        // A card that is saying «received» is not touched again, and no new one starts over it.
        let live = kit.cards().filter { !finishing.contains($0.id) }
        let wanted: String? = decision.show && state != nil ? AcademicLiveRules.cardKey : nil
        let plan = LiveReconcile.plan(live, desired: wanted)
        for id in plan.forget { kit.unregister(id) }
        for id in plan.end {
            guard let card = kit.activity(id) else { continue }
            let was = card.content.state
            // The deadline passed: the card says so for a few minutes. Otherwise (deleted, moved away, hidden) it goes now.
            let left = was.due.addingTimeInterval(AcademicLiveRules.linger).timeIntervalSince(now)
            if was.due <= now, !was.received, left > 0 { kit.end(card, final: was, linger: left) } else { kit.end(card) }
        }
        if let state, wanted != nil, finishing.isEmpty {
            let content = ActivityContent(state: state, staleDate: state.due, relevanceScore: 80)
            defaults.set(AcademicLiveDismissal.token(state.due), forKey: Key.lastDue)
            if let current = kit.activity(plan.keep) {
                if current.content.state != state { kit.update(current, content: content) }
            } else {
                kit.request(AcademicLiveAttributes(), content: content)
            }
        }
        kit.refreshStartRegistration()
        #endif
    }

    /// Signed out or another account: nothing of the last person stays on the Lock Screen or at the server.
    static func forget() {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        host.kit.endAll()
        host.kit.removeStartRegistration(extra: ["deviceId": deviceID])
        for key in [Key.hidden, Key.lastDue, Key.deviceKey] { defaults.removeObject(forKey: key) }
        #endif
    }

    /// The card's «إخفاء» button: ends this deadline's card on this device and unregisters its token, and keeps it from being
    /// started again. It changes nothing about the project, its submission or any grade. Waits for the server, since the app
    /// may be running only for this.
    static func hide() async {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        let kit = host.kit
        var waits: [Task<Void, Never>] = []
        for card in kit.activities {
            defaults.set(AcademicLiveDismissal.token(card.content.state.due), forKey: Key.hidden)
            if let wait = kit.end(card) { waits.append(wait) }
        }
        for wait in waits { await wait.value }
        kit.refreshStartRegistration()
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
    fileprivate static func swiped() { if let due = lastDue { defaults.set(due, forKey: Key.hidden) } }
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

    func liveKey(_ attributes: AcademicLiveAttributes) -> String { AcademicLiveRules.cardKey }

    func registration(_ activity: Activity<AcademicLiveAttributes>, token: String) -> [String: String]? {
        guard AcademicLive.signedIn || AcademicLive.storedDeviceKey != nil else { return nil }
        let s = activity.content.state
        return ["activityId": activity.id, "token": token, "deviceId": AcademicLive.deviceID, "arabic": s.arabic ? "true" : "false",
                "due": AcademicLiveDismissal.token(s.due), "tzOffset": String(TimeZone.current.secondsFromGMT(for: s.due))]
    }

    func startRegistration(token: String) -> [String: String]? {
        guard AcademicLive.signedIn else { return nil }
        var body = ["token": token, "deviceId": AcademicLive.deviceID, "arabic": AcademicLive.englishNow ? "false" : "true",
                    "tzOffset": String(TimeZone.current.secondsFromGMT()),
                    "os": String(ProcessInfo.processInfo.operatingSystemVersion.majorVersion)]
        if let key = AcademicLive.storedDeviceKey { body["deviceKey"] = key }
        // A deadline the person hid is already handled on this device: the server does not start it again.
        if let due = AcademicLive.hiddenDue { body["due"] = due }
        return body
    }

    func dismissedByPerson(key: String) { AcademicLive.swiped() }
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
