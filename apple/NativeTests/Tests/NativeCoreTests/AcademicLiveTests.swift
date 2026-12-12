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

    // MARK: Submission type, received, dates and the server's contract

    func testAZonelessTimeIsADateAloneJustLikeTheServerReadsIt() throws {
        let m = try XCTUnwrap(AcademicLiveBuild.moment("2026-12-06T18:00:00", calendar: cal))
        XCTAssertFalse(m.hasTime, "no zone: the server reads a date alone, so the phone does too")
        XCTAssertEqual(cal.component(.hour, from: m.due), 23)
        XCTAssertTrue(try XCTUnwrap(AcademicLiveBuild.moment("2026-12-06T18:00:00+03:00", calendar: cal)).hasTime)
        XCTAssertTrue(try XCTUnwrap(AcademicLiveBuild.moment("2026-12-06T18:00:00.000Z", calendar: cal)).hasTime)
        XCTAssertNil(AcademicLiveBuild.moment("2026-13-45", calendar: cal))
    }

    func testTheChosenKindRidesTheFinalDeadlineAndNeverATitle() throws {
        let final = APUpcoming(id: "a", title: "ورقة نهائية سرية", date: "2026-12-06T14:00:00.000Z", projectId: "p", type: "deadline", kind: "defense")
        let mile = APUpcoming(id: "b", title: "س", date: "2026-12-06T13:00:00.000Z", projectId: "p", type: "milestone", kind: "project")
        let s = try XCTUnwrap(AcademicLiveBuild.state(upcoming: [mile, final], english: false, now: now, calendar: cal))
        XCTAssertEqual(s.kind, nil, "the nearest one is the milestone, which has no kind")
        let only = try XCTUnwrap(AcademicLiveBuild.state(upcoming: [final], english: false, now: now, calendar: cal))
        XCTAssertEqual(only.kind, "defense")
        XCTAssertEqual(AcademicLiveWords.title(only), "مناقشة")
        XCTAssertEqual(AcademicLiveKind.known("<script>"), nil, "only the three kinds exist")
        XCTAssertFalse(AcademicLiveWords.spoken(only).contains("ورقة"))
        XCTAssertEqual(AcademicLiveWords.title(AcademicLiveState(due: now, hasTime: true, others: 0, arabic: false, kind: "assignment")), "Assignment")
    }

    func testHandedInEndsTheCardAndItsMilestonesSayNothing() throws {
        let final = APUpcoming(id: "a", title: "x", date: "2026-12-06T14:00:00.000Z", projectId: "p", type: "deadline", received: true)
        let mile = APUpcoming(id: "b", title: "y", date: "2026-12-06T13:30:00.000Z", projectId: "p", type: "milestone")
        XCTAssertNil(AcademicLiveBuild.state(upcoming: [final, mile], english: false, now: now, calendar: cal), "a handed-in project starts no card")
        let r = AcademicLiveBuild.received(upcoming: [final, mile], english: false, now: now, calendar: cal)
        XCTAssertEqual(r.count, 1); XCTAssertTrue(r[0].received)
        XCTAssertEqual(AcademicLiveWords.title(r[0]), "تم الاستلام")
        let other = APUpcoming(id: "c", title: "z", date: "2026-12-06T16:00:00.000Z", projectId: "q", type: "deadline")
        XCTAssertNotNil(AcademicLiveBuild.state(upcoming: [final, other], english: false, now: now, calendar: cal), "another project still counts")
    }

    func testAnOlderStateStillDecodes() throws {
        let old = #"{"due": 786000000, "hasTime": true, "others": 2, "arabic": true}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(AcademicLiveState.self, from: old)
        XCTAssertEqual(s.kind, nil); XCTAssertFalse(s.received); XCTAssertEqual(s.others, 2)
        let odd = #"{"due": 1, "kind": 7, "received": "yes"}"#.data(using: .utf8)
        XCTAssertNotNil(odd.flatMap { try? JSONDecoder().decode(AcademicLiveState.self, from: $0) } ?? nil, "a bad optional field must not drop the card")
    }

    func testTheCachedUpcomingListFromBeforeStillDecodes() throws {
        let old = #"[{"id":"a","title":"t","date":"2026-12-06","projectId":"p"}]"#.data(using: .utf8)!
        let list = try JSONDecoder().decode([APUpcoming].self, from: old)
        XCTAssertEqual(list.first?.received, false); XCTAssertNil(list.first?.kind)
    }

    /// `tests/academic-live.test.ts` writes these states from the server's own builder; the app must read every one.
    func testTheServerContractDecodes() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("academic-live-contract.json")
        let data = try Data(contentsOf: url)
        struct Case: Decodable { var name: String; var state: AcademicLiveState }
        let cases = try JSONDecoder().decode([Case].self, from: data)
        XCTAssertEqual(cases.count, 8)
        let byName = Dictionary(uniqueKeysWithValues: cases.map { ($0.name, $0.state) })
        XCTAssertEqual(byName["assignment-with-time"]?.kind, "assignment")
        XCTAssertEqual(byName["assignment-with-time"]?.arabic, false)
        XCTAssertEqual(byName["assignment-with-time"]?.others, 1)
        XCTAssertEqual(byName["defense-arabic"]?.due, APDate.parse("2026-12-06T14:00:00.000Z"))
        XCTAssertEqual(byName["date-only-no-kind"]?.kind, nil)
        XCTAssertEqual(byName["date-only-no-kind"]?.hasTime, false)
        XCTAssertEqual(byName["received"]?.received, true)
        XCTAssertEqual(AcademicLiveWords.title(try XCTUnwrap(byName["received"])), "تم الاستلام")
        // A received card without a time carries none (the app then never celebrates); with the store's real time it decodes to that instant.
        XCTAssertNil(byName["received"]?.receivedAt)
        XCTAssertEqual(byName["received-with-real-time"]?.receivedAt, APDate.parse("2026-12-06T13:59:30.000Z"))
        XCTAssertEqual(byName["received-with-real-time"]?.received, true)
        // The state the server sends is the state the phone would build for the same deadline.
        let phone = try XCTUnwrap(AcademicLiveBuild.state(upcoming: [APUpcoming(id: "a", title: "", date: "2026-12-06T14:00:00.000Z", type: "deadline", kind: "defense")],
                                                           english: false, now: APDate.parse("2026-12-06T12:00:00.000Z")!, calendar: cal))
        XCTAssertEqual(phone, byName["defense-arabic"])
        // The newer cards: the readiness count, an instructor's individual and group assignment (the group has no class total).
        let ready = try XCTUnwrap(byName["deadline-with-readiness-and-chip"])
        XCTAssertEqual([ready.done, ready.total, ready.waiting], [3, 5, 1])
        XCTAssertEqual(AcademicLiveWords.counts(ready), "3 من 5 جاهزة")
        let teach = try XCTUnwrap(byName["teach-individual"])
        XCTAssertTrue(teach.isTeach); XCTAssertEqual([teach.done, teach.total], [12, 40])
        XCTAssertTrue(teach.key.hasPrefix("t"))
        XCTAssertEqual(AcademicLiveWords.counts(teach), "12 من 40 سلّموا")
        let group = try XCTUnwrap(byName["teach-group-count-only-english"])
        XCTAssertEqual(group.done, 5); XCTAssertNil(group.total)
        XCTAssertEqual(AcademicLiveWords.counts(group), "5 submitted")
        XCTAssertEqual(AcademicLiveWords.title(group), "Your students' deadline")
    }

    /// A stored copy, a list read long ago, or none yet (launch) must not start, update or end a card the server already moved on.
    func testOnlyARecentLiveReadingMayWriteOverTheCard() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(AcademicLiveFreshness.canWrite(loadedAt: now.addingTimeInterval(-30), fromCache: false, now: now))
        XCTAssertTrue(AcademicLiveFreshness.canWrite(loadedAt: now.addingTimeInterval(-AcademicLiveFreshness.maxAge), fromCache: false, now: now))
        XCTAssertFalse(AcademicLiveFreshness.canWrite(loadedAt: now.addingTimeInterval(-AcademicLiveFreshness.maxAge - 1), fromCache: false, now: now))
        XCTAssertFalse(AcademicLiveFreshness.canWrite(loadedAt: now.addingTimeInterval(-30), fromCache: true, now: now), "a stored copy")
        XCTAssertFalse(AcademicLiveFreshness.canWrite(loadedAt: nil, fromCache: false, now: now), "nothing read yet")
        XCTAssertFalse(AcademicLiveFreshness.canWrite(loadedAt: now.addingTimeInterval(3600), fromCache: false, now: now), "a clock that went back")
    }

    func testAFailedDashboardCallIsNotALiveReading() throws {
        let ok = APNoticeFeed(upcoming: [], dashboardOK: true), failed = APNoticeFeed(upcoming: [], dashboardOK: false)
        XCTAssertTrue(ok.isLiveReading(stale: false))
        XCTAssertFalse(failed.isLiveReading(stale: false), "an empty list only because the call failed must not end the card")
        XCTAssertFalse(ok.isLiveReading(stale: true))
        // A feed stored before the field existed still decodes.
        let old = Data(#"{"records":[],"risks":[],"upcoming":[]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(APNoticeFeed.self, from: old).dashboardOK)
    }

    func testHidingTheCardOnlyRemembersTheDeadline() {
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let state = AcademicLiveState(due: due, hasTime: true, others: 0, arabic: true)
        XCTAssertFalse(AcademicLiveDismissal.decide(state, hidden: AcademicLiveDismissal.token(due)).show)
        XCTAssertTrue(AcademicLiveDismissal.decide(state, hidden: "1").show)
        XCTAssertNil(AcademicLiveDismissal.decide(nil, hidden: "x").hidden)
    }
}
