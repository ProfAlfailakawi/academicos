import XCTest
@testable import NativeKit
@testable import AcademicLogic

/// The widget's reading, Spotlight entries, Handoff, notification buttons and Latin digits: the rules that leave the app's own screens.
final class AcademicCompanionTests: XCTestCase {
    private let now = APDate.parse("2026-12-06T12:00:00.000Z")!

    private func feed() -> APNoticeFeed {
        APNoticeFeed(
            records: [APNotificationRecord(json: ["id": "n1", "priority": "important", "title": "t", "body": "b", "requiresAction": true, "createdAt": "2026-12-06T09:00:00.000Z"])!],
            risks: [APRisk(projectId: "p9", projectTitle: "مشروع تجريبي", message: "خطر")],
            upcoming: [APUpcoming(id: "u1", title: "ورقة نهائية سرية", date: "2026-12-09T08:00:00.000Z"),
                       APUpcoming(id: "bad/id", title: "x", date: "2026-12-09T08:00:00.000Z")])
    }

    func testTheReadingCarriesCountsAndDaysOnly() throws {
        let b = try XCTUnwrap(AcademicBriefingBuild.make(feed: feed(), account: "u1", role: "student", english: false, now: now))
        let counts = APNotices.counts(APNotices.merge(feed(), english: false, now: now))
        XCTAssertEqual(b.primary, counts.attention); XCTAssertEqual(b.secondary, counts.unread)
        XCTAssertEqual(b.destination, "/app/notifications")
        XCTAssertTrue(b.arabic)
        XCTAssertFalse(b.headline.contains("مشروع") || b.detail.contains("ورقة"), "no project title or message text")
        XCTAssertNil(AcademicBriefingBuild.make(feed: feed(), account: nil, role: "student", english: false, now: now))
        XCTAssertNil(AcademicBriefingBuild.make(feed: feed(), account: "", role: nil, english: true, now: now))
    }

    func testWordingFollowsTheLanguageWithLatinDigits() {
        XCTAssertEqual(AcademicBriefingBuild.attention(0, english: true), "Nothing needs you now")
        XCTAssertEqual(AcademicBriefingBuild.attention(1, english: false), "عنصر واحد يحتاج انتباهك")
        XCTAssertEqual(AcademicBriefingBuild.attention(2, english: false), "عنصران يحتاجان انتباهك")
        XCTAssertEqual(AcademicBriefingBuild.attention(5, english: false), "5 عناصر تحتاج انتباهك")
        XCTAssertEqual(AcademicBriefingBuild.attention(12, english: false), "12 عنصرًا يحتاج انتباهك")
        XCTAssertEqual(AcademicBriefingBuild.nextDeadline(daysLeft: 3, english: true), "Next deadline in 3 days")
        XCTAssertEqual(AcademicBriefingBuild.nextDeadline(daysLeft: 3, english: false), "أقرب موعد بعد 3 أيام")
        XCTAssertEqual(AcademicBriefingBuild.nextDeadline(daysLeft: nil, english: false), "لا مواعيد قادمة")
        XCTAssertEqual(AcademicBriefingBuild.nextDeadline(daysLeft: 0, english: true), "A deadline is today or overdue")
    }

    /// Owner's decision (Dec 10 2026): Spotlight finds the person's projects, deadlines and open tasks by their titles, each
    /// opening its own page. Risk messages and notification text never go there.
    func testSpotlightIndexesProjectsDeadlinesAndTasksAndOpensTheirPages() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let projects = [
            APProject(id: "p1", title: "بحث التخرج", course: "ENG 101", finalDeadline: "2026-12-20",
                      tasks: [APTask(id: "t1", title: "مراجعة المصادر", dueDate: "2026-12-08", status: "todo"),
                              APTask(id: "t2", title: "مهمة منتهية", dueDate: nil, status: "done"),
                              APTask(id: "t3", title: "  ", dueDate: nil),
                              APTask(id: "../t4", title: "مسار غريب", dueDate: nil)]),
            APProject(id: "p2", title: "مشروع قديم", status: "completed", tasks: [APTask(id: "t9", title: "لا تظهر", dueDate: nil)]),
            APProject(id: "bad id", title: "معرّف غير آمن"),
        ]
        var f = feed()
        f.upcoming = [APUpcoming(id: "u1", title: "ورقة نهائية", date: "2026-12-09T08:00:00.000Z", projectId: "p1"),
                      APUpcoming(id: "u0", title: "اختبار قصير", date: "2026-12-07"),
                      APUpcoming(id: "bad/id", title: "x", date: "2026-12-09T08:00:00.000Z"),
                      APUpcoming(id: "old", title: "فات", date: "2026-12-01")]
        let items = AcademicSpot.items(from: f, projects: projects, english: false, now: now, calendar: utc)
        XCTAssertEqual(items.map(\.uid), ["academicos:project:p1", "academicos:project:p2", "academicos:due:u0",
                                          "academicos:due:u1:p1", "academicos:task:p1:t1"])
        XCTAssertEqual(items.map(\.title), ["بحث التخرج", "مشروع قديم", "اختبار قصير", "ورقة نهائية", "مراجعة المصادر"])
        XCTAssertEqual(items[0].detail, "مشروع · ENG 101 · التسليم بعد 14 يومًا")
        XCTAssertEqual(items[1].detail, "مشروع · مكتمل")
        XCTAssertEqual(items[2].detail, "موعد تسليم · غدًا")
        XCTAssertEqual(items[3].detail, "موعد تسليم · بعد 3 أيام")
        XCTAssertEqual(items[4].detail, "مهمة في بحث التخرج · بعد يومين")
        XCTAssertNil(items[1].due, "a completed project has no due date in Spotlight")
        let text = items.map { $0.title + " " + $0.detail + " " + $0.keywords.joined(separator: " ") }.joined(separator: " ")
        for kept in ["خطر", "مهمة منتهية", "لا تظهر", "مسار غريب", "معرّف غير آمن", "فات"] { XCTAssertFalse(text.contains(kept), kept) }
        let english = AcademicSpot.items(from: f, projects: projects, english: true, now: now, calendar: utc)
        XCTAssertEqual(english[0].detail, "Project · ENG 101 · due in 14 days")
        XCTAssertEqual(english[2].detail, "Deadline · tomorrow")

        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:project:p1"), AcademicSpotTarget(destination: "/app/projects", page: "/app/project/p1"))
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:task:p1:t1"), AcademicSpotTarget(destination: "/app/projects", page: "/app/project/p1"))
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:due:u1:p1"), AcademicSpotTarget(destination: "/app/calendar", page: "/app/project/p1"))
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:due:u0"), AcademicSpotTarget(destination: "/app/calendar"))
        // What older builds indexed still opens its section.
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:deadline")?.destination, "/app/calendar")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:risk")?.destination, "/app/projects")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:deadline:u1")?.destination, "/app/calendar")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:risk:p9")?.destination, "/app/projects")
        for bad in ["academicos:risk:../x", "academicos:project:../x", "academicos:project:p1/../../admin", "academicos:task:p1",
                    "academicos:project", "academicos:other:p1", "other:project:p1"] {
            XCTAssertNil(AcademicSpot.target(forUID: bad), bad)
        }
    }

    func testHandoffIsTheSectionOnlyAndSameOrigin() {
        let base = URL(string: "https://academicos.example/")!
        XCTAssertEqual(AcademicHandoff.webURL(for: "/app/calendar", base: base)?.absoluteString, "https://academicos.example/app/calendar")
        XCTAssertNil(AcademicHandoff.webURL(for: "https://evil.example/app/x", base: base))
        XCTAssertEqual(AcademicHandoff.webURL(for: "/app/calendar?x=1", base: base)?.absoluteString, "https://academicos.example/app/calendar", "a query never travels")
        XCTAssertNil(AcademicHandoff.webURL(for: "/admin", base: base))
    }

    func testUniversalLinksOpenOnlyTheSitesOwnWorkspacePaths() throws {
        let base = URL(string: "https://academicos-edu.web.app")!
        func t(_ s: String) -> String? { AcademicWebLink.target(for: URL(string: s)!, base: base)?.absoluteString }
        XCTAssertEqual(t("https://academicos-edu.web.app/app/project/p1?focus=tasks#x"), "https://academicos-edu.web.app/app/project/p1?focus=tasks#x")
        XCTAssertEqual(t("https://ACADEMICOS-EDU.web.app/app"), "https://ACADEMICOS-EDU.web.app/app")
        XCTAssertNotNil(t("https://academicos-edu.web.app/share/tok123"))
        XCTAssertNotNil(t("https://academicos-edu.web.app/verify-evidence"))
        XCTAssertNil(t("https://academicos-edu.web.app/"), "the home page stays in Safari")
        XCTAssertNil(t("https://academicos-edu.web.app/p/terms"))
        XCTAssertNil(t("https://academicos-edu.web.app/share/"))
        XCTAssertNil(t("https://academicos-edu.web.app/application"))
        XCTAssertNil(t("https://academicos-edu.web.app/app/../api/x"))
        XCTAssertNil(t("https://academicos-edu.web.app/app/%2e%2e/api"))
        XCTAssertNil(t("http://academicos-edu.web.app/app"))
        XCTAssertNil(t("https://evil.example/app"))
        XCTAssertNil(t("https://academicos-edu.web.app.evil.example/app"))
        XCTAssertNil(t("https://academicos-edu.web.app:8443/app"))
    }

    func testUniversalLinkPathsMatchTheSitesAssociationFile() throws {
        // apple/NativeTests/Tests/NativeCoreTests -> repo root
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for rel in ["hosting/apple-app-site-association", "hosting/.well-known/apple-app-site-association"] {
            let data = try Data(contentsOf: root.appendingPathComponent(rel))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let details = try XCTUnwrap((json["applinks"] as? [String: Any])?["details"] as? [[String: Any]])
            XCTAssertEqual(details.first?["appIDs"] as? [String], ["55V8UB9X3H.com.dralfailakawi.academicos"], rel)
            let paths = (details.first?["components"] as? [[String: Any]] ?? []).compactMap { $0["/"] as? String }
            XCTAssertEqual(paths, ["/app", "/app/*", "/share/*", "/verify-evidence"], rel)
        }
    }

    func testNotificationButtonsOnlyOpenTheApp() {
        let c = AcademicNotify.categories(arabic: false)
        XCTAssertEqual(c.first?.id, "ACADEMIC_NOTICE")
        XCTAssertEqual(c.first?.actions.map(\.id), ["open", "all"])
        XCTAssertEqual(AcademicNotify.categories(arabic: true).first?.actions.first?.title, "فتح")
    }

    func testLatinDigitsAreUnifiedForArabic() {
        XCTAssertEqual(KitConfig.locale(english: false).identifier.lowercased(), "ar-u-nu-latn")
        XCTAssertEqual(KitConfig.locale(english: true).identifier, "en")
        let f = NumberFormatter(); f.locale = KitConfig.locale(english: false)
        XCTAssertEqual(f.string(from: 2026), "2026")
    }
}
