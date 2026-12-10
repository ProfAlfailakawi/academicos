import XCTest
@testable import NativeKit
@testable import AcademicLogic

/// The assistant's reading of Arabic and English (normalization, stems, times), its allow-list and the checks on every
/// plan, the routing between the on-device model and the rules, and the morning brief's words.
final class AssistantTextTests: XCTestCase {
    func testArabicIsFoldedToOneSpelling() {
        XCTAssertEqual(AssistantText.normalize("أَخْفِ بطاقةَ الموعد!"), "اخف بطاقه الموعد", "tashkeel, taa marbuta, punctuation")
        XCTAssertEqual(AssistantText.normalize("إلى آخر ٱلأسبوع"), "الي اخر الاسبوع", "every alef, alef maqsura")
        XCTAssertEqual(AssistantText.normalize("مسؤول رئيس"), "مسوول رييس", "hamza seats")
        XCTAssertEqual(AssistantText.normalize("مواعيـــدي"), "مواعيدي", "tatweel")
        XCTAssertEqual(AssistantText.normalize("الساعة ٦:٣٠ أو ۷"), "الساعه 6:30 او 7", "Arabic-Indic and Persian digits")
        XCTAssertEqual(AssistantText.normalize("ما الذي يحتاجني؟"), "ما الذي يحتاجني")
        XCTAssertEqual(AssistantText.normalize("  What's   DUE?  "), "what s due")
        XCTAssertEqual(AssistantText.normalize("Café ＤＵＥ"), "cafe due", "accents and full-width letters")
    }

    func testTheLanguageIsTheScriptTheTextIsWrittenIn() {
        XCTAssertEqual(AssistantText.language(of: "ما الذي يحتاجني؟"), "ar")
        XCTAssertEqual(AssistantText.language(of: "open التقويم"), "ar", "any Arabic letter makes it Arabic")
        XCTAssertEqual(AssistantText.language(of: "What needs me?"), "en")
        XCTAssertNil(AssistantText.language(of: "6:30 ?"))
    }

    func testStemsMeetTheWordsOfTheCatalogue() {
        XCTAssertEqual(AssistantText.stem("الواجبات"), "واجب")
        XCTAssertEqual(AssistantText.stem("واجب"), "واجب", "a leading و that belongs to the word stays")
        XCTAssertEqual(AssistantText.stem("بحث"), "بحث")
        XCTAssertEqual(AssistantText.stem("مواعيدي"), "مواعيد")
        XCTAssertEqual(AssistantText.stem("بالتقويم"), "تقويم")
        XCTAssertEqual(AssistantText.stem("يحتاجني"), "يحتاج")
        XCTAssertEqual(AssistantText.stem("deadlines"), "deadline")
        XCTAssertEqual(AssistantText.stem("address"), "address")
        XCTAssertEqual(AssistantText.stems("ابي لو سمحت مواعيدي"), ["مواعيد"], "Gulf politeness words are fillers")
        XCTAssertTrue(AssistantText.similar("اخف", "اخفاء"))
        XCTAssertFalse(AssistantText.similar("وقت", "وقف"))
        XCTAssertFalse(AssistantText.similar("مشاريع", "مشروع"))
    }

    func testTimesAsPeopleWriteThem() {
        let cases: [(String, Int, Int)] = [
            ("6:30", 6, 30), ("الساعة ٦:٣٠", 6, 30), ("الساعة 7 ونص", 7, 30), ("سبعة وربع الصبح", 7, 15),
            ("الساعة ٨ الا ربع", 7, 45), ("الساعة ٨ إلا ثلث", 7, 40), ("الساعه تسع وثلث", 9, 20), ("7 مساءً", 19, 0),
            ("ملخص الصباح الساعة 9 المسا", 21, 0), ("7pm", 19, 0), ("6:30pm", 18, 30), ("at 7 30", 7, 30),
            ("half past six", 6, 30), ("six thirty", 6, 30), ("quarter past seven", 7, 15), ("quarter to eight", 7, 45),
            ("12 am", 0, 0), ("12 الظهر", 12, 0), ("18:05", 18, 5),
        ]
        for (text, h, m) in cases {
            let t = AssistantText.time(in: text)
            XCTAssertEqual(t?.hour, h, text); XCTAssertEqual(t?.minute, m, text)
        }
        for text in ["الساعة 25", "6:75", "شغل الملخص", "", "tomorrow"] { XCTAssertNil(AssistantText.time(in: text), text) }
    }

    func testClockUsesLatinDigits() {
        XCTAssertEqual(AssistantText.clock(hour: 14, minute: 5, english: false), "2:05 م")
        XCTAssertEqual(AssistantText.clock(hour: 0, minute: 0, english: true), "12:00 AM")
        XCTAssertEqual(AssistantText.clock(hour: 7, minute: 30, english: false), "7:30 ص")
    }
}

final class AssistantMatcherTests: XCTestCase {
    typealias C = AcademicAssistantCatalog
    private let all = C.Context(destinations: ["/app/dashboard", "/app/notifications", "/app/calendar", "/app/projects", "/app/upload"],
                                canSearch: true, liveShowing: true, briefOn: false, unread: 3)
    private let arabicScreens = [AssistantDestination(id: "/app/dashboard", label: "الرئيسية"),
                                 AssistantDestination(id: "/app/notifications", label: "التنبيهات"),
                                 AssistantDestination(id: "/app/calendar", label: "التقويم"),
                                 AssistantDestination(id: "/app/projects", label: "مشاريعي")]
    private let englishScreens = [AssistantDestination(id: "/app/dashboard", label: "Home"),
                                  AssistantDestination(id: "/app/calendar", label: "Calendar"),
                                  AssistantDestination(id: "/app/projects", label: "My projects")]

    private func matcher(_ c: C.Context? = nil, english: Bool = false) -> AssistantMatcher {
        AssistantMatcher(actions: C.actions(c ?? all), destinations: english ? englishScreens : arabicScreens)
    }

    func testArabicAndGulfRequestsFindTheirAction() {
        let m = matcher()
        let cases: [(String, String)] = [
            ("ما الذي يحتاجني؟", C.needs), ("شنو يبي مني؟", C.needs), ("وش المطلوب مني", C.needs), ("في شي عاجل؟", C.needs),
            ("وش عندي اليوم", C.brief), ("ملخص اليوم", C.brief), ("شلون يومي؟", C.brief),
            ("متى التسليم؟", C.deadlines), ("كم باقي على التسليم", C.deadlines), ("مواعيدي", C.deadlines), ("الواجبات القادمة", C.deadlines),
            ("مشاريعي", C.projects),
            ("اجعل التنبيهات مقروءة", C.markRead), ("خل كل التنبيهات مقروءه", C.markRead),
            ("أخفِ بطاقة الموعد", C.hideLive),
            ("شغّل ملخص الصباح", C.briefOn), ("وقف الملخص", C.briefOff), ("طفي ملخص الصباح", C.briefOff),
            ("غير وقت الملخص إلى ٧ مساءً", C.briefTime),
            ("ابحث عن مشروع التخرج", C.search), ("حلّل واجب", C.upload), ("ارفع تكليف جديد", C.upload),
            ("وش تقدر تسوي؟", C.help), ("ساعدني", C.help),
        ]
        for (text, id) in cases { XCTAssertEqual(m.plan(for: text)?.action, id, text) }
        XCTAssertNil(m.plan(for: "مرحبا"))
        XCTAssertNil(m.plan(for: "؟؟"))
    }

    func testEnglishRequestsFindTheirAction() {
        let m = matcher(english: true)
        let cases: [(String, String)] = [
            ("What needs my attention?", C.needs), ("anything urgent?", C.needs),
            ("what's due this week", C.deadlines), ("When is my next deadline?", C.deadlines),
            ("brief me", C.brief), ("Today's brief", C.brief),
            ("my projects", C.projects), ("mark all as read", C.markRead), ("hide the deadline card", C.hideLive),
            ("turn off the morning brief", C.briefOff), ("search for statistics", C.search),
            ("analyze an assignment", C.upload), ("what can you do", C.help),
        ]
        for (text, id) in cases { XCTAssertEqual(m.plan(for: text)?.action, id, text) }
        XCTAssertNil(m.plan(for: "hello there"))
    }

    func testAnOpenNamesOnlyAPublishedScreen() {
        let m = matcher()
        XCTAssertEqual(m.plan(for: "افتح التقويم"), AssistantPlan(action: C.open, screen: "/app/calendar"))
        XCTAssertEqual(m.plan(for: "التقويم"), AssistantPlan(action: C.open, screen: "/app/calendar"), "a screen alone opens it")
        XCTAssertEqual(m.plan(for: "وديني المشاريع"), AssistantPlan(action: C.open, screen: "/app/projects"))
        XCTAssertEqual(m.plan(for: "روح للرئيسية"), AssistantPlan(action: C.open, screen: "/app/dashboard"))
        XCTAssertEqual(matcher(english: true).plan(for: "open calendar"), AssistantPlan(action: C.open, screen: "/app/calendar"))
        XCTAssertNotEqual(m.plan(for: "افتح الإعدادات")?.action, C.open, "no such screen: never an open")
    }

    func testTimesTravelWithTheBriefActions() {
        let m = matcher()
        XCTAssertEqual(m.plan(for: "شغّل ملخص الصباح الساعة ٦:٣٠"), AssistantPlan(action: C.briefOn, hour: 6, minute: 30))
        XCTAssertEqual(m.plan(for: "غير وقت الملخص إلى ٧ مساءً"), AssistantPlan(action: C.briefTime, hour: 19, minute: 0))
        XCTAssertEqual(m.plan(for: "خل الملخص الساعة سبعة ونص"), AssistantPlan(action: C.briefTime, hour: 7, minute: 30))
        XCTAssertEqual(m.plan(for: "شغل الملخص"), AssistantPlan(action: C.briefOn), "no time: on at the chosen time")
        let e = matcher(english: true)
        XCTAssertEqual(e.plan(for: "turn on the morning brief at 6:30"), AssistantPlan(action: C.briefOn, hour: 6, minute: 30))
        XCTAssertEqual(e.plan(for: "change the brief time to 7pm"), AssistantPlan(action: C.briefTime, hour: 19, minute: 0))
        XCTAssertEqual(e.plan(for: "brief at 7"), AssistantPlan(action: C.briefTime, hour: 7, minute: 0))
        XCTAssertNotEqual(m.plan(for: "عندي 3 مهام")?.action, C.briefTime, "a number alone is not a new brief time")
    }

    func testEveryPlanIsCheckedAgainstTheAllowList() {
        let m = matcher()
        XCTAssertNil(m.validate(AssistantPlan(action: "deleteEverything")), "an id outside the allow-list")
        XCTAssertNil(m.validate(AssistantPlan(action: C.open, screen: "/app/admin")), "a screen the account does not have")
        XCTAssertNil(m.validate(AssistantPlan(action: C.open, screen: "javascript:alert(1)")))
        XCTAssertNil(m.validate(AssistantPlan(action: C.open)), "an open without its screen")
        XCTAssertNil(m.validate(AssistantPlan(action: C.briefTime)), "a new time without the time")
        XCTAssertNil(m.validate(AssistantPlan(action: C.briefTime, hour: 25)))
        XCTAssertNil(m.validate(AssistantPlan(action: C.briefTime, hour: 7, minute: 60)))
        XCTAssertEqual(m.validate(AssistantPlan(action: C.briefOn, hour: 6)), AssistantPlan(action: C.briefOn, hour: 6, minute: 0))
        XCTAssertEqual(m.validate(AssistantPlan(action: C.needs, screen: "/app/calendar", hour: 3)), AssistantPlan(action: C.needs),
                       "parameters an action does not take are dropped")
    }

    func testTheAllowListFollowsTheAccountAndTheMoment() {
        let ids = Set(C.actions(all).map(\.id))
        XCTAssertEqual(ids, [C.brief, C.needs, C.deadlines, C.search, C.projects, C.upload, C.markRead, C.hideLive,
                             C.briefTime, C.briefOn, C.briefOff, C.open, C.help])
        XCTAssertEqual(C.actions(all).count, ids.count, "ids are unique")
        let teacher = C.Context(destinations: ["/app/dashboard", "/app/courses"], canSearch: false)
        let tIDs = Set(C.actions(teacher).map(\.id))
        for gone in [C.projects, C.upload, C.markRead, C.hideLive, C.search] { XCTAssertFalse(tIDs.contains(gone), gone) }
        let m = AssistantMatcher(actions: C.actions(teacher), destinations: [])
        XCTAssertNotEqual(m.plan(for: "اجعل التنبيهات مقروءة")?.action, C.markRead)
        XCTAssertNil(m.validate(AssistantPlan(action: C.markRead)), "a change this account cannot make is refused even if asked for")
    }

    func testChangesWaitForConfirmationAndAnswersDoNot() {
        let kinds = Dictionary(uniqueKeysWithValues: C.actions(all).map { ($0.id, $0.kind) })
        for id in [C.markRead, C.hideLive, C.briefOn, C.briefOff, C.briefTime] { XCTAssertEqual(kinds[id], .change, id) }
        for id in [C.brief, C.needs, C.deadlines, C.projects, C.help] { XCTAssertEqual(kinds[id], .answer, id) }
        for id in [C.open, C.search, C.upload] { XCTAssertEqual(kinds[id], .open, id) }
        // The chips: answers to start with, and «تعليم كمقروء» only when something is unread.
        XCTAssertTrue(C.actions(all).first { $0.id == C.markRead }!.suggested)
        XCTAssertFalse(C.actions(C.Context(destinations: all.destinations, unread: 0)).first { $0.id == C.markRead }!.suggested)
    }

    func testArabicAlwaysGoesToTheRules() async {
        // Apple's on-device model does not list Arabic (iOS / macOS 27.2): whatever this machine has, Arabic is read by the rules.
        let result = await AssistantEngine.plan(for: "ما الذي يحتاجني؟", matcher: matcher())
        XCTAssertEqual(result.engine, .rules)
        XCTAssertEqual(result.plan?.action, C.needs)
        XCTAssertTrue(AssistantEngine.status(language: "ar").hasPrefix("rules"))
    }
}

final class AcademicBriefTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kuwait")!
        return c
    }()
    /// Wednesday 9 December 2026, 07:00 in Kuwait.
    private lazy var morning: Date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 7))!

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func facts(_ dues: [AcademicBriefDue], attention: Int = 0) -> AcademicBriefFacts {
        AcademicBriefFacts(account: "u1", updatedAt: morning, attention: attention, dues: dues)
    }

    func testNoData() {
        XCTAssertEqual(AcademicBrief.compose(facts([]), at: morning, english: false, withAttention: true, calendar: calendar),
                       "صباح الخير — لا مهام مستحقة اليوم ولا مواعيد قادمة.")
        XCTAssertEqual(AcademicBrief.compose(facts([]), at: morning, english: true, withAttention: true, calendar: calendar),
                       "Good morning — Nothing is due today and no deadlines are coming up.")
    }

    func testOneTaskDueTodayWithItsTime() {
        let f = facts([AcademicBriefDue(due: at(9, 14), hasTime: true)])
        XCTAssertEqual(AcademicBrief.compose(f, at: morning, english: false, withAttention: false, calendar: calendar),
                       "صباح الخير — عندك مهمة واحدة مستحقة اليوم، أقربها الساعة 2:00 م.")
        XCTAssertEqual(AcademicBrief.compose(f, at: morning, english: true, withAttention: false, calendar: calendar),
                       "Good morning — You have 1 task due today, the first at 2:00 PM.")
    }

    func testManyTasksAndWhatNeedsAttention() {
        let two = facts([AcademicBriefDue(due: at(9, 23, 59), hasTime: false), AcademicBriefDue(due: at(9, 10, 30), hasTime: true)], attention: 2)
        XCTAssertEqual(AcademicBrief.compose(two, at: morning, english: false, withAttention: true, calendar: calendar),
                       "صباح الخير — عندك مهمتان مستحقتان اليوم، أقربها الساعة 10:30 ص. عنصران يحتاجان انتباهك.")
        let five = facts((0..<5).map { AcademicBriefDue(due: at(9, 12 + $0), hasTime: true) })
        XCTAssertTrue(AcademicBrief.compose(five, at: morning, english: false, withAttention: false, calendar: calendar).contains("عندك 5 مهام مستحقة اليوم"))
        let twelve = facts((0..<12).map { AcademicBriefDue(due: at(9, 8, $0), hasTime: true) })
        XCTAssertTrue(AcademicBrief.compose(twelve, at: morning, english: false, withAttention: false, calendar: calendar).contains("عندك 12 مهمة مستحقة اليوم"))
        XCTAssertFalse(AcademicBrief.compose(two, at: morning, english: false, withAttention: false, calendar: calendar).contains("انتباهك"),
                       "attention counts only when they are fresh")
    }

    func testNothingTodayNamesTheNextDeadline() {
        let f = facts([AcademicBriefDue(due: at(12, 23, 59), hasTime: false), AcademicBriefDue(due: at(8, 9), hasTime: true)])
        XCTAssertEqual(AcademicBrief.compose(f, at: morning, english: false, withAttention: true, calendar: calendar),
                       "صباح الخير — لا مهام مستحقة اليوم، وأقرب موعد بعد 3 أيام.", "a past deadline is not counted")
        XCTAssertEqual(AcademicBrief.compose(facts([AcademicBriefDue(due: at(10, 9), hasTime: true)]), at: morning, english: false,
                                             withAttention: false, calendar: calendar),
                       "صباح الخير — لا مهام مستحقة اليوم، وأقرب موعد غدًا.")
        XCTAssertEqual(AcademicBrief.compose(f, at: morning, english: true, withAttention: false, calendar: calendar),
                       "Good morning — Nothing is due today; the next deadline is in 3 days.")
        XCTAssertTrue(AcademicBrief.compose(f, at: at(9, 19), english: false, withAttention: false, calendar: calendar).hasPrefix("مساء الخير"))
    }

    func testOldNumbersAreNeverStatedAsToday() {
        // Numbers read at 07:00 on the 9th, with two deadlines on the 10th and attention pending.
        let f = facts([AcademicBriefDue(due: at(10, 12), hasTime: true), AcademicBriefDue(due: at(10, 15), hasTime: true)], attention: 2)
        // The next morning (24 h later): still fresh, counts and attention are said.
        XCTAssertEqual(AcademicBrief.notification(f, at: at(10, 7), first: true, english: false, calendar: calendar),
                       "صباح الخير — عندك مهمتان مستحقتان اليوم، أقربها الساعة 12:00 م. عنصران يحتاجان انتباهك.")
        // A later morning in the schedule: fresh numbers but not the next brief, so no attention.
        XCTAssertFalse(AcademicBrief.notification(f, at: at(10, 7), first: false, english: false, calendar: calendar).contains("انتباهك"))
        // More than 36 h old at that morning: no counts at all, only a hedged line.
        let late = AcademicBrief.notification(f, at: at(10, 19, 1), first: true, english: false, calendar: calendar)
        XCTAssertEqual(late, "مساء الخير — افتح أكاديمك لترى ما يستحق اليوم.")
        for stale in [at(11, 7), at(15, 7)] {
            let ar = AcademicBrief.notification(f, at: stale, first: true, english: false, calendar: calendar)
            XCTAssertEqual(ar, "صباح الخير — افتح أكاديمك لترى ما يستحق اليوم.")
            XCTAssertNil(ar.rangeOfCharacter(from: .decimalDigits), "no number from old data")
            XCTAssertEqual(AcademicBrief.notification(f, at: stale, first: false, english: true, calendar: calendar),
                           "Good morning — Open AcademicOS to see what is due today.")
        }
        XCTAssertEqual(AcademicBrief.freshFor, 36 * 3600)
    }

    func testFactsComeFromTheSameDeadlinesAsTheWidget() {
        let now = at(9, 7)
        let feed = APNoticeFeed(
            records: [APNotificationRecord(json: ["id": "n1", "priority": "important", "title": "سري", "body": "سري", "requiresAction": true,
                                                  "createdAt": "2026-12-09T03:00:00.000Z"])!],
            upcoming: [APUpcoming(id: "u1", title: "ورقة", date: "2026-12-09"),
                       APUpcoming(id: "u2", title: "عرض", date: "2026-12-09T11:00:00.000Z"),
                       APUpcoming(id: "u3", title: "قديم", date: "2026-12-01")])
        let f = AcademicBrief.facts(feed: feed, account: "u1", english: false, now: now, calendar: calendar)
        XCTAssertEqual(f.dues.count, 2, "a deadline from an earlier day is left out")
        XCTAssertEqual(f.dues.first, AcademicBriefDue(due: at(9, 14), hasTime: true), "nearest first; 11:00Z is 2 pm in Kuwait")
        XCTAssertEqual(f.dues.last?.hasTime, false)
        XCTAssertEqual(f.attention, APNotices.counts(APNotices.merge(feed, english: false, now: now)).attention)
        let data = try! JSONEncoder().encode(f)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("ورقة"), "no title is kept for the brief")
    }

    func testFactsBelongToOnePerson() {
        let d = UserDefaults(suiteName: "brief-tests-\(UUID().uuidString)")!
        AcademicBrief.save(facts([AcademicBriefDue(due: at(10, 9), hasTime: true)]), in: d)
        XCTAssertNotNil(AcademicBrief.load(account: "u1", from: d))
        XCTAssertNil(AcademicBrief.load(account: "someone-else", from: d))
        XCTAssertNil(AcademicBrief.load(account: nil, from: d))
        AcademicBrief.clear(d)
        XCTAssertNil(AcademicBrief.load(account: "u1", from: d))
    }

    func testTheBriefIsScheduledForTheNextMornings() {
        var s = AssistantBriefSettings()
        s.hour = 7; s.minute = 0
        let before = s.fireDates(from: at(9, 6), count: 7, calendar: calendar)
        XCTAssertEqual(before.count, 7)
        XCTAssertEqual(before.first, at(9, 7), "today's, while it is still ahead")
        XCTAssertEqual(before.last, at(15, 7))
        XCTAssertEqual(s.fireDates(from: at(9, 7, 1), count: 7, calendar: calendar).first, at(10, 7), "then tomorrow's")
        let d = UserDefaults(suiteName: "brief-settings-\(UUID().uuidString)")!
        XCTAssertEqual(AssistantBriefSettings.load(d), AssistantBriefSettings(), "off by default, 7:00")
        s.enabled = true; s.hour = 6; s.minute = 30; s.save(d)
        XCTAssertEqual(AssistantBriefSettings.load(d), s)
    }

    func testTheAssistantIsNeverASectionOfThePage() {
        XCTAssertEqual(AcademicQuickOpen.assistant, "__assistant")
        XCTAssertFalse(AcademicQuickOpen.assistant.hasPrefix("/"))
        XCTAssertEqual(AcademicLink.destination(from: AcademicLink.url(AcademicQuickOpen.assistant)), AcademicQuickOpen.assistant)
    }
}
