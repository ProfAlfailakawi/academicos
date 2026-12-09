import SwiftUI
import AppKit
import WebKit
import Combine
import UniformTypeIdentifiers

// MARK: - The web container
//
// One WKWebView holds the page and its session for the whole app. Everything a browser tab gives a site and a bare
// WKWebView does not is provided here, inside the same window: JavaScript dialogs, file pickers, child windows the
// page opens, downloads (with a save panel), printing, and links that leave for the default browser.
// The window itself only ever shows the app's own site: the allowlist is applied to main-frame navigations.

struct MacToast: Identifiable, Equatable {
    enum Kind: Equatable {
        case downloading(String)
        case downloaded(URL)
        case failed(String)
        case info(String)
    }
    let id = UUID()
    var kind: Kind
}

enum MacWebFailure: Equatable { case offline, failed }

@MainActor
final class MacWebHost: NSObject, ObservableObject {
    @Published private(set) var loading = true
    @Published private(set) var progress: Double = 0
    @Published private(set) var failure: MacWebFailure?
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var online = true
    @Published private(set) var findMisses = false
    /// The find bar (⌥⌘F) and what it last searched for.
    @Published var findBarVisible = false
    @Published var findText = ""
    @Published var toast: MacToast?
    /// A finished download the person asked to look at (Quick Look).
    @Published var preview: URL?

    static let lastURLKey = "mac.shell.lastURL"
    private static let printHandler = "nativePrint"
    private var site: URL { AcademicConfig.baseURL }
    private var siteHost: String { site.host ?? "" }

    private var view: WKWebView?
    private var bag = Set<AnyCancellable>()
    private let network = NetworkWatcher()
    private var popups: [MacPopup] = []
    private var downloads: [ObjectIdentifier: URL] = [:]
    private var printBridge: PrintBridge?

    /// The page's web view (nil until the window first asks for it).
    var webView: WKWebView? { view }

    // MARK: Lifecycle

    /// Builds the web view once and opens the page the person was on (or the home page).
    @discardableResult
    func start() -> WKWebView {
        if let view { return view }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15 AcademicOSMac"
        configuration.preferences.isElementFullscreenEnabled = true
        // A page may open a window only from a click the person made, never on its own.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        installFlag(on: configuration.userContentController)
        installPrintBridge(on: configuration.userContentController)
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.allowsMagnification = true
        web.underPageBackgroundColor = NSColor(KitTheme.background)
        #if DEBUG
        web.isInspectable = true
        #endif
        view = web
        ShellScript.install(on: web)

        web.publisher(for: \.estimatedProgress).receive(on: RunLoop.main).sink { [weak self] in self?.progress = $0 }.store(in: &bag)
        web.publisher(for: \.isLoading).receive(on: RunLoop.main).sink { [weak self] in self?.loading = $0 }.store(in: &bag)
        web.publisher(for: \.canGoBack).receive(on: RunLoop.main).sink { [weak self] in self?.canGoBack = $0 }.store(in: &bag)
        web.publisher(for: \.canGoForward).receive(on: RunLoop.main).sink { [weak self] in self?.canGoForward = $0 }.store(in: &bag)
        web.publisher(for: \.url).receive(on: RunLoop.main).sink { [weak self] url in
            guard let self, MacRestore.shouldRemember(url, site: self.site), let url else { return }
            UserDefaults.standard.set(url.absoluteString, forKey: Self.lastURLKey)
        }.store(in: &bag)

        network.onChange = { [weak self] online in
            guard let self else { return }
            self.online = online
            if online, self.failure != nil { self.retry() }
        }
        network.start()

        let first = MacRestore.url(saved: UserDefaults.standard.string(forKey: Self.lastURLKey), site: site) ?? site
        web.load(URLRequest(url: first, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 45))
        return web
    }

    private func installFlag(on controller: WKUserContentController) {
        // The page hides purchase surfaces inside Apple's apps (App Store 3.1.1); it reads this to know it is in one.
        let flag = "window.__appleMacShell = true;"
        controller.addUserScript(WKUserScript(source: flag, injectionTime: .atDocumentStart, forMainFrameOnly: false))
    }

    /// The window's own web view only: a child window gets no script channel at all (it prints from its own button).
    private func installPrintBridge(on controller: WKUserContentController) {
        // window.print() does nothing in a bare WKWebView: it opens the Mac print panel for the page.
        let bridge = PrintBridge(host: self)
        printBridge = bridge
        controller.add(bridge, name: Self.printHandler)
        let js = "window.print = function () { try { window.webkit.messageHandlers.\(Self.printHandler).postMessage(1); } catch (e) {} };"
        controller.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    }

    /// The main frame of the window's own web view, on the app's own site: the only sender any bridge message is taken from.
    fileprivate func isTrusted(_ message: WKScriptMessage) -> Bool {
        let origin = message.frameInfo.securityOrigin
        return message.frameInfo.isMainFrame && message.webView === view
            && origin.protocol.lowercased() == "https" && origin.host.lowercased() == siteHost.lowercased()
    }

    /// A request from the main frame of one of the app's own pages (the window's, or a child window's).
    private func fromSite(_ action: WKNavigationAction) -> Bool {
        let source: WKFrameInfo? = action.sourceFrame
        guard let source, source.isMainFrame else { return false }
        return source.securityOrigin.protocol.lowercased() == "https" && source.securityOrigin.host.lowercased() == siteHost.lowercased()
    }

    // MARK: Commands

    func goHome() { failure = nil; view?.load(URLRequest(url: site)) }
    func goBack() { if view?.canGoBack == true { view?.goBack() } }
    func goForward() { if view?.canGoForward == true { view?.goForward() } }

    func reload() {
        failure = nil
        if let url = view?.url, MacNavigation.isSite(url, siteHost: siteHost) { view?.reload() } else { goHome() }
    }

    func retry() { reload() }

    func openInBrowser() { NSWorkspace.shared.open(view?.url ?? site) }

    func zoom(_ step: Double?) {
        guard let view else { return }
        view.pageZoom = step.map { min(3, max(0.5, view.pageZoom + $0)) } ?? 1
    }

    func printPage() { if let view { runPrint(view) } }

    /// Find in the page. `backwards` walks to the previous match.
    func find(_ text: String, backwards: Bool = false) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let view, !q.isEmpty else { findMisses = false; return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.wraps = true
        config.caseSensitive = false
        view.find(q, configuration: config) { [weak self] result in
            Task { @MainActor in self?.findMisses = !result.matchFound }
        }
    }

    func clearFind() { findMisses = false }

    // MARK: Files dropped on the window

    /// The most a dropped file may weigh to be handed to the page (the page's own limits still apply after).
    static let dropLimit = 25 * 1024 * 1024

    /// Files dropped where the page does not take them itself (a native screen, the sidebar): they go to the page's own
    /// file field, exactly as if chosen in its open panel. With no file field on the page, the person is told where to drop.
    func deliverDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard let view, MacRestore.shouldRemember(view.url, site: site) else { return }
        var files: [[String: String]] = []
        var skipped = 0
        for url in urls.prefix(10) {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size > 0, size <= Self.dropLimit, let data = try? Data(contentsOf: url) else { skipped += 1; continue }
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            files.append(["name": MacDownloads.safeName(url.lastPathComponent, fallback: "file"), "type": type, "b64": data.base64EncodedString()])
        }
        guard !files.isEmpty else {
            toast = MacToast(kind: .failed(say("الملف أكبر من المسموح أو تعذّرت قراءته.", "The file is too large or could not be read.")))
            return
        }
        let js = """
        var inputs = Array.prototype.slice.call(document.querySelectorAll('input[type=file]')).filter(function (i) { return !i.disabled; });
        if (!inputs.length) return 0;
        var input = inputs.filter(function (i) { return i.offsetParent !== null; })[0] || inputs[0];
        var list = input.multiple ? files : files.slice(0, 1);
        var dt = new DataTransfer();
        list.forEach(function (f) {
          var bin = atob(f.b64), bytes = new Uint8Array(bin.length);
          for (var i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
          dt.items.add(new File([bytes], f.name, { type: f.type }));
        });
        input.files = dt.files;
        input.dispatchEvent(new Event('input', { bubbles: true }));
        input.dispatchEvent(new Event('change', { bubbles: true }));
        return list.length;
        """
        view.callAsyncJavaScript(js, arguments: ["files": files], in: nil, in: .page) { [weak self] result in
            guard let self else { return }
            let taken = (try? result.get()) as? Int ?? 0
            if taken > 0 {
                let note = skipped > 0 ? self.say("أُرفق \(taken) وتُرك \(skipped) (حجم كبير).", "Attached \(taken), skipped \(skipped) (too large).")
                                       : self.say("أُرفق \(taken) في حقل الرفع في الصفحة.", "Attached \(taken) to the page's upload field.")
                self.toast = MacToast(kind: .info(note))
            } else {
                self.toast = MacToast(kind: .info(self.say("افتح صفحة الرفع ثم أفلت الملفات عليها.", "Open an upload page, then drop the files on it.")))
            }
        }
    }

    // MARK: Printing

    fileprivate func runPrint(_ web: WKWebView) {
        guard let window = web.window else { return }
        let info = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = false
        let operation = web.printOperation(with: info)
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.view?.frame = web.bounds
        operation.runModal(for: window, delegate: self, didRun: #selector(printDidRun(_:success:contextInfo:)), contextInfo: nil)
    }

    @objc private func printDidRun(_ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?) {
        view?.evaluateJavaScript("window.dispatchEvent(new Event('afterprint'))", completionHandler: nil)
    }

    private final class PrintBridge: NSObject, WKScriptMessageHandler {
        weak var host: MacWebHost?
        init(host: MacWebHost) { self.host = host }
        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            Task { @MainActor [weak self] in
                guard let host = self?.host, host.isTrusted(message), let web = host.webView else { return }
                host.runPrint(web)
            }
        }
    }

    // MARK: Child windows (window.open, target=_blank on the site's own pages)

    fileprivate func close(popup web: WKWebView) {
        guard let i = popups.firstIndex(where: { $0.webView === web }) else { return }
        popups.remove(at: i).dismiss()
    }

    private func isMain(_ web: WKWebView) -> Bool { web === view }

    // MARK: Words

    fileprivate func say(_ ar: String, _ en: String) -> String { ShellText.say(ar, en) }

    fileprivate func sheet(_ alert: NSAlert, for web: WKWebView, _ done: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = web.window { alert.beginSheetModal(for: window, completionHandler: done) }
        else { done(alert.runModal()) }
    }
}

// MARK: - Navigation

extension MacWebHost: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        // No target frame: the page asks for a new window, and `createWebViewWith` answers that (child view or browser).
        let mainFrame = action.targetFrame?.isMainFrame ?? true
        let verdict = MacNavigation.decide(url: action.request.url, isMainFrame: mainFrame, siteHost: siteHost)
        if action.targetFrame == nil {
            decisionHandler(verdict == .cancel ? .cancel : .allow)
            return
        }
        switch verdict {
        case .allow:
            decisionHandler(.allow)
        case .external:
            if let url = action.request.url { NSWorkspace.shared.open(url) }
            decisionHandler(.cancel)
            // A child window that only existed to leave the app has nothing left to show.
            if !isMain(webView), webView.url == nil || webView.url?.scheme == "about" { close(popup: webView) }
        case .cancel:
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
        decisionHandler(MacDownloads.isAttachment(contentDisposition: disposition, canShow: response.canShowMIMEType) ? .download : .allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { download.delegate = self }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { download.delegate = self }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if isMain(webView) { failure = nil }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        record(error, from: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        record(error, from: webView)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if isMain(webView) { reload() } else { close(popup: webView) }
    }

    private func record(_ error: Error, from webView: WKWebView) {
        let e = error as NSError
        // A navigation the person (or a download) interrupted is not a failure.
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" && (e.code == 102 || e.code == 204) { return }
        guard isMain(webView) else { return }
        let offline = e.domain == NSURLErrorDomain && [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
                                                       NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                                                       NSURLErrorDNSLookupFailed, NSURLErrorInternationalRoamingOff,
                                                       NSURLErrorDataNotAllowed].contains(e.code)
        failure = offline || !online ? .offline : .failed
    }
}

// MARK: - Dialogs, file pickers, child windows, permissions

extension MacWebHost: WKUIDelegate {
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = ShellBrand.name
        alert.informativeText = message
        alert.addButton(withTitle: say("حسنًا", "OK"))
        sheet(alert, for: webView) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = ShellBrand.name
        alert.informativeText = message
        alert.addButton(withTitle: say("موافق", "OK"))
        alert.addButton(withTitle: say("إلغاء", "Cancel"))
        sheet(alert, for: webView) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = NSAlert()
        alert.messageText = ShellBrand.name
        alert.informativeText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: say("موافق", "OK"))
        alert.addButton(withTitle: say("إلغاء", "Cancel"))
        sheet(alert, for: webView) { completionHandler($0 == .alertFirstButtonReturn ? field.stringValue : nil) }
    }

    /// <input type="file">: the Mac's own open panel (documents, PDFs, several at once when the page allows it).
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.resolvesAliases = true
        panel.prompt = say("اختيار", "Choose")
        panel.message = parameters.allowsMultipleSelection ? say("اختر الملفات التي تريد رفعها", "Choose the files to upload")
                                                           : say("اختر الملف الذي تريد رفعه", "Choose the file to upload")
        let done: (NSApplication.ModalResponse) -> Void = { completionHandler($0 == .OK ? panel.urls : nil) }
        if let window = webView.window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let url = action.request.url
        // Only the main frame of the app's own page may open a window inside the app.
        guard fromSite(action), MacNavigation.opensChild(url: url, siteHost: siteHost) else {
            if let url, MacNavigation.decide(url: url, isMainFrame: true, siteHost: siteHost) == .external { NSWorkspace.shared.open(url) }
            return nil
        }
        guard let parent = view?.window ?? webView.window else { return nil }
        // One child window at a time: a second one replaces the first cleanly.
        for old in popups { old.dismiss() }
        popups.removeAll()
        // The child shares the page's session and process, but no script channel of the shell (no page script, no
        // print bridge): its messages are never taken. Only the App Store flag applies to it.
        let controller = WKUserContentController()
        installFlag(on: controller)
        configuration.userContentController = controller
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let child = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 680), configuration: configuration)
        child.navigationDelegate = self
        child.uiDelegate = self
        child.allowsMagnification = true
        let popup = MacPopup(webView: child, parent: parent) { [weak self, weak child] in
            if let child { self?.close(popup: child) }
        }
        popups.append(popup)
        popup.present()
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if !isMain(webView) { close(popup: webView) }
    }

    /// The site never asks for the camera or the microphone on the Mac (no entitlement is requested for them), so no
    /// frame, the app's own main frame included, is ever granted them.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
    }
}

// MARK: - Downloads

extension MacWebHost: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let name = MacDownloads.safeName(suggestedFilename)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.prompt = say("حفظ", "Save")
        panel.message = say("اختر مكان حفظ الملف", "Choose where to save the file")
        let key = ObjectIdentifier(download)
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let url = panel.url else { completionHandler(nil); return }
            // The panel already asked before replacing; WebKit itself refuses to write over a file.
            try? FileManager.default.removeItem(at: url)
            self?.downloads[key] = url
            self?.toast = MacToast(kind: .downloading(url.lastPathComponent))
            completionHandler(url)
        }
        if let window = download.webView?.window ?? view?.window { panel.beginSheetModal(for: window, completionHandler: done) }
        else { done(panel.runModal()) }
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
        toast = MacToast(kind: .downloaded(url))
        if let web = download.webView, !isMain(web), web.url == nil || web.url?.scheme == "about" { close(popup: web) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let had = downloads.removeValue(forKey: ObjectIdentifier(download)) != nil
        // Cancelling the save panel is a choice, not a failure.
        if had || (error as NSError).code != NSURLErrorCancelled {
            toast = MacToast(kind: .failed(say("تعذّر تنزيل الملف. أعد المحاولة.", "The file could not be downloaded. Try again.")))
        }
    }
}

// MARK: - A child window of the page, as a sheet of the main window

@MainActor
final class MacPopup {
    let webView: WKWebView
    private weak var parent: NSWindow?
    private let window: NSWindow
    private var title: NSKeyValueObservation?

    init(webView: WKWebView, parent: NSWindow, close: @escaping () -> Void) {
        self.webView = webView
        self.parent = parent
        let width = min(960, max(560, parent.frame.width - 120))
        let height = min(720, max(420, parent.frame.height - 100))
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                          styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: MacPopupView(webView: webView, close: close))
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        window.contentView = host
    }

    func present() { parent?.beginSheet(window, completionHandler: nil) }

    func dismiss() {
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
        if let parent, window.sheetParent === parent { parent.endSheet(window) } else { window.orderOut(nil) }
    }
}

private struct MacPopupView: View {
    let webView: WKWebView
    let close: () -> Void
    @ObservedObject private var shell = ShellModel.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "macwindow.on.rectangle").foregroundStyle(KitTheme.accent).accessibilityHidden(true)
                Text(ShellBrand.name).font(.headline)
                Spacer()
                Button(ShellText.say("طباعة", "Print")) { ShellModel.shared.bridge.printChild(webView) }
                Button(ShellText.say("تم", "Done"), action: close)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.borderedProminent).tint(KitTheme.brand)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.bar)
            Divider()
            MacWebSurface(webView: webView)
        }
        .frame(minWidth: 560, minHeight: 420)
        .environment(\.layoutDirection, shell.english ? .leftToRight : .rightToLeft)
    }
}

extension MacWebHost {
    func printChild(_ web: WKWebView) { runPrint(web) }
}

/// Puts an existing WKWebView into SwiftUI without ever recreating it.
struct MacWebSurface: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        attach(to: container)
        return container
    }
    func updateNSView(_ container: NSView, context: Context) {
        if webView.superview !== container { attach(to: container) }
    }
    private func attach(to container: NSView) {
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }
}
