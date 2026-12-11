import XCTest
@testable import NativeKit
@testable import AcademicLogic

private func json(_ s: String) -> [String: Any] { (try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any]) ?? [:] }

final class AcademicLogicTests: XCTestCase {
    private let now = APDate.parse("2026-12-06T12:00:00.000Z")!

    // MARK: Page data and routing

    func testPageDataReadsOnlyAVersionOneSnapshot() {
        XCTAssertNil(APPageData(nil))
        XCTAssertNil(APPageData(["v": 2]))
        let d = APPageData(["v": 1, "authenticated": true, "account": "u1", "role": "student", "locale": "en", "path": "/app/projects/?x=1", "demo": true])
        XCTAssertEqual(d?.account, "u1")
        XCTAssertEqual(d?.path, "/app/projects")
        XCTAssertEqual(d?.demo, true)
    }

    func testASignedOutSnapshotCarriesNoRoleAndNoAccount() {
        let d = APPageData(["v": 1, "authenticated": false, "account": "u1", "role": "professor", "demo": true])
        XCTAssertNil(d?.account); XCTAssertNil(d?.role); XCTAssertEqual(d?.demo, false); XCTAssertEqual(d?.authenticated, false)
    }

    func testOnlyArabicAndEnglishGetNativeScreens() {
        XCTAssertTrue(APLang.supports("ar")); XCTAssertTrue(APLang.supports("en")); XCTAssertTrue(APLang.supports("en-GB"))
        XCTAssertFalse(APLang.supports("tr")); XCTAssertFalse(APLang.supports("ur")); XCTAssertFalse(APLang.supports("zh"))
        XCTAssertTrue(APLang.isEnglish("en")); XCTAssertFalse(APLang.isEnglish("ar"))
    }

    func testEachDestinationBelongsToTheRolesThePageShowsItTo() {
        XCTAssertEqual(APScreen.screen(for: "/app/projects", role: "student"), .projects)
        XCTAssertEqual(APScreen.screen(for: "/app/projects", role: "student_group_leader"), .projects)
        XCTAssertNil(APScreen.screen(for: "/app/projects", role: "professor"))
        XCTAssertEqual(APScreen.screen(for: "/app/calendar", role: "student"), .calendar)
        XCTAssertNil(APScreen.screen(for: "/app/calendar", role: "professor"))
        XCTAssertEqual(APScreen.screen(for: "/app/notifications", role: "support_agent"), .notifications)
        XCTAssertNil(APScreen.screen(for: "/app/notifications", role: nil))
        XCTAssertEqual(APScreen.screen(for: "/app/professor", role: "department_admin"), .courses)
        XCTAssertNil(APScreen.screen(for: "/app/professor", role: "student"))
        // A teacher's home is the courses workspace; an admin's home and a student's home stay on the web.
        XCTAssertEqual(APScreen.screen(for: "/app", role: "professor"), .courses)
        XCTAssertEqual(APScreen.screen(for: "/app", role: "course_coordinator"), .courses)
        XCTAssertNil(APScreen.screen(for: "/app", role: "admin"))
        XCTAssertNil(APScreen.screen(for: "/app", role: "student"))
        XCTAssertNil(APScreen.screen(for: "/app/settings", role: "student"))
    }

    func testTheNativeLayerStepsAsideWhenThePageGoesDeeper() {
        XCTAssertTrue(APScreen.isAtRoot(pagePath: "/app/projects", destination: "/app/projects"))
        XCTAssertTrue(APScreen.isAtRoot(pagePath: "/app/projects/", destination: "/app/projects"))
        XCTAssertFalse(APScreen.isAtRoot(pagePath: "/app/project/abc", destination: "/app/projects"))
        XCTAssertFalse(APScreen.isAtRoot(pagePath: "/app/projects/x", destination: "/app/projects"))
        XCTAssertFalse(APScreen.isAtRoot(pagePath: "", destination: "/app"))
    }

    // MARK: Text

    func testMixedDirectionTextIsIsolated() {
        let s = APText.isolate("CS310 — هندسة البرمجيات")
        XCTAssertTrue(s.hasPrefix("\u{2068}")); XCTAssertTrue(s.hasSuffix("\u{2069}"))
        XCTAssertEqual(APText.isolate(s), s)
        XCTAssertEqual(APText.isolate("   "), "")
    }

    func testNumbersAreWesternDigitsInBothLanguages() {
        XCTAssertEqual(APText.number(1234), "1234")
        XCTAssertEqual(APText.percent(58, english: false), "58%")
        XCTAssertEqual(APText.percent(58, english: true), "58%")
    }

    // MARK: Projects

    private let projectsJSON = """
    {"success":true,"projects":[
      {"id":"p1","title":"نظام حجز","course":"CS310","status":"in_progress","progress":58,"nextAction":"أكمل","collaborationMode":"group",
       "deadlines":{"final":"2026-12-09T18:09:01.399Z","milestones":[{"id":"m1","title":"المسودة","date":"2026-11-30T18:00:00.000Z"},{"title":"بلا تاريخ"}]},
       "tasks":[{"id":"t1","title":"مهمة","dueDate":"2026-12-02T10:00:00.000Z","status":"completed"},{"id":"t2","title":"بلا موعد"}]},
      {"id":"p2","title":"تقرير","status":"completed","progress":"100"},
      {"title":"بلا معرّف"},
      {"id":"p3","title":"مشروع ثالث","status":"needs_review","progress":39.6,"deadlines":{"final":"2026-12-20T00:00:00Z"}}
    ]}
    """

    func testProjectsDecodeLeniently() {
        let list = APProjectList(json: json(projectsJSON))
        XCTAssertEqual(list.projects.map(\.id), ["p1", "p2", "p3"])   // the row without an id is dropped, the rest survive
        XCTAssertEqual(list.projects[0].milestones.count, 1)          // a milestone without a date is dropped
        XCTAssertEqual(list.projects[0].tasks.count, 2)
        XCTAssertTrue(list.projects[0].group)
        XCTAssertEqual(list.projects[1].progress, 100)                // "100" as a string
        XCTAssertEqual(list.projects[2].progress, 40)                 // 39.6 rounds
        XCTAssertEqual(APProjectList(json: [:]).projects.count, 0)
    }

    func testProjectsRoundTripThroughTheCacheEncoding() throws {
        let list = APProjectList(json: json(projectsJSON))
        let data = try JSONEncoder().encode(list)
        XCTAssertEqual(try JSONDecoder().decode(APProjectList.self, from: data), list)
    }

    func testFiltersAndSearch() {
        let list = APProjectList(json: json(projectsJSON)).projects
        XCTAssertEqual(APProjects.visible(list, filter: .all).count, 3)
        XCTAssertEqual(APProjects.visible(list, filter: .active).map(\.id), ["p1", "p3"])
        XCTAssertEqual(APProjects.visible(list, filter: .completed).map(\.id), ["p2"])
        XCTAssertEqual(APProjects.visible(list, filter: .all, query: "CS3").map(\.id), ["p1"])
        XCTAssertEqual(APProjects.visible(list, filter: .active, query: "تقرير").count, 0)
    }

    func testSummaryCountsOnlyWhatTheRowsSay() {
        let list = APProjectList(json: json(projectsJSON)).projects
        let s = APProjects.summary(list, now: now)
        XCTAssertEqual(s.active, 2); XCTAssertEqual(s.completed, 1)
        XCTAssertEqual(s.dueSoon, 1)                                   // p1 is 3 days away, p3 is 14
        XCTAssertEqual(s.average, Int((Double(58 + 40) / 2).rounded()))
        XCTAssertEqual(APProjects.summary([], now: now), APProjects.Summary())
    }

    func testUrgencyFollowsTheDaysLeft() {
        func d(_ days: Double) -> Date { now.addingTimeInterval(days * 86_400) }
        XCTAssertEqual(APProjects.urgency(for: d(-2), now: now), .overdue)
        XCTAssertEqual(APProjects.urgency(for: d(0), now: now), .today)
        XCTAssertEqual(APProjects.urgency(for: d(0.5), now: now), .soon(1))
        XCTAssertEqual(APProjects.urgency(for: d(3), now: now), .soon(3))
        XCTAssertEqual(APProjects.urgency(for: d(6), now: now), .week(6))
        XCTAssertEqual(APProjects.urgency(for: d(30), now: now), .later(30))
        XCTAssertEqual(APProjects.urgencyText(.soon(1), english: false), "غدًا")
        XCTAssertEqual(APProjects.urgencyText(.later(30), english: true), "30 days left")
    }

    /// The page's `MonthHeat`: a cell per day of each month that has events, busiest day sets the darkest cell.
    func testCalendarHeatCountsEventsPerDayLikeThePage() {
        func ev(_ id: String, _ date: String) -> APEvent { APEvent(id: id, title: id, subtitle: "", date: date, projectId: "p", isFinal: false) }
        let heat = APCalendar.heat([ev("a", "2026-12-01T10:00:00.000Z"), ev("b", "2026-12-01T21:50:00.000Z"), ev("c", "2026-12-01"), ev("d", "2026-12-31T00:00:00.000Z"), ev("e", "2028-02-10T00:00:00.000Z")])
        XCTAssertEqual(heat.months.map(\.key), ["2026-12", "2028-02"])
        XCTAssertEqual(heat.months.map(\.total), [4, 1])
        XCTAssertEqual(heat.months[0].days.count, 31); XCTAssertEqual(heat.months[1].days.count, 29)   // 2028 is a leap year
        XCTAssertEqual(heat.months[0].days[0], 3); XCTAssertEqual(heat.months[0].days[30], 1); XCTAssertEqual(heat.months[0].days[1], 0)
        XCTAssertEqual(heat.busiest, 3)
        XCTAssertEqual(APCalendar.heatStrength(3, busiest: 3), 0.90)   // 25 + round(3/3*65)
        XCTAssertEqual(APCalendar.heatStrength(1, busiest: 3), 0.47)   // 25 + round(21.67)
        XCTAssertNil(APCalendar.heatStrength(0, busiest: 3))
        XCTAssertEqual(APCalendar.heat([]).busiest, 1)
    }

    func testStatusLabelsCoverEveryStatusInBothLanguages() {
        for raw in ["not_started", "ready", "in_progress", "blocked", "needs_review", "completed", "weird", ""] {
            XCTAssertFalse(APStatus(raw: raw).label(english: false).isEmpty)
            XCTAssertFalse(APStatus(raw: raw).label(english: true).isEmpty)
        }
        XCTAssertEqual(APStatus(raw: "needs_review").label(english: true), "Needs review")
        XCTAssertEqual(APStatus(raw: "blocked").tone, .danger)
    }

    // MARK: Calendar

    func testCalendarDerivesTheSameEventsAsThePage() {
        let projects = APProjectList(json: json(projectsJSON)).projects
        let events = APCalendar.events(from: projects, finalLabel: "التسليم النهائي")
        // p1: final + 1 milestone + 2 tasks with/without date (only one has a date); p3: final. p2: nothing.
        XCTAssertEqual(events.count, 4)
        XCTAssertEqual(events.map(\.date), events.map(\.date).sorted())
        XCTAssertEqual(events.filter(\.isFinal).count, 2)
        XCTAssertEqual(events.first { $0.id == "f_p1" }?.subtitle, "التسليم النهائي")
        let months = APCalendar.months(events)
        XCTAssertEqual(months.map(\.key), ["2026-11", "2026-12"])
        XCTAssertEqual(months.map(\.events.count), [1, 3])
        XCTAssertEqual(APCalendar.openMonth(months, now: now), "2026-12")
        XCTAssertEqual(APCalendar.openMonth(months, now: APDate.parse("2027-03-01T00:00:00Z")!), "2026-12")   // none ahead: the last
        XCTAssertEqual(APCalendar.next(events, now: now)?.id, "f_p1")
    }

    // MARK: Notifications

    private func feed() -> APNoticeFeed {
        let notes = json("""
        {"notifications":[
          {"id":"n1","priority":"normal","title":"تعليق","body":"b1","createdAt":"2026-12-05T10:00:00.000Z"},
          {"id":"n2","priority":"important","title":"موعد","body":"b2","requiresAction":true,"createdAt":"2026-12-06T09:00:00.000Z","targetPath":"/app/project/p1"},
          {"id":"n3","priority":"critical","title":"نزاهة","body":"b3","readAt":"2026-12-06T10:00:00.000Z","createdAt":"2026-12-04T09:00:00.000Z"},
          {"title":"بلا معرّف"}
        ]}
        """)
        let dash = json("""
        {"summary":{"risks":[{"projectId":"p9","projectTitle":"مشروع","message":"خطر"}],
                    "upcoming":[{"id":"u1","title":"قريب","date":"2026-12-07T08:00:00.000Z","projectId":"p1"},
                                {"id":"u2","title":"بعيد","date":"2026-12-30T08:00:00.000Z"},
                                {"id":"u3","title":"تاريخ سيئ","date":"???"}]}}
        """)
        let d = APNoticeFeed.dashboard(from: dash)
        return APNoticeFeed(records: APNoticeFeed.records(from: notes), risks: d.risks, upcoming: d.upcoming)
    }

    func testNoticesMergeTheWayThePageDoes() {
        let list = APNotices.merge(feed(), english: false, now: now)
        XCTAssertEqual(list.count, 6)  // 3 stored + 1 risk + 2 valid deadlines (the bad date is skipped)
        // critical first (n3 stored critical, u1 is < 2 days), then important (n2, risk), then normal
        XCTAssertEqual(list.first?.priority, .critical)
        XCTAssertEqual(list.map(\.priority), list.map(\.priority).sorted())
        let u1 = list.first { $0.id == "deadline-u1" }
        XCTAssertEqual(u1?.priority, .critical); XCTAssertEqual(u1?.detail, "1 يوم متبقٍ"); XCTAssertEqual(u1?.targetPath, "/app/project/p1")
        let u2 = list.first { $0.id == "deadline-u2" }
        XCTAssertEqual(u2?.priority, .normal); XCTAssertEqual(u2?.requiresAction, false)
        let risk = list.first { $0.kind == .risk }
        XCTAssertEqual(risk?.priority, .important); XCTAssertEqual(risk?.targetPath, "/app/project/p9"); XCTAssertTrue(risk?.requiresAction ?? false)
        XCTAssertEqual(APNotices.merge(feed(), english: true, now: now).first { $0.id == "deadline-u1" }?.detail, "1 days remaining")
    }

    func testOverdueDeadlineSaysSo() {
        let f = APNoticeFeed(upcoming: [APUpcoming(id: "x", title: "فات", date: "2026-12-05T00:00:00.000Z")])
        XCTAssertEqual(APNotices.merge(f, english: false, now: now).first?.detail, "موعده اليوم أو متأخر")
        XCTAssertEqual(APNotices.merge(f, english: true, now: now).first?.detail, "Due today or overdue")
    }

    /// The expected rows were produced by running the page's own merge (the `useMemo` in src/pages/Notifications.tsx,
    /// `sort` by rank then `localeCompare` on the date, with Date.now fixed at 2026-12-06T12:00Z) over this same feed.
    /// It pins the order of ties (same priority and same date keep their arrival order; undated rows come last in
    /// their priority), the day arithmetic around the 2 / 7 day lines and the three counters.
    func testNoticeMergeOrderIsTheWebsOrderExactly() {
        let notes = json("""
        {"notifications":[
          {"id":"a","priority":"normal","title":"A","body":"ba","createdAt":"2026-12-05T10:00:00.000Z"},
          {"id":"b","priority":"important","title":"B","body":"bb","requiresAction":true,"createdAt":"2026-12-06T09:00:00.000Z"},
          {"id":"c","priority":"critical","title":"C","body":"bc","readAt":"2026-12-06T10:00:00.000Z","createdAt":"2026-12-04T09:00:00.000Z"},
          {"id":"d","priority":"normal","title":"D","body":"bd","requiresAction":true,"createdAt":"2026-12-05T10:00:00.000Z"},
          {"id":"e","priority":"important","title":"E","body":"be","createdAt":"2026-12-06T09:00:00.000Z"},
          {"id":"f","priority":"normal","title":"F","body":"bf","createdAt":""}
        ]}
        """)
        let dash = json("""
        {"summary":{"risks":[{"projectId":"p9","projectTitle":"R1","message":"m1"},{"projectId":"p8","projectTitle":"R2","message":"m2"}],
          "upcoming":[{"id":"u1","title":"U1","date":"2026-12-07T08:00:00.000Z","projectId":"p1"},
                      {"id":"u2","title":"U2","date":"2026-12-30T08:00:00.000Z"},
                      {"id":"u3","title":"U3","date":"2026-12-06T08:00:00.000Z","projectId":"p3"},
                      {"id":"u4","title":"U4","date":"2026-12-13T12:00:00.000Z"},
                      {"id":"u5","title":"U5","date":"2026-12-13T12:00:01.000Z"},
                      {"id":"u6","title":"U6","date":"2026-12-09T12:00:00.000Z"},
                      {"id":"u7","title":"U7","date":"2026-12-09T12:00:01.000Z"},
                      {"id":"u8","title":"U8","date":"2026-12-05"}]}}
        """)
        let d = APNoticeFeed.dashboard(from: dash)
        let list = APNotices.merge(APNoticeFeed(records: APNoticeFeed.records(from: notes), risks: d.risks, upcoming: d.upcoming), english: true, now: now)
        // id, priority, detail (English), requiresAction, unread: exactly what the page's code yields.
        let expected: [(String, APPriority, String, Bool, Bool)] = [
            ("deadline-u1", .critical, "1 days remaining", true, true),
            ("deadline-u3", .critical, "Due today or overdue", true, true),
            ("deadline-u8", .critical, "Due today or overdue", true, true),
            ("c", .critical, "bc", false, false),
            ("deadline-u4", .important, "7 days remaining", true, true),
            ("deadline-u7", .important, "4 days remaining", true, true),
            ("deadline-u6", .important, "3 days remaining", true, true),
            ("b", .important, "bb", true, true),
            ("e", .important, "be", false, true),
            ("risk-p9-m1", .important, "m1", true, true),
            ("risk-p8-m2", .important, "m2", true, true),
            ("deadline-u2", .normal, "24 days remaining", false, true),
            ("deadline-u5", .normal, "8 days remaining", false, true),
            ("a", .normal, "ba", false, true),
            ("d", .normal, "bd", true, true),
            ("f", .normal, "bf", false, true),
        ]
        XCTAssertEqual(list.map(\.id), expected.map(\.0))
        for (row, want) in zip(list, expected) {
            XCTAssertEqual(row.priority, want.1, row.id); XCTAssertEqual(row.detail, want.2, row.id)
            XCTAssertEqual(row.requiresAction, want.3, row.id); XCTAssertEqual(!row.read, want.4, row.id)
        }
        let c = APNotices.counts(list)
        XCTAssertEqual([c.attention, c.unread, c.total, c.calm], [12, 15, 16, 4])
    }

    func testNoticeViewsAndCounts() {
        let list = APNotices.merge(feed(), english: false, now: now)
        let c = APNotices.counts(list)
        XCTAssertEqual(c.total, 6)
        XCTAssertEqual(c.attention, list.filter { $0.priority != .normal || $0.requiresAction }.count)
        XCTAssertEqual(c.attention + c.calm, c.total)
        XCTAssertEqual(c.unread, 5)   // n3 is read
        XCTAssertEqual(APNotices.filter(list, view: .all).count, 6)
        XCTAssertEqual(APNotices.filter(list, view: .unread).count, 5)
        XCTAssertTrue(APNotices.filter(list, view: .attention).allSatisfy { $0.priority != .normal || $0.requiresAction })
    }

    func testOnlySameOriginAppRoutesCanBeOpenedFromANotice() {
        XCTAssertEqual(APNotices.safeTarget("/app/project/p1"), "/app/project/p1")
        XCTAssertEqual(APNotices.safeTarget("/app/course/c1/assignment/a1/submissions"), "/app/course/c1/assignment/a1/submissions")
        XCTAssertNil(APNotices.safeTarget("https://evil.example/app"))
        XCTAssertNil(APNotices.safeTarget("//evil.example"))
        XCTAssertNil(APNotices.safeTarget("/app/../admin"))
        XCTAssertNil(APNotices.safeTarget("/api/projects"))
        XCTAssertNil(APNotices.safeTarget("javascript:alert(1)"))
        XCTAssertNil(APNotices.safeTarget("/app/x\"onload"))
        XCTAssertNil(APNotices.safeTarget(nil))
    }

    func testPreferencesDecodeBothShapesAndNeverTrustAnOddDigest() {
        let wrapped = APPrefs(json: json(#"{"success":true,"preferences":{"inApp":true,"email":false,"push":true,"digest":"daily","quietHours":{"enabled":false,"start":"23:00","end":"06:00"},"timezone":"Asia/Kuwait"}}"#))
        XCTAssertEqual(wrapped.email, false); XCTAssertEqual(wrapped.push, true); XCTAssertEqual(wrapped.digest, "daily")
        XCTAssertEqual(wrapped.quietHours, APQuietHours(enabled: false, start: "23:00", end: "06:00"))
        let odd = APPrefs(json: json(#"{"digest":"hourly"}"#))
        XCTAssertEqual(odd.digest, "realtime"); XCTAssertEqual(odd, { var d = APPrefs.defaults; d.digest = "realtime"; return d }())
        let body = APPrefsPatch.body(email: true, digest: "weekly")
        XCTAssertEqual(body["email"] as? Bool, true); XCTAssertEqual(body["digest"] as? String, "weekly"); XCTAssertNil(body["push"])
    }

    func testFeedRoundTripsThroughTheCache() throws {
        let f = feed()
        XCTAssertEqual(try JSONDecoder().decode(APNoticeFeed.self, from: JSONEncoder().encode(f)), f)
    }

    // MARK: Courses

    func testCoursesAndBriefDecode() {
        let courses = APCourseList(json: json(#"{"courses":[{"id":"c1","code":"CS310","title":"هندسة","term":"خريف","aiPolicy":{"level":4}},{"id":"c2","code":"X","title":"Y","status":"archived"},{"code":"no id"}]}"#))
        XCTAssertEqual(courses.courses.map(\.id), ["c1", "c2"])
        XCTAssertEqual(courses.courses[0].policyLevel, 4); XCTAssertEqual(courses.courses[1].policyLevel, 2)
        XCTAssertTrue(courses.courses[1].isArchived)
        XCTAssertEqual(courses.courses[0].display, "CS310 · هندسة")
        let brief = APBrief(json: json(#"{"success":true,"brief":{"courses":4,"assignments":10,"publishedAssignments":9,"health":{"policyConfirmed":75},"actions":[{"id":"a","priority":"critical","title":"t","detail":"d","path":"/app/course/c1"},{"id":"b","priority":"important"},{"id":"c","priority":"normal"},{"id":"d","priority":"whatever"}]}}"#))
        XCTAssertEqual(brief.courses, 4); XCTAssertEqual(brief.published, 9); XCTAssertEqual(brief.policyConfirmed, 75)
        XCTAssertEqual(brief.groups.map(\.key), ["critical", "important", "improve"])
        XCTAssertEqual(brief.groups.map(\.count), [1, 1, 2])
        XCTAssertEqual(try? JSONDecoder().decode(APBrief.self, from: JSONEncoder().encode(brief)), brief)
    }

    func testCourseBodyIsTheShapeThePageSends() {
        let preset = APPolicyPreset.presets(english: false).first { $0.level == 2 }!
        let body = preset.courseBody(code: "  BUS 342 ", title: " إدارة المشاريع ", term: "  ")
        XCTAssertEqual(body["code"] as? String, "BUS 342"); XCTAssertEqual(body["title"] as? String, "إدارة المشاريع")
        XCTAssertEqual(body["status"] as? String, "active"); XCTAssertNil(body["term"])
        let policy = body["aiPolicy"] as? [String: Any]
        XCTAssertEqual(policy?["level"] as? Int, 2); XCTAssertEqual(policy?["provenance"] as? String, "course_policy")
        XCTAssertEqual(policy?["disclosureRequired"] as? Bool, true); XCTAssertEqual(policy?["needsConfirmation"] as? Bool, false)
        XCTAssertEqual(preset.courseBody(code: "A", title: "B", term: "خريف 2026")["term"] as? String, "خريف 2026")
        XCTAssertEqual(APPolicyPreset.presets(english: true).map(\.level), [1, 2, 4])
        XCTAssertEqual(APPolicyPreset.presets(english: true)[0].title, "Plan and understand only")
        XCTAssertEqual(APPolicyPreset.presets(english: false)[2].labeledTitle, "L4 · مسودة معلنة")
    }

    func testProfessorPageWordsMatchTheWeb() {
        XCTAssertEqual(APCopilotPrompts.prompts(english: false), ["راجع تكليفاتي وحدد فجوات المتطلبات ومعايير التقييم.",
                                                              "اقترح أسئلة تقيس الفهم والتطبيق لا الحفظ.",
                                                              "ما أهم شيء يحتاج انتباهي قبل نشر التكليف القادم؟"])
        XCTAssertEqual(APCopilotPrompts.prompts(english: true).count, 3)
        XCTAssertEqual(APBrief.priorityLabel("critical", english: false), "حرج")
        XCTAssertEqual(APBrief.priorityLabel("important", english: true), "Important")
        XCTAssertEqual(APBrief.priorityLabel("normal", english: false), "تحسين")
        XCTAssertEqual(APBrief.priorityKey("whatever"), "improve")
    }

    func testACourseNeedsACodeAndATitle() {
        XCTAssertFalse(APCourses.canCreate(code: "", title: "x")); XCTAssertFalse(APCourses.canCreate(code: "x", title: "  "))
        XCTAssertTrue(APCourses.canCreate(code: "x", title: "y"))
    }

    func testJoinLinkPutsTheSecretInTheFragmentNotTheQuery() {
        let url = APCourses.joinLink(base: URL(string: "https://academicos-edu.web.app")!, secret: "ab+c/d=")
        XCTAssertEqual(url?.host, "academicos-edu.web.app"); XCTAssertEqual(url?.path, "/app/settings")
        XCTAssertNil(url?.query)
        XCTAssertEqual(url?.fragment, "join=ab%2Bc%2Fd%3D")
        XCTAssertNil(APCourses.joinLink(base: URL(string: "https://x.test")!, secret: ""))
    }

    func testIdsInPathsAreCheckedBeforeTheyAreUsed() {
        XCTAssertEqual(AcademicIDs.projectPath("demo_project_1-1"), "/app/project/demo_project_1-1")
        XCTAssertNil(AcademicIDs.projectPath("../admin")); XCTAssertNil(AcademicIDs.projectPath("a/b")); XCTAssertNil(AcademicIDs.projectPath(""))
        XCTAssertEqual(AcademicIDs.coursePath("c1", newAssignment: true), "/app/course/c1?new=assignment")
    }

    func testCopilotAnswerIsReadLeniently() {
        let c = APCourses.Copilot(json: json(#"{"success":true,"answer":"نعم","suggestions":["أ","ب",3],"warnings":[]}"#))
        XCTAssertEqual(c.answer, "نعم"); XCTAssertEqual(c.suggestions, ["أ", "ب"]); XCTAssertTrue(c.warnings.isEmpty)
    }

    func testAnswersTravelThroughTheKitClientAsLooseObjects() async throws {
        StubProtocol.requests = []
        StubProtocol.handler = { _ in (200, Data(#"{"success":true,"projects":[{"id":"p1","title":"T","progress":10}]}"#.utf8), [:]) }
        let cfg = URLSessionConfiguration.ephemeral; cfg.protocolClasses = [StubProtocol.self]
        let session = await KitSession(config: testConfig(), configuration: cfg, store: KitStore(namespace: "ac-test", directory: FileManager.default.temporaryDirectory))
        let object: APObject = try await session.api.get("/api/projects")
        XCTAssertEqual(APProjectList(json: object.dict).projects.first?.id, "p1")
    }

    func testWebFirstShowsEveryDestinationAsThePage() {
        // Web-first (Dec 9 2026): no native screen covers a page until one is proven more beautiful.
        XCTAssertTrue(APScreen.nativeScreens.isEmpty)
    }

    func testTabRailNeedsPositiveEvidence() {
        // Duo closed: a visible bar, in a window, taller than wide.
        XCTAssertTrue(ShellTabRail.tabsOnSide(barVisible: true, inWindow: true, width: 80, height: 500))
        // A bottom bar, a hidden bar, a bar out of the window, or no frame yet: never «side» (fails closed).
        XCTAssertFalse(ShellTabRail.tabsOnSide(barVisible: true, inWindow: true, width: 390, height: 83))
        XCTAssertFalse(ShellTabRail.tabsOnSide(barVisible: false, inWindow: true, width: 80, height: 500))
        XCTAssertFalse(ShellTabRail.tabsOnSide(barVisible: true, inWindow: false, width: 80, height: 500))
        XCTAssertFalse(ShellTabRail.tabsOnSide(barVisible: true, inWindow: true, width: 0, height: 0))
        XCTAssertFalse(ShellTabRail.tabsOnSide(barVisible: false, inWindow: false, width: 0, height: 0))
    }

    func testSplitSearchHidesTheHeaderCopyOnlyWhileTheSidebarShowsOne() {
        XCTAssertTrue(ShellTabRail.splitSearch(sidebarShown: true, canSearch: true, signedIn: true))
        XCTAssertFalse(ShellTabRail.splitSearch(sidebarShown: false, canSearch: true, signedIn: true), "sidebar slid away: header keeps it")
        XCTAssertFalse(ShellTabRail.splitSearch(sidebarShown: true, canSearch: false, signedIn: true), "no sidebar search: header keeps it")
        XCTAssertFalse(ShellTabRail.splitSearch(sidebarShown: true, canSearch: true, signedIn: false), "signed out: bare page")
        XCTAssertEqual(ShellTabRail.splitSearchScript(true), "document.documentElement.setAttribute('data-split-search','1')")
        XCTAssertEqual(ShellTabRail.splitSearchScript(false), "document.documentElement.removeAttribute('data-split-search')")
    }

    func testTabsAtBottomNeedsItsOwnEvidence() {
        XCTAssertTrue(ShellTabRail.tabsAtBottom(barVisible: true, inWindow: true, width: 390, height: 83, minY: 761, midY: 422))
        // Side bar, top bar, hidden, out of window, unplaced: not «bottom» either (no `!side` shortcut).
        XCTAssertFalse(ShellTabRail.tabsAtBottom(barVisible: true, inWindow: true, width: 80, height: 500, minY: 0, midY: 290))
        XCTAssertFalse(ShellTabRail.tabsAtBottom(barVisible: true, inWindow: true, width: 390, height: 50, minY: 0, midY: 422))
        XCTAssertFalse(ShellTabRail.tabsAtBottom(barVisible: false, inWindow: true, width: 390, height: 83, minY: 761, midY: 422))
        XCTAssertFalse(ShellTabRail.tabsAtBottom(barVisible: true, inWindow: false, width: 390, height: 83, minY: 761, midY: 422))
        XCTAssertFalse(ShellTabRail.tabsAtBottom(barVisible: true, inWindow: true, width: 0, height: 0, minY: 0, midY: 0))
    }

    func testRailMarkTellsThePageWhatTheCapsuleDraws() {
        XCTAssertEqual(ShellTabRail.mark(tabsOnSide: true, search: true, bell: true), "search bell")
        XCTAssertEqual(ShellTabRail.mark(tabsOnSide: true, search: false, bell: true), "bell")
        XCTAssertEqual(ShellTabRail.mark(tabsOnSide: false, search: true, bell: true), "")
        XCTAssertTrue(ShellTabRail.markScript("").contains("removeAttribute('data-native-rail')"))
        XCTAssertTrue(ShellTabRail.markScript("search');alert(1)//").contains("setAttribute('data-native-rail','searchalert')"))
    }

    func testDuoRailAttributeOnlyWhileTheBarIsUp() {
        // The bar is up exactly when there is a mark: then the page gets data-duo-rail="1" (web view inset, no
        // double top gap); with the bar hidden the attribute is removed and nothing else changes.
        for side in [true, false] { for search in [true, false] { for bell in [true, false] {
            let mark = ShellTabRail.mark(tabsOnSide: side, search: search, bell: bell)
            let up = ShellTabRail.showsBar(tabsOnSide: side, drawn: ShellTabRail.drawn(search: search, alerts: bell))
            XCTAssertEqual(!mark.isEmpty, up)
            XCTAssertEqual(ShellTabRail.markScript(mark).contains("setAttribute('data-duo-rail','1')"), up)
            XCTAssertEqual(ShellTabRail.markScript(mark).contains("removeAttribute('data-duo-rail')"), !up)
        } } }
    }

    func testTabRailBarOnlyWithAButtonToLift() {
        XCTAssertEqual(ShellTabRail.drawn(search: true, alerts: true), 2)
        XCTAssertEqual(ShellTabRail.drawn(search: false, alerts: false), 0)
        XCTAssertEqual(ShellTabRail.drawn(search: false, alerts: false, extra: 1), 1)
        XCTAssertTrue(ShellTabRail.showsBar(tabsOnSide: true, drawn: 1))
        XCTAssertFalse(ShellTabRail.showsBar(tabsOnSide: true, drawn: 0))
        XCTAssertFalse(ShellTabRail.showsBar(tabsOnSide: false, drawn: 2))
    }

    func testRailMarkLeavesWithItsTab() {
        var o = ShellRailMarkOwner()
        // A top-level web tab with the bar up: the page gets the mark and data-duo-rail.
        XCTAssertEqual(o.show("home", mark: "search bell"), "search bell")
        // The same web view pushed in «المزيد» (or under a native screen's titled bar): the tab left, no mark.
        XCTAssertEqual(o.hide("home"), "")
        XCTAssertTrue(ShellTabRail.markScript(o.mark).contains("removeAttribute('data-duo-rail')"))
        // Switching tabs: the new tab may appear before the old one disappears; the old one never clears it.
        _ = o.show("home", mark: "search")
        XCTAssertEqual(o.show("courses", mark: "bell"), "bell")
        XCTAssertEqual(o.hide("home"), "bell")
        XCTAssertEqual(o.hide("courses"), "")
    }
}
