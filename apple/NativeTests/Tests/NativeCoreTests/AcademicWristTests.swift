import XCTest
@testable import WatchLogic

/// What AcademicOS says on the wrist: who gets which list, the seven states, the 60-item cap, the taps, the Smart Stack.
final class AcademicWristTests: XCTestCase {
    private let zone = TimeZone(identifier: "Asia/Kuwait")!
    /// 2027-01-15 11:00 in Kuwait (a Friday).
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let student = AcademicWristFacts(role: .student)
    private let teacher = AcademicWristFacts(role: .teacher)

    private func at(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }

    private func snap(_ deadlines: [AcademicWristDeadline] = [], teaching: [AcademicWristDeadline] = [], facts: AcademicWristFacts? = nil,
                      readAt: Date? = nil, now: Date? = nil) -> WatchSnapshot {
        AcademicWristBuilder.snapshot(deadlines: deadlines, teaching: teaching, facts: facts ?? student,
                                      readAt: readAt ?? t0, now: now ?? t0, zone: zone)
    }

    /// The card's own date rule, on Kuwait's calendar.
    private func moment(_ raw: String) -> (due: Date, hasTime: Bool)? {
        if raw.contains("T") {
            let f = ISO8601DateFormatter()
            return f.date(from: raw).map { ($0, true) }
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let p = raw.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let day = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              let end = cal.date(byAdding: .day, value: 1, to: day) else { return nil }
        return (end.addingTimeInterval(-1), false)
    }

    // MARK: Role and facts

    func testRoles() {
        XCTAssertEqual(AcademicWristRole.of(role: "student", hasTeaching: true), .student)
        XCTAssertEqual(AcademicWristRole.of(role: "student_group_leader", hasTeaching: false), .student)
        XCTAssertEqual(AcademicWristRole.of(role: "professor", hasTeaching: false), .teacher)
        XCTAssertEqual(AcademicWristRole.of(role: "course_coordinator", hasTeaching: false), .teacher)
        XCTAssertEqual(AcademicWristRole.of(role: "teaching_assistant", hasTeaching: false), .teacher)
        XCTAssertEqual(AcademicWristRole.of(role: "platform_admin", hasTeaching: true), .teacher)
        XCTAssertEqual(AcademicWristRole.of(role: "platform_admin", hasTeaching: false), .student)
        XCTAssertEqual(AcademicWristRole.of(role: nil, hasTeaching: false), .student)
    }

    func testFactsRoundTripAndForeignTermsReadAsNothing() {
        let f = AcademicWristFacts(role: .teacher, phoneAlertsHour: true)
        XCTAssertEqual(f.term, "a1;r=i;h=1")
        XCTAssertEqual(AcademicWristFacts(term: f.term), f)
        XCTAssertNil(AcademicWristFacts(term: "w1;d=0"))
        XCTAssertNil(AcademicWristFacts(term: ""))
        XCTAssertEqual(AcademicWrist.facts(of: nil), AcademicWristFacts())
    }

    // MARK: The builder

    func testDeadlinesFollowTheLockScreenRule() {
        let rows = [
            AcademicWristUpcoming(date: "2027-01-20", type: "deadline", kind: "project", received: false, projectId: "p1", done: 3, total: 5),
            AcademicWristUpcoming(date: "2027-01-18", type: "milestone", kind: "defense", received: false, projectId: "p1", done: 1, total: 2),
            // handed in: neither its deadline nor its milestones
            AcademicWristUpcoming(date: "2027-01-19", type: "deadline", kind: "assignment", received: true, projectId: "p2", done: nil, total: nil),
            AcademicWristUpcoming(date: "2027-01-17", type: "milestone", kind: nil, received: false, projectId: "p2", done: nil, total: nil),
            // a kind word the app does not know is a plain deadline (a title can never ride in that field)
            AcademicWristUpcoming(date: "2027-01-16T09:00:00Z", type: "deadline", kind: "Chapter 3 draft", received: false, projectId: "p3", done: nil, total: nil),
            AcademicWristUpcoming(date: "not a date", type: "deadline", kind: nil, received: false, projectId: "p4", done: nil, total: nil),
        ]
        let list = AcademicWristBuilder.deadlines(from: rows, moment: moment)
        XCTAssertEqual(list.count, 3)
        XCTAssertEqual(list[0].kind, .project)
        XCTAssertEqual(list[0].done, 3)
        XCTAssertEqual(list[0].total, 5)
        XCTAssertFalse(list[0].hasTime)
        // a milestone carries no kind and no counts
        XCTAssertEqual(list[1].kind, .deadline)
        XCTAssertNil(list[1].done)
        XCTAssertEqual(list[2].kind, .deadline)
        XCTAssertTrue(list[2].hasTime)
    }

    func testTeachingSaysTheClassTotalOnlyForAnIndividualAssignment() {
        let rows = [
            AcademicWristTeaching(deadline: "2027-01-15T12:00:00Z", groupMode: "individual", delivered: 12, enrolled: 40),
            AcademicWristTeaching(deadline: "2027-01-16T12:00:00Z", groupMode: "group", delivered: 4, enrolled: 40),
            AcademicWristTeaching(deadline: "2027-01-17T12:00:00Z", groupMode: "individual", delivered: 45, enrolled: 40),
        ]
        let list = AcademicWristBuilder.teaching(from: rows, moment: moment)
        XCTAssertEqual(list.map(\.kind), [.teach, .teach, .teach])
        XCTAssertEqual(list[0].total, 40)
        XCTAssertNil(list[1].total)
        XCTAssertEqual(list[1].done, 4)
        XCTAssertEqual(list[2].total, 45, "never smaller than what came in")
    }

    func testOnlyTheRolesListCrossesWithNoTitleAndRoundTrips() {
        let d = AcademicWristDeadline(due: at(5), hasTime: true, kind: .assignment, done: 3, total: 5)
        let t = AcademicWristDeadline(due: at(3), hasTime: true, kind: .teach, done: 12, total: 40)
        let s = snap([d], teaching: [t])
        XCTAssertEqual(s.items.count, 1)
        XCTAssertTrue(s.items.allSatisfy { $0.title.isEmpty && $0.place.isEmpty })
        XCTAssertEqual(s.items[0].code, "assignment")
        XCTAssertEqual(s.items[0].state, "t|3|5")
        XCTAssertEqual(AcademicWristDeadline(item: s.items[0]), d)
        let i = snap([d], teaching: [t], facts: teacher)
        XCTAssertEqual(i.items.count, 1)
        XCTAssertEqual(i.items[0].code, "")
        XCTAssertEqual(AcademicWristDeadline(item: i.items[0]), t)
    }

    func testCountsAreClampedAndAForeignItemIsIgnored() {
        let d = AcademicWristDeadline(due: t0, hasTime: true, kind: .project, done: -4, total: 123_456)
        XCTAssertEqual(d.done, 0)
        XCTAssertEqual(d.total, 9999)
        XCTAssertLessThanOrEqual(d.stateKey.count, 11)
        XCTAssertNil(AcademicWristDeadline(item: WatchItem(id: "x", source: "lecture", title: "", code: "", place: "", start: t0, end: at(1), state: "t||")))
        XCTAssertNil(AcademicWristDeadline(item: WatchItem(id: "x", source: "dl:01", title: "", code: "", place: "", start: t0, end: at(1), state: "garbage")))
    }

    func testAPassedMomentLingersFifteenMinutesThenLeaves() {
        let s = snap([AcademicWristDeadline(due: at(-0.2), hasTime: true, kind: .assignment),
                      AcademicWristDeadline(due: at(-0.3), hasTime: true, kind: .project)])
        XCTAssertEqual(s.items.count, 1)
    }

    func testTheKitsSixtyCapHolds() {
        let many = (0..<200).map { AcademicWristDeadline(due: at(Double($0)), hasTime: true, kind: .assignment) }
        XCTAssertLessThanOrEqual(snap(many).items.count, WatchSnapshot.limit)
        let teach = (0..<200).map { AcademicWristDeadline(due: at(Double($0)), hasTime: true, kind: .teach) }
        XCTAssertLessThanOrEqual(snap(teaching: teach, facts: teacher).items.count, WatchSnapshot.limit)
    }

    // MARK: The seven states

    func testWaitingSignedOutStaleEmptyFinishedDeadlineTeach() {
        XCTAssertEqual(AcademicWrist.face(nil, at: t0), .state(.waiting))
        XCTAssertEqual(AcademicWrist.face(.signedOut(at: t0, zone: zone), at: t0), .state(.signedOut))
        let d = AcademicWristDeadline(due: at(20), hasTime: true, kind: .assignment)
        let s = snap([d])
        XCTAssertEqual(AcademicWrist.face(s, at: at(13)), .state(.stale(t0)), "twelve hours is the most a count is trusted")
        XCTAssertEqual(AcademicWrist.face(snap([]), at: t0), .state(.empty))
        let soon = snap([AcademicWristDeadline(due: at(2), hasTime: true, kind: .assignment)])
        XCTAssertEqual(AcademicWrist.face(soon, at: at(3)), .state(.finished), "a trusted reading whose moments all passed")
        XCTAssertEqual(AcademicWrist.face(s, at: t0), .deadline(d, others: 0))
        let t = AcademicWristDeadline(due: at(3), hasTime: true, kind: .teach, done: 12, total: 40)
        XCTAssertEqual(AcademicWrist.face(snap(teaching: [t], facts: teacher), at: t0), .teach(t, others: 0))
    }

    func testOthersCountOnlyWithinTheWeek() {
        let list = [2.0, 30, 100, 200].map { AcademicWristDeadline(due: at($0), hasTime: true, kind: .assignment) }
        guard case .deadline(_, let others) = AcademicWrist.face(snap(list), at: t0) else { return XCTFail() }
        XCTAssertEqual(others, 2)
        XCTAssertEqual(AcademicWrist.nextThree(snap(list), at: t0).count, 3)
        XCTAssertEqual(AcademicWrist.nextThree(snap(list), at: at(13)), [], "nothing is listed from an untrusted reading")
    }

    func testDefenseTodayAndTheLiveCount() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: t0)!
        let s = snap([AcademicWristDeadline(due: noon, hasTime: true, kind: .defense)])
        XCTAssertNotNil(AcademicWrist.defenseToday(s, at: t0))
        XCTAssertEqual(AcademicWrist.relevance(s, at: t0), 1)
        let later = AcademicWristDeadline(due: at(30), hasTime: true, kind: .assignment)
        XCTAssertFalse(AcademicWrist.showsLiveCount(later, at: t0))
        XCTAssertTrue(AcademicWrist.showsLiveCount(later, at: at(7)))
        XCTAssertFalse(AcademicWrist.showsLiveCount(later, at: at(31)))
    }

    // MARK: Smart Stack and timeline

    func testRelevanceRisesTowardTheMoment() {
        let s = snap([AcademicWristDeadline(due: at(60), hasTime: true, kind: .assignment)])
        XCTAssertEqual(AcademicWrist.relevance(s, at: t0), 0.2)
        let fresh = snap([AcademicWristDeadline(due: at(10), hasTime: true, kind: .assignment)])
        XCTAssertEqual(AcademicWrist.relevance(fresh, at: t0), 0.6)
        XCTAssertEqual(AcademicWrist.relevance(fresh, at: at(9.5)), 0.9)
        XCTAssertEqual(AcademicWrist.relevance(nil, at: t0), 0)
        let teach = snap(teaching: [AcademicWristDeadline(due: at(5), hasTime: true, kind: .teach)], facts: teacher)
        XCTAssertEqual(AcademicWrist.relevance(teach, at: t0), 0.6)
    }

    func testTimelineAndSpans() {
        let d = AcademicWristDeadline(due: at(30), hasTime: true, kind: .assignment)
        let s = snap([d])
        let dates = AcademicWrist.timelineDates(s, from: t0)
        XCTAssertEqual(dates.first, t0)
        XCTAssertEqual(dates, dates.sorted())
        XCTAssertTrue(dates.contains(at(6)), "a day before")
        XCTAssertTrue(dates.contains(at(12)), "when the reading stops being trusted")
        XCTAssertLessThanOrEqual(dates.count, 60)
        XCTAssertEqual(AcademicWrist.timelineDates(nil, from: t0), [t0])
        let spans = AcademicWrist.relevantSpans(s, from: t0)
        XCTAssertEqual(spans, [DateInterval(start: at(6), end: at(30))])
        XCTAssertEqual(AcademicWrist.relevantSpans(s, from: at(13)), [])
    }

    // MARK: Taps

    func testAStudentGetsADayBeforeAndAnHourBeforeUnlessThePhoneSounds() {
        let d = AcademicWristDeadline(due: at(30), hasTime: true, kind: .assignment)
        let cues = AcademicCues.cues([d], facts: student, zone: zone)
        XCTAssertEqual(cues.map(\.at), [at(6), at(29)])
        XCTAssertTrue(cues.allSatisfy { $0.kind == .reminder })
        let quiet = AcademicCues.cues([d], facts: AcademicWristFacts(role: .student, phoneAlertsHour: true), zone: zone)
        XCTAssertEqual(quiet.map(\.at), [at(6)])
        XCTAssertEqual(AcademicCues.cues([d], facts: teacher, zone: zone), [], "an instructor's count never taps")
    }

    func testADateOnlyDeadlineTapsAtTenTheDayBeforeAndNeverAtTheHour() throws {
        let m = try XCTUnwrap(moment("2027-01-20"))
        let d = AcademicWristDeadline(due: m.due, hasTime: false, kind: .project)
        let cues = AcademicCues.cues([d], facts: student, zone: zone)
        XCTAssertEqual(cues.count, 1)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let c = cal.dateComponents([.day, .hour, .minute], from: cues[0].at)
        XCTAssertEqual(c.day, 19)
        XCTAssertEqual(c.hour, 10)
        XCTAssertEqual(c.minute, 0)
    }

    func testALateCueIsConsumedNotPlayedAndNeverTwice() {
        let d = AcademicWristDeadline(due: at(30), hasTime: true, kind: .assignment)
        let cues = AcademicCues.cues([d], facts: student, zone: zone)
        let onTime = AcademicCues.resume(cues, at: at(6.1), taken: [])
        XCTAssertEqual(onTime.play?.id, cues[0].id)
        let late = AcademicCues.resume(cues, at: at(7), taken: [])
        XCTAssertNil(late.play)
        XCTAssertEqual(late.consume.map(\.id), [cues[0].id])
        XCTAssertNil(AcademicCues.resume(cues, at: at(6.1), taken: [cues[0].id]).play)
        XCTAssertEqual(AcademicCues.nextWake(cues, after: t0, taken: []), at(6))
        XCTAssertEqual(AcademicWristFlags.quietHours, WatchQuietHours.standard)
    }

    // MARK: Words

    func testWordsInBothLanguages() {
        let ar = AcademicWristText(arabic: true), en = AcademicWristText(arabic: false)
        let d = AcademicWristDeadline(due: at(5), hasTime: true, kind: .assignment, done: 3, total: 5)
        XCTAssertEqual(ar.count(d), "الجاهز 3 من 5")
        XCTAssertEqual(en.count(d), "3 of 5 ready")
        let t = AcademicWristDeadline(due: at(5), hasTime: true, kind: .teach, done: 12, total: 40)
        XCTAssertEqual(ar.count(t), "سلّم 12 من 40")
        XCTAssertEqual(ar.countShort(t), "12/40")
        XCTAssertEqual(ar.count(AcademicWristDeadline(due: at(5), hasTime: true, kind: .teach, done: 2)), "تسليمان")
        XCTAssertNil(ar.count(AcademicWristDeadline(due: at(5), hasTime: true, kind: .project)))
        XCTAssertEqual(ar.title(.defense), "مناقشة")
        XCTAssertEqual(ar.others(2), "وموعدان آخران هذا الأسبوع")
        XCTAssertNil(ar.others(0))
        XCTAssertEqual(ar.inDays(12), "بعد 12 يومًا")
        XCTAssertTrue(ar.due(AcademicWristDeadline(due: at(18), hasTime: false, kind: .project), now: t0, zone: zone).hasSuffix("نهاية اليوم"))
        for s in [ar.count(d), ar.countShort(t), ar.inDays(12)].compactMap({ $0 }) {
            XCTAssertNil(s.range(of: "[٠-٩]", options: .regularExpression), "Latin digits only: \(s)")
        }
    }
}
