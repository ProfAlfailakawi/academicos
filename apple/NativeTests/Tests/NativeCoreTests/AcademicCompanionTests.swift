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

    func testSpotlightHoldsGenericLabelsOnlyAndRoutesBackToThePage() {
        let items = AcademicSpot.items(from: feed(), english: false, now: now)
        XCTAssertEqual(items.map(\.uid), ["academicos:deadline", "academicos:risk"])
        let text = items.map { $0.title + " " + $0.detail + " " + $0.keywords.joined(separator: " ") }.joined(separator: " ")
        for secret in ["مشروع تجريبي", "ورقة", "خطر", "p9", "u1"] { XCTAssertFalse(text.contains(secret), "no title or risk text in Spotlight: \(secret)") }
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:deadline")?.destination, "/app/calendar")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:risk")?.destination, "/app/projects")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:deadline:u1")?.destination, "/app/calendar", "an entry an older build indexed still opens")
        XCTAssertEqual(AcademicSpot.target(forUID: "academicos:risk:p9")?.destination, "/app/projects")
        XCTAssertNil(AcademicSpot.target(forUID: "academicos:risk:../x"))
        XCTAssertNil(AcademicSpot.target(forUID: "other:deadline:u1"))
    }

    func testHandoffIsTheSectionOnlyAndSameOrigin() {
        let base = URL(string: "https://academicos.example/")!
        XCTAssertEqual(AcademicHandoff.webURL(for: "/app/calendar", base: base)?.absoluteString, "https://academicos.example/app/calendar")
        XCTAssertNil(AcademicHandoff.webURL(for: "https://evil.example/app/x", base: base))
        XCTAssertEqual(AcademicHandoff.webURL(for: "/app/calendar?x=1", base: base)?.absoluteString, "https://academicos.example/app/calendar", "a query never travels")
        XCTAssertNil(AcademicHandoff.webURL(for: "/admin", base: base))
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
