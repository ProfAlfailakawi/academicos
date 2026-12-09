import SwiftUI
import WebKit
import Combine

// MARK: - أكاديمك's identity for the shared kit

enum AcademicConfig {
    /// The address the web view loads (capacitor.config.json `server.url`): the app's own server.
    static let baseURL: URL = {
        if let url = Bundle.main.url(forResource: "capacitor.config", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let s = (o["server"] as? [String: Any])?["url"] as? String, let u = URL(string: s) { return u }
        return URL(string: "https://academicos-edu.web.app")!
    }()

    /// Call once at launch, before anything reads `KitConfig.current` or `KitTheme`.
    /// The colours are the page's own tokens (src/index.css: --brand #23346b / #a6b6f7, --bg #edf0f6 / #0f1220 and the
    /// status hues), not new ones. The logo, icons and splash are not touched by any of this.
    static func install() {
        KitConfig.current = KitConfig(
            appName: "أكاديمك", baseURL: baseURL,
            accentLight: "#23346B", accentDark: "#A6B6F7",
            backgroundLight: "#EDF0F6", backgroundDark: "#0F1220", cacheNamespace: "academicos")
        KitTheme.palette = KitPalette(
            surface: ("#FCFDFF", "#161A2E"), surfaceRaised: ("#E6EAF3", "#1D2240"),
            separator: ("#D3DAE8", "#2A3050"),
            textPrimary: ("#131A33", "#ECEEFA"), textSecondary: ("#565D78", "#A0A5C2"),
            success: ("#2F6B47", "#8FCCA0"), warning: ("#8F5A14", "#E0B063"),
            danger: ("#A3223F", "#F0829A"), info: ("#1F6A92", "#86BCD6"))
    }
}

// MARK: - Requests travel through the page

/// Every native request is made by the page itself (`window.__nativeRequest`, src/native/nativeData.ts), not by a second
/// network stack. The session is Firebase's: an ID token that renews itself, an App Check token and the device-trust
/// headers all live in the page, and the page adds them (and retries once with a fresh token). The app never sees any of
/// them. The page also refuses anything outside the closed list the native screens use.
final class AcademicWebTransport: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host, host == KitConfig.current.baseURL.host else { return false }
        return request.value(forHTTPHeaderField: "X-Kit-Direct") == nil
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() { work?.cancel() }

    private var work: Task<Void, Never>?

    override func startLoading() {
        let request = self.request
        work = Task { [weak self] in
            let outcome = await Self.run(request)
            guard let self, !Task.isCancelled else { return }
            switch outcome {
            case .failure(let code):
                self.client?.urlProtocol(self, didFailWithError: URLError(code))
            case .success(let status, let type, let data):
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                               headerFields: ["Content-Type": type])!
                self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                self.client?.urlProtocol(self, didLoad: data)
                self.client?.urlProtocolDidFinishLoading(self)
            }
        }
    }

    enum Outcome { case success(Int, String, Data); case failure(URLError.Code) }

    static func body(of request: URLRequest) -> String? {
        if let d = request.httpBody { return String(decoding: d, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open(); defer { stream.close() }
        var data = Data(); var buffer = [UInt8](repeating: 0, count: 8192)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Only these travel from native; the page adds its own (token, App Check, device trust, language).
    static let forwardedHeaders: Set<String> = ["idempotency-key"]

    @MainActor
    static func run(_ request: URLRequest) async -> Outcome {
        guard let url = request.url, let webView = ShellModel.shared.bridge.webView else { return .failure(.notConnectedToInternet) }
        var headers: [String: String] = [:]
        for (k, v) in request.allHTTPHeaderFields ?? [:] where forwardedHeaders.contains(k.lowercased()) { headers[k] = v }
        let path = (url.path.isEmpty ? "/" : url.path) + (url.query.map { "?" + $0 } ?? "")
        let args: [String: Any] = [
            "method": request.httpMethod ?? "GET", "path": path, "headers": headers,
            "body": body(of: request).map { $0 as Any } ?? NSNull(),
            "host": url.host ?? "", "timeout": max(5, request.timeoutInterval)
        ]
        do {
            let any = try await webView.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .page)
            guard let d = any as? [String: Any], let status = (d["status"] as? NSNumber)?.intValue else { return .failure(.networkConnectionLost) }
            switch status {
            case -1: return .failure(.notConnectedToInternet)
            case -2: return .failure(.timedOut)
            default:
                if status < 0 { return .failure(.networkConnectionLost) }
                return .success(status, (d["type"] as? String) ?? "application/json", Data(((d["text"] as? String) ?? "").utf8))
            }
        } catch {
            // The page was navigating or reloading while we asked.
            return .failure(.networkConnectionLost)
        }
    }

    /// Runs inside the page and hands the request to the page's own performer; only the answer comes back.
    static let script = #"""
    if (location.hostname !== host) return { status: -1 };
    const run = window.__nativeRequest;
    if (typeof run !== 'function') return { status: -4 };
    try {
      const r = await run({ method: method, path: path, body: body, headers: headers, timeoutMs: timeout * 1000 });
      return { status: r.status, type: r.type, text: r.text };
    } catch (e) {
      return { status: (e && e.name === 'AbortError') ? -2 : -3 };
    }
    """#
}

// MARK: - The page, as the native screens see it

/// Who is signed in, in which language, and where the page is, as the page itself says it (`window.__nativeData`).
@MainActor
final class AcademicNative: ObservableObject {
    static let shared = AcademicNative()

    let session: KitSession
    /// Who the page says is signed in (nil: signed out, or the page has not said yet).
    @Published private(set) var account: String?
    @Published private(set) var role: String?
    @Published private(set) var locale = "ar"
    @Published private(set) var pagePath = ""
    @Published private(set) var demo = false
    /// The page has published its data at least once (so «signed out» is a fact, not a wait).
    @Published private(set) var settled = false
    /// Unread notifications (the bell's badge), kept by the notifications screen.
    @Published var unread = 0
    /// Destinations whose person chose «افتح في الويب»: the page is on screen there, not the native layer.
    @Published var webForced: Set<String> = []

    /// A destination the native side has just asked the page to open (so the right layer is up before the page answers).
    @Published private(set) var requested: String?
    private var requestTask: Task<Void, Never>?
    private var sawSignedIn = false
    private static let lastAccountKey = "academicos.native.lastAccount"
    private var expiry: AnyCancellable?

    var api: KitAPI { session.api }
    var store: KitStore { session.store }
    var english: Bool { APLang.isEnglish(locale) }
    var supported: Bool { APLang.supports(locale) }
    var isSignedIn: Bool { account != nil }

    init() {
        AcademicConfig.install()
        let cfg = URLSessionConfiguration.default
        cfg.protocolClasses = [AcademicWebTransport.self] + (cfg.protocolClasses ?? [])
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = KitSession(config: KitConfig.current, configuration: cfg)
        // The last signed-in person keeps their folder until the page says otherwise.
        if let last = UserDefaults.standard.string(forKey: Self.lastAccountKey) { store.identity = last; account = last }
        // A 401 on a native request: the page learns it too (its own token logic runs), so it shows its sign-in.
        expiry = NotificationCenter.default.publisher(for: KitSession.didExpire).sink { _ in }
    }

    /// Called by the shell every time the page publishes.
    func receive(_ raw: Any?) {
        guard let data = APPageData(raw) else {
            // The page published nothing (a sign-in screen, a layout without the app shell): no native layer.
            if pagePath != "" { pagePath = "" }
            return
        }
        if role != data.role { role = data.role }
        if demo != data.demo { demo = data.demo }
        if locale != data.locale {
            locale = data.locale
            KitConfig.english = APLang.isEnglish(data.locale)
        }
        if pagePath != data.path { pagePath = data.path }
        if let r = requested, r == data.path { requested = nil }
        adopt(account: data.authenticated ? data.account : nil)
        if !settled { settled = true }
    }

    /// A different person than the last one never sees the last one's readings: that folder is erased at once.
    /// A signed-out reading (also what the page says for a moment at launch) hides the cache without erasing it,
    /// unless this very run saw the person signed in: then it is a real sign-out and nothing is left behind.
    private func adopt(account next: String?) {
        if let next {
            if let old = UserDefaults.standard.string(forKey: Self.lastAccountKey), old != next {
                store.eraseAll(); AcademicCompanion.shared.forget()
                ProjectsData.shared.reset(); NoticesData.shared.reset(); CoursesData.shared.reset()   // the last person's lists leave memory too
                unread = 0
            }
            store.identity = next
            UserDefaults.standard.set(next, forKey: Self.lastAccountKey)
            let firstReading = !sawSignedIn
            sawSignedIn = true
            if account != next { account = next }
            // Once per launch the notices are read, so the widget and Spotlight are fresh before the person opens that screen.
            if firstReading { Task { await NoticesData.shared.load() } }
        } else {
            if sawSignedIn {
                store.eraseAll()
                UserDefaults.standard.removeObject(forKey: Self.lastAccountKey)
                sawSignedIn = false
                AcademicCompanion.shared.forget()
                unread = 0
                ProjectsData.shared.reset(); NoticesData.shared.reset(); CoursesData.shared.reset()
            }
            store.identity = nil
            if account != nil { account = nil }
        }
    }

    /// The page is on the root of this destination (not deeper, not elsewhere), or has just been asked to go there.
    func pageIsAt(_ id: String) -> Bool { APScreen.isAtRoot(pagePath: requested ?? pagePath, destination: id) }

    /// The native layer is shown for this destination: a signed-in person, a supported language, a role that owns a native
    /// screen here, the page sitting on that root, and no «افتح في الويب» in force.
    func showsNative(for id: String?) -> APScreen? {
        guard settled, isSignedIn, supported, let id,
              let screen = APScreen.screen(for: id, role: role), APScreen.nativeScreens.contains(screen),
              pageIsAt(id), !webForced.contains(APPageData.normalize(id)) else { return nil }
        return screen
    }

    /// The page is on a web screen of this destination (a project, a course, or the screen chosen on the web):
    /// a capsule offers the way back to the native one.
    func offersReturn(to id: String?) -> Bool {
        guard settled, isSignedIn, supported, let id, let screen = APScreen.screen(for: id, role: role),
              APScreen.nativeScreens.contains(screen), !pagePath.isEmpty else { return false }
        return webForced.contains(APPageData.normalize(id)) || !pageIsAt(id)
    }

    // MARK: Native -> page

    /// Say which route the page is about to show: the native layer for it appears at once, or steps aside at once.
    func expect(_ path: String) {
        requested = APPageData.normalize(path)
        // Choosing a destination again brings its native screen back, even after «افتح في الويب».
        webForced.remove(APPageData.normalize(path))
        requestTask?.cancel()
        requestTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.requested = nil }
        }
    }

    /// Open a route of the page itself (a project, a course): the page navigates, so the native layer steps aside.
    func openInPage(_ path: String) {
        guard let safe = APNotices.safeTarget(path) else { return }
        KitHaptics.select()
        ShellModel.shared.openDestination(safe)
    }

    /// «افتح هذه الشاشة في الويب»: the page stays on this destination and the native layer lifts.
    func forceWeb(_ id: String) {
        KitHaptics.select()
        webForced.insert(APPageData.normalize(id))
    }

    /// Back from the web screen to the native one: the page goes to the destination's root.
    func returnToNative(_ id: String) {
        KitHaptics.select()
        webForced.remove(APPageData.normalize(id))
        ShellModel.shared.openDestination(APPageData.normalize(id))
    }
}
