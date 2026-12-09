import Foundation

// MARK: - The Mac app's rules, as plain functions (tested in apple/NativeTests)
//
// Nothing here knows about WebKit or AppKit: where a link may go, what a download is called, which theme the page
// is told, which page is reopened at launch. The window code asks; these answer.

/// Where a navigation of the web view may go.
enum MacNavigation {
    enum Verdict: Equatable {
        /// Stays in the web view.
        case allow
        /// Leaves for the person's default browser (or mail, phone...).
        case external
        /// Goes nowhere.
        case cancel
    }

    /// Schemes the system opens itself.
    static let systemSchemes: Set<String> = ["mailto", "tel", "sms", "facetime", "facetime-audio"]

    /// The allowlist is for the MAIN frame only: what the window itself shows is always the app's own site.
    /// Frames inside a page (App Check, an embedded player) are the page's business, as in any browser.
    static func decide(url: URL?, isMainFrame: Bool, siteHost: String) -> Verdict {
        guard let url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if !isMainFrame { return scheme == "file" ? .cancel : .allow }
        switch scheme {
        case "about", "blob", "data":
            return .allow
        case "https":
            return isSite(url, siteHost: siteHost) ? .allow : .external
        case "http":
            return .external
        default:
            return systemSchemes.contains(scheme) ? .external : .cancel
        }
    }

    /// The app's own site: exactly its host, over https. No wildcard, no parent domain.
    static func isSite(_ url: URL, siteHost: String) -> Bool {
        url.scheme?.lowercased() == "https" && !siteHost.isEmpty && url.host?.lowercased() == siteHost.lowercased()
    }

    /// A window the page asks for (window.open, target=_blank): the site's own pages and blank documents the page
    /// writes itself open in a child web view of the app; everything else leaves for the browser.
    static func opensChild(url: URL?, siteHost: String) -> Bool {
        guard let url, !url.absoluteString.isEmpty else { return true }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "about" || scheme == "blob" { return true }
        return isSite(url, siteHost: siteHost)
    }
}

/// What a downloaded file is called on disk.
enum MacDownloads {
    /// A name the server (or the page) suggested, made safe for a folder: no path, no hidden file, a sane length.
    static func safeName(_ suggested: String, fallback: String = "download") -> String {
        var name = suggested.replacingOccurrences(of: "\\", with: "/")
        name = name.split(separator: "/", omittingEmptySubsequences: true).last.map(String.init) ?? ""
        name = String(name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && $0 != ":" })
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { return fallback }
        if name.count > 120 {
            let ext = (name as NSString).pathExtension
            let stem = String((name as NSString).deletingPathExtension.prefix(100))
            name = ext.isEmpty || ext.count > 12 ? stem : stem + "." + ext
        }
        return name
    }

    /// The server said «attachment», or the web view cannot show this type: it is a file to keep, not a page.
    static func isAttachment(contentDisposition: String?, canShow: Bool) -> Bool {
        if !canShow { return true }
        return (contentDisposition ?? "").trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("attachment")
    }
}

/// «المظهر»: the page owns the choice (its account menu), the Mac settings change the same one.
enum MacTheme {
    static let storageKey = "academicos-theme"

    /// What the page publishes (`auto` / `light` / `dark`), anything else read as `auto`.
    static func normalize(_ pref: String?) -> String {
        switch (pref ?? "").lowercased() {
        case "light": return "light"
        case "dark": return "dark"
        default: return "auto"
        }
    }

    /// What the page stores for it (src/contexts/AppContext.tsx: `system` | `light` | `dark`).
    static func webValue(_ pref: String) -> String {
        let p = normalize(pref)
        return p == "auto" ? "system" : p
    }

    /// Tells the page through the very door another tab of the site would use: its stored choice and a storage event.
    static func pushScript(_ pref: String) -> String {
        let v = webValue(pref)
        return "(function(){try{localStorage.setItem('\(storageKey)','\(v)');"
            + "window.dispatchEvent(new StorageEvent('storage',{key:'\(storageKey)',newValue:'\(v)'}));}catch(e){}})();"
    }
}

/// The page reopened at launch: the one the person was on, when it is still one of the site's own.
enum MacRestore {
    static func url(saved: String?, site: URL) -> URL? {
        guard let saved, let url = URL(string: saved), let host = site.host,
              MacNavigation.isSite(url, siteHost: host), !url.path.isEmpty, url.path != "/" else { return nil }
        return url
    }

    static func shouldRemember(_ url: URL?, site: URL) -> Bool {
        guard let url, let host = site.host else { return false }
        return MacNavigation.isSite(url, siteHost: host)
    }
}

/// ⌘1…⌘9 for the first nine destinations, in the page's own order.
enum MacShortcuts {
    static func digit(forIndex index: Int) -> Character? {
        (0..<9).contains(index) ? Character(String(index + 1)) : nil
    }
}
