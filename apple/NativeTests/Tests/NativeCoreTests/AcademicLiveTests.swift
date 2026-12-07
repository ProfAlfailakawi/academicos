import XCTest
@testable import AcademicLogic

/// The deadline Live Activity: when it starts, what it carries, when it ends.
final class AcademicLiveTests: XCTestCase {
    private var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kuwait")!; return c }()
    private let now = APDate.parse("2026-12-06T12:00:00.000Z")!   // 15:00 in Kuwait

    private func up(_ date: String, _ id: String = "u") -> APUpcoming { APUpcoming(id: id, title: "ورقة نهائية سرية", date: date) }

    func testADateAloneFallsAtTheEndOfThatDay() throws {
        let m = try XCTUnwrap(AcademicLiveBuild.moment("2026-12-06", calendar: cal))
        XCTAssertFalse(m.hasTime)
        XCTAssertEqual(cal.component(.hour, from: m.due), 23)
        XCTAssertEqual(cal.component(.minute, from: m.due), 59)
        XCTAssertEqual(cal.component(.day, from: m.due), 6)
        XCTAssertTrue(try XCTUnwrap(AcademicLiveBuild.moment("2026-12-06T18:00:00.000Z", calendar: cal)).hasTime)
        XCTAssertNil(AcademicLiveBuild.moment("soon", calendar: cal))
    }

    func testStartsOnlyInsideTheWindow() {
        // Today's deadline ends at 23:59 Kuwait: nine hours away, outside the seven-hour window.
        XCTAssertNil(AcademicLiveBuild.state(upcoming: [up("2026-12-06")], english: false, now: now, calendar: cal))
        let late = APDate.parse("2026-12-06T17:30:00.000Z")!   // 20:30 Kuwait: three and a half hours left
        let s = AcademicLiveBuild.state(upcoming: [up("2026-12-06")], english: false, now: late, calendar: cal)
        XCTAssertEqual(s?.hasTime, false)
        XCTAssertEqual(s?.arabic, true)
        XCTAssertNil(AcademicLiveBuild.state(upcoming: [up("2026-12-09")], english: false, now: now, calendar: cal), "days away is not an event")
        XCTAssertNil(AcademicLiveBuild.state(upcoming: [], english: false, now: now, calendar: cal))
    }

    func testEndsWhenThePointHasPassedAndCountsTheRest() throws {
        let soon = up("2026-12-06T14:00:00.000Z", "a"), next = up("2026-12-08", "b"), far = up("2027-03-01", "c")
        let s = try XCTUnwrap(AcademicLiveBuild.state(upcoming: [far, next, soon], english: true, now: now, calendar: cal))
        XCTAssertEqual(s.due, APDate.parse("2026-12-06T14:00:00.000Z"))
        XCTAssertTrue(s.hasTime); XCTAssertFalse(s.arabic)
        XCTAssertEqual(s.others, 1, "only deadlines inside the coming week")
        let after = APDate.parse("2026-12-06T14:00:01.000Z")!
        XCTAssertNil(AcademicLiveBuild.state(upcoming: [soon], english: true, now: after, calendar: cal), "a passed deadline ends the activity")
    }

    func testTheStateCarriesNoTitle() throws {
        let s = try XCTUnwrap(AcademicLiveBuild.state(upcoming: [up("2026-12-06T14:00:00.000Z")], english: false, now: now, calendar: cal))
        let json = String(data: try JSONEncoder().encode(s), encoding: .utf8) ?? ""
        XCTAssertFalse(json.contains("ورقة"))
        XCTAssertEqual(s.spent(now: s.due), 1)
        XCTAssertEqual(s.spent(now: s.due.addingTimeInterval(-AcademicLiveRules.window)), 0, accuracy: 0.0001)
    }
}
