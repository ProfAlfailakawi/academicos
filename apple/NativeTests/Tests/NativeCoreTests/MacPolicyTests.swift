import XCTest
@testable import MacLogic

/// The Mac app's rules (apple/macos/Sources/MacPolicy.swift).
final class MacPolicyTests: XCTestCase {
    private let host = "academicos-edu.web.app"
    private func u(_ s: String) -> URL { URL(string: s)! }

    func testOnlyTheSiteItselfStaysInTheWindow() {
        XCTAssertEqual(MacNavigation.decide(url: u("https://academicos-edu.web.app/courses"), isMainFrame: true, siteHost: host), .allow)
        XCTAssertEqual(MacNavigation.decide(url: u("https://evil.academicos-edu.web.app.example.com/"), isMainFrame: true, siteHost: host), .external)
        XCTAssertEqual(MacNavigation.decide(url: u("https://academicos-3991f.firebaseapp.com/"), isMainFrame: true, siteHost: host), .external)
        XCTAssertEqual(MacNavigation.decide(url: u("https://www.googleapis.com/x"), isMainFrame: true, siteHost: host), .external)
        XCTAssertEqual(MacNavigation.decide(url: u("http://academicos-edu.web.app/"), isMainFrame: true, siteHost: host), .external)
        XCTAssertEqual(MacNavigation.decide(url: u("mailto:a@b.c"), isMainFrame: true, siteHost: host), .external)
        XCTAssertEqual(MacNavigation.decide(url: u("file:///etc/passwd"), isMainFrame: true, siteHost: host), .cancel)
        XCTAssertEqual(MacNavigation.decide(url: u("javascript:alert(1)"), isMainFrame: true, siteHost: host), .cancel)
        XCTAssertEqual(MacNavigation.decide(url: nil, isMainFrame: true, siteHost: host), .cancel)
    }

    func testFramesAreThePagesBusiness() {
        XCTAssertEqual(MacNavigation.decide(url: u("https://www.google.com/recaptcha/api2/anchor"), isMainFrame: false, siteHost: host), .allow)
        XCTAssertEqual(MacNavigation.decide(url: u("file:///tmp/x"), isMainFrame: false, siteHost: host), .cancel)
    }

    func testChildWindows() {
        XCTAssertTrue(MacNavigation.opensChild(url: u("https://academicos-edu.web.app/report"), siteHost: host))
        XCTAssertTrue(MacNavigation.opensChild(url: u("about:blank"), siteHost: host))
        XCTAssertTrue(MacNavigation.opensChild(url: nil, siteHost: host))
        XCTAssertFalse(MacNavigation.opensChild(url: u("https://example.com/"), siteHost: host))
    }

    func testDownloads() {
        XCTAssertEqual(MacDownloads.safeName("../../etc/passwd"), "passwd")
        XCTAssertEqual(MacDownloads.safeName("..\\evil\\.hidden.pdf"), "hidden.pdf")
        XCTAssertEqual(MacDownloads.safeName("   "), "download")
        XCTAssertEqual(MacDownloads.safeName("تقرير المقرر.pdf"), "تقرير المقرر.pdf")
        XCTAssertTrue(MacDownloads.isAttachment(contentDisposition: "attachment; filename=a.pdf", canShow: true))
        XCTAssertTrue(MacDownloads.isAttachment(contentDisposition: nil, canShow: false))
        XCTAssertFalse(MacDownloads.isAttachment(contentDisposition: "inline", canShow: true))
    }

    func testThemeAndRestore() {
        XCTAssertEqual(MacTheme.normalize("DARK"), "dark")
        XCTAssertEqual(MacTheme.normalize("system"), "auto")
        XCTAssertEqual(MacTheme.webValue("auto"), "system")
        XCTAssertTrue(MacTheme.pushScript("light").contains("'light'"))
        let site = u("https://academicos-edu.web.app")
        XCTAssertEqual(MacRestore.url(saved: "https://academicos-edu.web.app/projects", site: site), u("https://academicos-edu.web.app/projects"))
        XCTAssertNil(MacRestore.url(saved: "https://academicos-edu.web.app/", site: site))
        XCTAssertNil(MacRestore.url(saved: "https://example.com/projects", site: site))
        XCTAssertEqual(MacShortcuts.digit(forIndex: 8), "9")
        XCTAssertNil(MacShortcuts.digit(forIndex: 9))
    }
}
