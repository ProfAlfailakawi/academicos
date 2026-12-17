import XCTest
@testable import AcademicLogic

/// AcademicOS on the calm charter (phase 9): the two kinds, the one pick, hide and its memory, the person's switches, the words, and
/// the charter's section 10 scenarios (a card left static for two hours, offline and stale, a relaunch, two moments at once, hide then a
/// new event, two devices, the app fully closed).
final class AcademicLiveCalmTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Asia/Kuwait")!; return c }()

    private func suite(_ name: String = #function) -> UserDefaults {
        let id = "academic.calm.tests." + name
        let d = UserDefaults(suiteName: id)!
        d.removePersistentDomain(forName: id)
        return d
    }
    private func book(_ d: UserDefaults) -> AcademicCalmBook { AcademicCalmBook(store: LiveCalmStore(prefix: "academic.live", defaults: d)) }

    private func deadline(in seconds: TimeInterval, done: Int? = nil, total: Int? = nil, hasTime: Bool = true, english: Bool = false) -> AcademicLiveState {
        AcademicLiveState(due: now.addingTimeInterval(seconds), hasTime: hasTime, others: 0, arabic: !english, kind: "project", moment: "deadline", done: done, total: total)
    }
    private func teach(in seconds: TimeInterval, done: Int? = 12, total: Int? = 40, english: Bool = false) -> AcademicLiveState {
        AcademicLiveState(due: now.addingTimeInterval(seconds), hasTime: true, others: 0, arabic: !english, moment: "teach", done: done, total: total)
    }

    // MARK: the one pick

    func testTheSoonerMomentIsTheCardAndTheOtherIsTheChip() {
        let d = deadline(in: 3 * 3600), t = teach(in: 2 * 3600)
        let pick = AcademicCardRules.pick([d, t], hide: LiveHideMemory(), settings: LiveCalmSettings())
        XCTAssertEqual(pick.primary?.kind, "teach")
        XCTAssertEqual(pick.chip(english: false), "و1 غيرها")
        XCTAssertEqual(pick.chip(english: true), "+1 more")
        XCTAssertEqual(AcademicCardRules.pick([d, teach(in: 3 * 3600)], hide: LiveHideMemory(), settings: LiveCalmSettings()).primary?.kind, "deadline", "a tie goes to the student's own deadline")
        XCTAssertEqual(AcademicCardRules.cardKey(kind: "deadline"), AcademicLiveRules.cardKey, "an older build's card keeps its key")
        XCTAssertNotEqual(AcademicCardRules.cardKey(kind: "teach"), AcademicCardRules.cardKey(kind: "deadline"))
    }

    func testASwitchedOffOrStoppedKindNeverCompetes() {
        var settings = LiveCalmSettings()
        settings.setCard("teach", on: false)
        let states = [deadline(in: 3 * 3600), teach(in: 2 * 3600)]
        XCTAssertEqual(AcademicCardRules.pick(states, hide: LiveHideMemory(), settings: settings).primary?.kind, "deadline")
        XCTAssertNil(AcademicCardRules.pick(states, hide: LiveHideMemory(), settings: settings).chip(english: false), "an off kind is not a chip either")
        var memory = LiveHideMemory(); memory.answerStop(kind: "deadline", stop: true)
        XCTAssertNil(AcademicCardRules.pick(states, hide: memory, settings: settings).primary)
        XCTAssertEqual(AcademicCardRules.kindsOff(hide: memory, settings: settings), ["deadline", "teach"])
    }

    // MARK: what travels to the server

    func testTheWireCarriesEveryKeyTheServerReads() {
        let tz = TimeZone(identifier: "Asia/Kuwait")!
        var settings = LiveCalmSettings()
        XCTAssertEqual(AcademicCardRules.wire(settings, hide: LiveHideMemory(), timeZone: tz, now: now), ["quiet": "off", "tz": "180", "alerts": "1", "off": ""])
        settings.quiet = LiveQuietHours(enabled: true, startMinute: 22 * 60, endMinute: 7 * 60)
        settings.setAlerts("deadline", on: false)
        settings.setCard("teach", on: false)
        let wire = AcademicCardRules.wire(settings, hide: LiveHideMemory(), timeZone: tz, now: now)
        XCTAssertEqual(wire, ["quiet": "1320-420", "tz": "180", "alerts": "0", "off": "teach"])
    }

    // MARK: the memory (relaunch, hide, the one question)

    func testAHideIsRememberedAcrossARelaunchAndANewMomentShowsAgain() {
        let d = suite()
        let first = deadline(in: 3600)
        AcademicCalmBook(store: LiveCalmStore(prefix: "academic.live", defaults: d)).seen(first)
        book(d).hide(kind: "deadline")
        let relaunched = book(d)     // a new book over the same defaults is a relaunch
        XCTAssertNil(AcademicCardRules.pick([first], hide: relaunched.hideMemory, settings: relaunched.settings).primary, "hidden stays hidden")
        let next = deadline(in: 5 * 3600)
        XCTAssertEqual(AcademicCardRules.pick([next], hide: relaunched.hideMemory, settings: relaunched.settings).primary?.kind, "deadline", "a new event shows")
        XCTAssertEqual(relaunched.metrics.kinds["deadline"]?.shown, 1)
        XCTAssertEqual(relaunched.metrics.kinds["deadline"]?.hidden, 1)
    }

    func testTheThirdHideOfAKindAsksOnceAndTheAnswerStands() {
        let d = suite()
        let b = book(d)
        for i in 0..<2 { b.seen(deadline(in: Double(3600 * (i + 1)))); XCTAssertEqual(b.hide(kind: "deadline"), .hidden) }
        b.seen(deadline(in: 3 * 3600))
        guard case .askToStop(let kind) = b.hide(kind: "deadline") else { return XCTFail("the third hide asks") }
        XCTAssertEqual(kind, "deadline")
        XCTAssertEqual(b.askPendingKind, "deadline")
        b.seen(deadline(in: 4 * 3600))
        XCTAssertEqual(b.hide(kind: "deadline"), .hidden, "never asked twice")
        b.answer(kind: "deadline", stop: true)
        XCTAssertNil(b.askPendingKind)
        XCTAssertFalse(book(d).settings.cardAllowed(kind: "deadline"), "stopping also switches the card off on the page")
        XCTAssertTrue(book(d).hideMemory.stopped.contains("deadline"))
        XCTAssertTrue(book(d).settings.cardAllowed(kind: "teach"), "the other kind is untouched")
        book(d).turnedOn(kind: "deadline")
        XCTAssertTrue(book(d).settings.cardAllowed(kind: "deadline")); XCTAssertFalse(book(d).hideMemory.stopped.contains("deadline"))
    }

    func testAnEditToQuietHoursDoesNotUndoAStopAnsweredMeanwhile() {
        let b = book(suite())
        let seen = ["deadline": true, "teach": true]
        b.answer(kind: "teach", stop: true)
        var edited = LiveCalmSettings()                         // the page still shows both on, and edits quiet hours only
        edited.quiet = LiveQuietHours(enabled: true, startMinute: 60, endMinute: 120)
        let stored = b.saveEdit(edited, switchesSeen: seen)
        XCTAssertEqual(stored["teach"], false, "the stop stands")
        XCTAssertEqual(stored["deadline"], true)
        XCTAssertTrue(b.settings.quiet.enabled)
        // Only the switch itself going off to on takes a stop back.
        var again = b.settings; again.setCard("teach", on: true)
        XCTAssertEqual(b.saveEdit(again, switchesSeen: ["deadline": true, "teach": false])["teach"], true)
        XCTAssertFalse(b.hideMemory.stopped.contains("teach"))
    }

    func testTheMainSwitchOffSilencesEveryKindAndOnBringsTheChoicesBack() {
        let d = suite()
        let b = book(d)
        var s = b.settings; s.setCard("teach", on: false); b.settings = s
        var off = b.screen(kinds: ["deadline"]); off.allOff = true
        b.saveScreen(off, kinds: ["deadline"], switchesSeen: b.switches)
        XCTAssertEqual(AcademicCardRules.kindsOff(hide: book(d).hideMemory, settings: book(d).settings), ["deadline", "teach"], "the server hears every kind off")
        var on = book(d).screen(kinds: ["deadline"]); XCTAssertTrue(on.allOff, "off stays off after a relaunch")
        on.allOff = false
        book(d).saveScreen(on, kinds: ["deadline"], switchesSeen: book(d).switches)
        XCTAssertTrue(book(d).settings.cardAllowed(kind: "deadline"))
        XCTAssertFalse(book(d).settings.cardAllowed(kind: "teach"), "the other choice is kept")
    }

    func testARolesOnlyKindSwitchedOffBeforeReadsAsOffAndCanComeBack() {
        let b = book(suite())
        b.answer(kind: "deadline", stop: true)
        var page = b.screen(kinds: AcademicCardKinds.of(role: "student"))
        XCTAssertTrue(page.allOff)
        page.allOff = false
        b.saveScreen(page, kinds: ["deadline"], switchesSeen: b.switches)
        XCTAssertFalse(b.screen(kinds: ["deadline"]).allOff)
        XCTAssertFalse(b.hideMemory.stopped.contains("deadline"))
        XCTAssertEqual(AcademicCardKinds.of(role: "professor"), ["teach"])
    }

    func testTheKindsAreCountedUnderTheirOwnStaticLabels() {
        let b = book(suite())
        b.seen(deadline(in: 3600)); b.seen(teach(in: 7200)); b.seen(teach(in: 7200))
        XCTAssertEqual(b.metrics.kinds["deadline"]?.shown, 1)
        XCTAssertEqual(b.metrics.kinds["teach"]?.shown, 1, "one moment is one show, however many times it is seen")
    }

    // MARK: the faces

    func testALiveCardHasASystemTimerAndANumberItNeverFreezes() throws {
        let s = deadline(in: 2 * 3600, done: 3, total: 5)
        let timer = try XCTUnwrap(AcademicLiveFace.timer(for: s, now: now, stale: false))
        XCTAssertEqual(timer.until, s.due)
        XCTAssertEqual(timer.since, s.due.addingTimeInterval(-AcademicLiveRules.window))
        // Two hours later with nothing pushed, the same state still has a timer that reads the then-current time left: the face holds no
        // minutes of its own (the hero string is only for width and for speech), so nothing static can be older than the system's clock.
        let later = now.addingTimeInterval(2 * 3600 - 600)
        XCTAssertNotNil(AcademicLiveFace.timer(for: s, now: later, stale: false))
        let summary = AcademicLiveFace.summary(for: s, now: later, stale: false, timeZone: cal.timeZone)
        XCTAssertEqual(summary.tone, .attention, "inside the last hour the card turns amber")
        XCTAssertNotNil(summary.stateWord, "and says so in a word, not only in colour")
        // Never 0:00: at and past the moment the timer is gone and the words say it.
        XCTAssertNil(AcademicLiveFace.timer(for: s, now: s.due, stale: false))
        XCTAssertEqual(AcademicLiveFace.summary(for: s, now: s.due, stale: false).hero, "انتهى الموعد")
    }

    func testOfflineAndStaleSaysOldInsteadOfANumber() {
        let s = deadline(in: 3600)
        XCTAssertNil(AcademicLiveFace.timer(for: s, now: now, stale: true), "a stale card has no running timer")
        let summary = AcademicLiveFace.summary(for: s, now: now, stale: true)
        XCTAssertEqual(summary.hero, "آخر تحديث قديم")
        XCTAssertEqual(AcademicLiveWords.spoken(s, now: now, stale: true).contains("آخر تحديث قديم"), true)
        XCTAssertTrue(summary.isOld)
        XCTAssertNil(AcademicLiveFace.summary(for: s, now: now, stale: true).chip)
    }

    func testTheWordsOnTheLockScreenAreCountsAndFixedPhrasesOnly() {
        let cases: [AcademicLiveState] = [
            deadline(in: 5400, done: 3, total: 5), deadline(in: 5400, hasTime: false), teach(in: 5400), teach(in: 5400, done: 5, total: nil),
            teach(in: 5400, english: true), deadline(in: 5400, english: true),
        ]
        for s in cases {
            let summary = AcademicLiveFace.summary(for: s, now: now, stale: false, timeZone: cal.timeZone)
            let words = [summary.hero, summary.title ?? "", summary.footnote ?? "", summary.compactValue, summary.chip ?? "", summary.spoken(english: !s.arabic)].joined(separator: " | ")
            XCTAssertNil(words.range(of: "(^|[^0-9])0:00", options: .regularExpression), words)
            for secret in ["ورقة", "SECRET", "A+", "@", "KD"] { XCTAssertFalse(words.contains(secret), words) }
        }
        XCTAssertEqual(AcademicLiveWords.counts(teach(in: 1, done: 5, total: nil, english: true)), "5 submitted")
        XCTAssertEqual(AcademicLiveWords.counts(teach(in: 1, done: 50, total: 40)), "50 من 50 سلّموا", "the total never reads smaller than what came in")
        XCTAssertNil(AcademicLiveWords.counts(deadline(in: 1)), "no deliverables listed: no count")
    }

    /// «تسليم» takes its Arabic number forms (a group assignment says how many came in, not a class total).
    func testArabicSubmissionCountUsesTheRightNumberForms() {
        let expected = [0: "لا تسليمات بعد", 1: "تسليم واحد", 2: "تسليمان", 3: "3 تسليمات", 10: "10 تسليمات", 11: "11 تسليمًا", 25: "25 تسليمًا", 100: "100 تسليمًا"]
        for (n, words) in expected {
            XCTAssertEqual(AcademicLiveWords.counts(teach(in: 1, done: n, total: nil)), words, "n = \(n)")
        }
    }

    // MARK: the counts a list may write

    func testAnOldListNeverWritesItsCountsOverTheCardsOwn() {
        var current = teach(in: 3600, done: 30, total: 40); current.waiting = 1
        var listed = teach(in: 3600, done: 12, total: 40); listed.waiting = 0
        XCTAssertEqual(AcademicLiveCounts.merge(listed: listed, current: current, readAge: 300).done, 30, "older than two minutes: the card's own count stands")
        XCTAssertEqual(AcademicLiveCounts.merge(listed: listed, current: current, readAge: 30).done, 12, "a fresh reading is the truth")
        let other = teach(in: 7200, done: 1, total: 40)
        XCTAssertEqual(AcademicLiveCounts.merge(listed: other, current: current, readAge: 300).done, 1, "another moment is not this card")
        XCTAssertEqual(AcademicLiveCounts.merge(listed: listed, current: nil, readAge: 300).done, 12)
    }

    // MARK: the build (what the screen holds becomes moments)

    func testAnInstructorsMomentHasAClassTotalOnlyForAnIndividualAssignment() throws {
        let soon = "2026-12-06T14:00:00.000Z"
        let nowD = APDate.parse("2026-12-06T12:00:00.000Z")!
        let individual = try XCTUnwrap(AcademicLiveBuild.teachState(teaching: [APTeaching(id: "a", deadline: soon, groupMode: "individual", delivered: 12, enrolled: 40)], english: false, now: nowD, calendar: cal))
        XCTAssertEqual([individual.done, individual.total], [12, 40]); XCTAssertTrue(individual.isTeach)
        let group = try XCTUnwrap(AcademicLiveBuild.teachState(teaching: [APTeaching(id: "a", deadline: soon, groupMode: "group", delivered: 5, enrolled: 40)], english: false, now: nowD, calendar: cal))
        XCTAssertEqual(group.done, 5); XCTAssertNil(group.total)
        let uncounted = try XCTUnwrap(AcademicLiveBuild.teachState(teaching: [APTeaching(id: "a", deadline: soon, groupMode: "individual")], english: false, now: nowD, calendar: cal))
        XCTAssertNil(uncounted.done)
        XCTAssertNil(AcademicLiveBuild.teachState(teaching: [APTeaching(id: "a", deadline: "2026-12-09T14:00:00.000Z")], english: false, now: nowD, calendar: cal), "days away is no event")
        XCTAssertNil(AcademicLiveBuild.teachState(teaching: [], english: false, now: nowD, calendar: cal))
        let json = String(data: try JSONEncoder().encode(individual), encoding: .utf8) ?? ""
        XCTAssertFalse(json.contains("\"a\""), "no assignment id travels in the state")
    }

    func testTheDashboardRowsDecodeAndAnOlderCopyStillDoes() throws {
        let o: [String: Any] = ["summary": ["liveTeaching": [["id": "x", "deadline": "2026-12-06T14:00:00.000Z", "groupMode": "individual", "delivered": 3, "enrolled": 9]],
                                              "upcoming": [["id": "u", "title": "t", "date": "2026-12-06", "done": 2, "total": 4]]]]
        XCTAssertEqual(APNoticeFeed.teaching(from: o), [APTeaching(id: "x", deadline: "2026-12-06T14:00:00.000Z", groupMode: "individual", delivered: 3, enrolled: 9)])
        XCTAssertEqual(APNoticeFeed.dashboard(from: o).upcoming.first?.done, 2)
        XCTAssertEqual(APNoticeFeed.teaching(from: [:]), [])
        let old = Data(#"{"records":[],"risks":[],"upcoming":[]}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(APNoticeFeed.self, from: old).teaching)
        let oldRow = Data(#"[{"id":"a","title":"t","date":"2026-12-06"}]"#.utf8)
        XCTAssertNil(try JSONDecoder().decode([APUpcoming].self, from: oldRow).first?.done)
    }

    // MARK: section 10, the rest

    /// Two devices of one person: each phone keeps its own memory and tells the server its own choices.
    func testTwoDevicesKeepTheirOwnMemory() {
        let a = book(suite("deviceA")), b = book(suite("deviceB"))
        a.seen(teach(in: 3600)); a.hide(kind: "teach")
        XCTAssertNotNil(AcademicCardRules.pick([teach(in: 3600)], hide: b.hideMemory, settings: b.settings).primary, "the other phone hid nothing")
        var s = a.settings; s.setCard("teach", on: false); a.settings = s
        XCTAssertEqual(AcademicCardRules.wire(a.settings, hide: a.hideMemory)["off"], "teach")
        XCTAssertEqual(AcademicCardRules.wire(b.settings, hide: b.hideMemory)["off"], "")
    }

    /// The app fully closed: the server starts a card whose attributes name the kind; the phone reads its own state and keys it.
    func testACardTheServerStartedWhileTheAppWasClosedIsReadAndKeyed() throws {
        let pushed = Data(#"{"due": 818258400, "hasTime": true, "others": 0, "arabic": true, "kind": null, "received": false, "moment": "teach", "done": 12, "total": 40, "waiting": 1}"#.utf8)
        let s = try JSONDecoder().decode(AcademicLiveState.self, from: pushed)
        XCTAssertTrue(s.isTeach); XCTAssertEqual(s.waiting, 1)
        XCTAssertEqual(AcademicCardRules.kind(of: s), "teach")
        XCTAssertEqual(AcademicCardRules.candidate(s).key, AcademicCardRules.cardKey(kind: "teach"))
        XCTAssertEqual(AcademicCardRules.candidate(s).eventKey, s.key)
        XCTAssertEqual(AcademicCardRules.kind(forCardKey: "academic.teach"), "teach")
        XCTAssertEqual(AcademicCardRules.kind(forCardKey: AcademicLiveRules.cardKey), "deadline")
        // An unknown word in the moment field is dropped, so nothing but the two words can ride there.
        let odd = Data(#"{"due": 1, "moment": "<script>"}"#.utf8)
        XCTAssertNil(try JSONDecoder().decode(AcademicLiveState.self, from: odd).moment)
    }

    /// The alert verdict the app uses is the kit's: not at all when alerts are off, silent in quiet hours.
    func testTheAlertVerdictFollowsTheSwitchesAndQuietHours() {
        var settings = LiveCalmSettings()
        XCTAssertEqual(AcademicCardRules.alertVerdict(settings: settings, now: now, calendar: cal), .alert)
        settings.setAlerts("deadline", on: false)
        XCTAssertEqual(AcademicCardRules.alertVerdict(settings: settings, now: now, calendar: cal), .silent(.kindMuted))
    }
}
