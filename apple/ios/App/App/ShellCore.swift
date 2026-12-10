import SwiftUI
import WebKit

// MARK: - The shell's platform-neutral core (shared by the iOS app and the Mac app)
//
// The words, the destination model and the page script are the same on every Apple platform: the page publishes
// its own destinations (src/native/nativeNav.ts) and the shell presses the page's own controls. Only the chrome
// around them differs (NativeShell.swift on iOS / iPadOS, apple/macos on the Mac).

/// The shell's own words. They follow the page's language (ShellModel.english), like the page does.
enum ShellText {
    nonisolated(unsafe) static var english = false
    static func say(_ ar: String, _ en: String) -> String { english ? en : ar }
    static var more: String { say("المزيد", "More") }
    static var search: String { say("بحث سريع", "Quick search") }
    static var account: String { say("الحساب والإعدادات", "Account & settings") }
    static var assistant: String { say("المساعد", "Assistant") }
    static var goMenu: String { say("انتقال", "Go") }
}

struct ShellNavItem: Identifiable, Hashable {
    let id: String
    let label: String
    let badge: Int
    /// SF Symbol chosen by the web app for this destination.
    var symbol: String = "square.grid.2x2"
    /// The web app asks for this destination in the iPhone tab bar (at most four).
    var tab: Bool = false
    /// Section title in «المزيد» and the sidebar.
    var group: String = ""
}

struct ShellRequest: Equatable {
    let id: String
    let at = Date()
}

/// Where the web view currently sits; the page's stylesheet hides the web
/// controls the native chrome replaces in that position.
enum ShellPlacement: String {
    case bare = ""        // signed out, student, loading: the page as it is today
    case tabs             // root of an iPhone tab
    case stack            // pushed from «المزيد», under a native navigation bar
    case split            // detail column of the split view
}

enum ShellBrand {
    static let name = "أكاديمك"
    static let mark = "أ"
    static let primary = Color(red: 0.118, green: 0.310, blue: 0.549)
    static let deep = Color(red: 0.055, green: 0.102, blue: 0.169)
    static let menuID = "com.dralfailakawi.academicos.go"
}

// MARK: - The page script (read the web's own dock; press its own controls)

enum ShellScript {
    static let handlerName = "nativeShell"
    static let moreID = "__more"
    static let accountID = "__account"
    static let searchID = "__search"
    /// The assistant sheet (native only: never sent to the page). Same value as AcademicQuickOpen.assistant.
    static let assistantID = "__assistant"
    /// Read at document start so a reload keeps the right chrome hidden.
    static var placement: ShellPlacement = .bare
    private static var handler: Handler?

    static func install(on webView: WKWebView) {
        let controller = webView.configuration.userContentController
        controller.removeScriptMessageHandler(forName: handlerName)
        let h = Handler(webView: webView)
        handler = h
        controller.add(h, name: handlerName)
        let js = source.replacingOccurrences(of: "__PLACEMENT__", with: placement.rawValue)
        controller.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // The first document may already be loading: run once now as well (idempotent).
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private final class Handler: NSObject, WKScriptMessageHandler {
        weak var webView: WKWebView?
        init(webView: WKWebView) { self.webView = webView }
        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            // The main frame of the shell's own web view, on the app's own site: nothing else speaks for the page.
            let origin = message.frameInfo.securityOrigin
            guard message.frameInfo.isMainFrame, message.webView === webView,
                  origin.protocol.lowercased() == "https",
                  origin.host.lowercased() == (AcademicConfig.baseURL.host ?? "").lowercased() else { return }
            let body = message.body
            Task { @MainActor in ShellModel.shared.receive(body) }
        }
    }

    // CSS: only hides the web dock the native chrome now provides, and only while
    // the page is inside the native shell (html[data-native-shell]).
    private static let source = #"""
    (function () {
      if (window.__nativeShell) return;
      var MH = window.webkit && window.webkit.messageHandlers;
      if (!MH || !MH.nativeShell) return;
      var root = document.documentElement;
      // This build has the native assistant: the page leaves ⌘K to the app while its chrome is up (src/components/Layout.tsx).
      root.setAttribute('data-native-assistant', '');
      // The web app publishes its own destinations (src/native/nativeNav.ts):
      //   window.__nativeNav = { items:[{id,label,badge,symbol,tab,group}], active, themePref, search }
      //   window.__nativeNavActions = { open(id), account(), search() }
      // and fires 'native-nav' whenever they change. Signed out (or a role that gets no
      // native chrome) = no items: the page is shown bare.
      var STYLE = ["nav.mobile-dock"];
      function ensureStyle() {
        if (document.getElementById('native-shell-style')) return;
        var s = document.createElement('style');
        s.id = 'native-shell-style';
        s.textContent = STYLE.map(function (sel) { return 'html[data-native-shell] ' + sel + '{display:none!important}'; }).join('\n');
        (document.head || root).appendChild(s);
      }
      function place(p) {
        if (p) root.setAttribute('data-native-shell', p); else root.removeAttribute('data-native-shell');
        try { window.dispatchEvent(new CustomEvent('native-shell-place', { detail: p || '' })); } catch (e) {}
        schedule();
      }
      function read() {
        var n = window.__nativeNav || {};
        var items = Array.isArray(n.items) ? n.items : [];
        return { dock: items.map(function (i) { return { id: String(i.id), label: String(i.label || i.id), badge: Number(i.badge) || 0,
                   symbol: String(i.symbol || 'square.grid.2x2'), tab: !!i.tab, group: String(i.group || '') }; }),
                 active: items.length ? (n.active || null) : null,
                 themePref: n.themePref || null, search: !!n.search, lang: String(root.lang || ''),
                 data: window.__nativeData || null };
      }
      var last = '', timer = 0;
      function send() {
        timer = 0;
        var json = JSON.stringify(read());
        if (json === last) return;
        last = json;
        post(JSON.parse(json));
      }
      function schedule() { if (!timer) timer = setTimeout(send, 80); }
      function post(msg) { try { MH.nativeShell.postMessage(msg); } catch (e) {} }
      function watchReady() {
        var tries = 0;
        (function look() {
          var r = document.getElementById('root') || document.body;
          if (r && r.firstElementChild && r.textContent.trim().length > 0) {
            requestAnimationFrame(function () { requestAnimationFrame(function () { post({ kind: 'ready' }); }); });
            return;
          }
          if (++tries < 300) setTimeout(look, 100); else post({ kind: 'ready' });
        })();
      }
      function act(name, arg) { var a = window.__nativeNavActions; if (a && typeof a[name] === 'function') { a[name](arg); schedule(); } }
      window.__nativeShell = {
        place: place,
        dock: function (id) { act('open', id); },
        search: function () { act('search'); },
        account: function () { act('account'); },
        refresh: function () { last = ''; schedule(); }
      };
      function start() {
        ensureStyle();
        place('__PLACEMENT__');
        window.addEventListener('native-nav', schedule);
        window.addEventListener('native-data', schedule);
        window.addEventListener('storage', schedule);
        schedule();
        watchReady();
      }
      if (document.body) start(); else document.addEventListener('DOMContentLoaded', start);
    })();
    """#
}
@MainActor
enum ShellSymbols {
    static func symbol(for id: String) -> String {
        switch id {
        case ShellScript.searchID: return "magnifyingglass"
        case ShellScript.moreID: return "ellipsis.circle"
        case ShellScript.accountID: return "person.crop.circle"
        case ShellScript.assistantID: return "text.bubble"
        default: return ShellModel.shared.destinations.first { $0.id == id }?.symbol ?? "square.grid.2x2"
        }
    }
}
