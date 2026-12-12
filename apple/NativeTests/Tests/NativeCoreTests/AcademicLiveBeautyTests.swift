import XCTest
@testable import AcademicLogic

/// Phase 10 wiring (charter 4.4 and 4.6): the one celebration AcademicOS has («تم التسليم»), the seasons it passes, and the guards that
/// keep it that way. The kit's own rules are tested in the kit; these tests pin what AcademicOS asks of it.
final class AcademicLiveBeautyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func store() -> LiveCalmStore {
        let suite = "academic.beauty.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return LiveCalmStore(prefix: "t", defaults: defaults)
    }

    private func handedIn(at: Date?, due: Date? = nil, teach: Bool = false) -> AcademicLiveState {
        AcademicLiveState(due: due ?? now.addingTimeInterval(7200), hasTime: true, others: 0, arabic: true, kind: "project", received: true,
                          moment: teach ? "teach" : "deadline", receivedAt: at)
    }

    // MARK: what celebrates

    func testOnlyAStudentsOwnHandInWithARealServerTimeAsksToCelebrate() throws {
        let at = now.addingTimeInterval(-10)
        let r = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: at), stale: false, slot: "lock"))
        XCTAssertEqual(r.ending, .handedIn)
        XCTAssertEqual(r.finalAt, at, "the server's own time, never the render time")
        XCTAssertEqual(r.slot, "lock")
        XCTAssertFalse(r.isOld)
        XCTAssertTrue(r.eventKey.hasPrefix("academic.handed-in."))
        XCTAssertTrue(r.eventKey.hasSuffix("." + String(Int(at.timeIntervalSince1970))))
        XCTAssertLessThan(r.eventKey.count, 100)
        // No time: no request (the phone's own reading of «received» has none).
        XCTAssertNil(AcademicLiveBeauty.celebration(for: handedIn(at: nil), stale: false, slot: "lock"))
        // Not received: a time cannot make it so (the initializer drops it).
        let live = AcademicLiveState(due: now.addingTimeInterval(3600), hasTime: true, others: 0, arabic: true, receivedAt: at)
        XCTAssertNil(live.receivedAt)
        XCTAssertNil(AcademicLiveBeauty.celebration(for: live, stale: false, slot: "lock"))
        // The instructor's card never celebrates.
        XCTAssertNil(AcademicLiveBeauty.celebration(for: handedIn(at: at, teach: true), stale: false, slot: "lock"))
        // The switch off: nothing.
        XCTAssertNil(AcademicLiveBeauty.celebration(for: handedIn(at: at), stale: false, slot: "lock", enabled: false))
        // Old data carries through so the kit refuses it.
        XCTAssertTrue(try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: at), stale: true, slot: "lock")).isOld)
    }

    func testAPassedDeadlineAMissedOneAndEveryOtherCardStayStill() {
        let at = now.addingTimeInterval(-5)
        let states: [AcademicLiveState] = [
            AcademicLiveState(due: now.addingTimeInterval(-60), hasTime: true, others: 0, arabic: true),                       // deadline passed
            AcademicLiveState(due: now.addingTimeInterval(600), hasTime: true, others: 1, arabic: false, kind: "defense"),   // a live countdown
            AcademicLiveState(due: now, hasTime: false, others: 0, arabic: true, moment: "teach", done: 12, total: 40),     // instructor
        ]
        for s in states { XCTAssertNil(AcademicLiveBeauty.celebration(for: s, stale: false, slot: "lock"), "\(s)") }
        // Only the hand-in ending exists in this app.
        XCTAssertEqual(handedIn(at: at).receivedAt, at)
    }

    func testOncePerHandInAndEachPresentationOnce() throws {
        let s = store()
        let at = now.addingTimeInterval(-10)
        let lock = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: at), stale: false, slot: "lock"))
        let expanded = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: at), stale: false, slot: "expanded"))
        XCTAssertTrue(LiveCelebrationGate.shouldPlay(lock, now: now, store: s))
        XCTAssertFalse(LiveCelebrationGate.shouldPlay(lock, now: now, store: s), "twice never")
        XCTAssertTrue(LiveCelebrationGate.shouldPlay(expanded, now: now, store: s), "the other presentation is not starved")
        XCTAssertFalse(LiveCelebrationGate.shouldPlay(expanded, now: now, store: s))
        // A hand-in of the same deadline again (returned, then submitted again) is a new event with a new time.
        let again = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: at.addingTimeInterval(1800)), stale: false, slot: "lock"))
        XCTAssertNotEqual(again.eventKey, lock.eventKey)
    }

    func testNeverOnOldNewsAndNeverOnStaleData() throws {
        let s = store()
        // Rendered a relaunch later: the server's time is 5 minutes old.
        let old = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: now.addingTimeInterval(-300)), stale: false, slot: "lock"))
        XCTAssertFalse(LiveCelebrationGate.shouldPlay(old, now: now, store: s))
        XCTAssertFalse(LiveCelebrationGate.hasPlayed(LiveCelebrationGate.gateKey(old), in: s), "a refused render does not spend the key")
        // Stale data (the system marked the card stale).
        let stale = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: now.addingTimeInterval(-5)), stale: true, slot: "lock"))
        XCTAssertFalse(LiveCelebrationGate.shouldPlay(stale, now: now, store: s))
        // A time from the future (bad clock or payload).
        let future = try XCTUnwrap(AcademicLiveBeauty.celebration(for: handedIn(at: now.addingTimeInterval(3600)), stale: false, slot: "lock"))
        XCTAssertFalse(LiveCelebrationGate.shouldPlay(future, now: now, store: s))
    }

    func testOnlyTheLockScreenAndTheExpandedIslandAreAskedForTheMoment() throws {
        let src = try Self.source("ios/App/Shared/AcademicLiveFaces.swift")
        XCTAssertTrue(src.contains("case .lockScreen, .alwaysOn: return \"lock\""))
        XCTAssertTrue(src.contains("case .expanded: return \"expanded\""))
        XCTAssertTrue(src.contains("default: return nil"), "small, compact, minimal and stand never celebrate")
    }

    // MARK: the wire

    func testTheStateReadsAnOptionalServerTimeAndSurvivesBadOnes() throws {
        let dec = JSONDecoder()
        let ok = try dec.decode(AcademicLiveState.self, from: Data(#"{"due": 818258400, "received": true, "receivedAt": 818258370}"#.utf8))
        XCTAssertEqual(ok.receivedAt, Date(timeIntervalSinceReferenceDate: 818258370))
        let old = try dec.decode(AcademicLiveState.self, from: Data(#"{"due": 818258400, "received": true}"#.utf8))
        XCTAssertNil(old.receivedAt, "an older server omits it")
        let bad = try dec.decode(AcademicLiveState.self, from: Data(#"{"due": 818258400, "received": true, "receivedAt": "soon"}"#.utf8))
        XCTAssertNil(bad.receivedAt); XCTAssertTrue(bad.received, "a bad optional field must not drop the card")
        let notReceived = try dec.decode(AcademicLiveState.self, from: Data(#"{"due": 818258400, "receivedAt": 818258370}"#.utf8))
        XCTAssertNil(notReceived.receivedAt, "only a received card may carry one")
        // Round trip.
        let back = try dec.decode(AcademicLiveState.self, from: try JSONEncoder().encode(ok))
        XCTAssertEqual(back, ok)
    }

    // MARK: seasons

    func testRamadanIsTheOnlySeasonAndOnlyWhenItIsRamadan() {
        let ramadan = academicGalleryRamadan
        let s = AcademicLiveState(due: ramadan.addingTimeInterval(3600), hasTime: true, others: 0, arabic: true)
        XCTAssertEqual(AcademicLiveFace.theme(for: s, dark: false, now: ramadan).season?.symbol, "moon.stars.fill")
        XCTAssertNil(AcademicLiveFace.theme(for: s, dark: false, now: now).season, "mid-January 2027 is not Ramadan")
        XCTAssertNil(AcademicLiveFace.theme(for: s, dark: false, now: ramadan, seasons: false).season, "the switch off")
        // The app's own accent, symbol and shape are untouched by a season.
        let plain = AcademicLiveFace.theme(for: s, dark: false, now: now), seasoned = AcademicLiveFace.theme(for: s, dark: false, now: ramadan)
        XCTAssertEqual(plain.accent, seasoned.accent); XCTAssertEqual(plain.symbol, seasoned.symbol); XCTAssertEqual(plain.progress, seasoned.progress)
        // No exam or competition dates exist in the live state, so none are injected: those seasons can never show.
        XCTAssertEqual(AcademicLiveBeauty.seasonWindows, LiveSeasonWindows())
        for day in stride(from: 0, to: 366, by: 3) {
            let d = now.addingTimeInterval(Double(day) * 86_400)
            let season = AcademicLiveFace.theme(for: s, dark: false, now: d).season?.symbol
            XCTAssertTrue(season == nil || season == "moon.stars.fill", "\(day): \(String(describing: season))")
        }
    }

    func testTheWordsOnTheCardAreTheSameWithAndWithoutASeasonOrACelebration() {
        let at = academicGalleryRamadan
        let s = handedIn(at: at.addingTimeInterval(-5), due: at.addingTimeInterval(7200))
        let a = AcademicLiveFace.summary(for: s, now: at, stale: false)
        let b = AcademicLiveFace.summary(for: s, now: now, stale: false)
        XCTAssertEqual(a.hero, b.hero); XCTAssertEqual(a.hero, "تم الاستلام")
        XCTAssertEqual(AcademicLiveWords.spoken(s, now: at), "تم الاستلام")
        XCTAssertEqual(LiveCelebrationEnding.handedIn.word(english: false), "تم التسليم")
    }

    // MARK: guards that scan whole shipped directories

    /// The card must stay silent and visual: no audio or speech API anywhere the app, the widget extension or the kit ships.
    func testNoSoundOrSpeechAPIInAnyShippedLiveActivityCode() throws {
        let roots = ["ios/App/AcademicWidgets", "ios/App/Shared", "ios/App/App/Screens", "LiveActivityKit/Sources"]
        var scanned = 0
        for root in roots {
            for file in try Self.swiftFiles(under: root) {
                scanned += 1
                let text = try String(contentsOf: file, encoding: .utf8)
                for banned in ["AVSpeech", "AudioToolbox", "AudioServicesPlay", "AVAudioPlayer", "SystemSoundID"] {
                    XCTAssertFalse(text.contains(banned), "\(file.lastPathComponent) uses \(banned)")
                }
            }
        }
        XCTAssertGreaterThan(scanned, 20, "the scan must really cover the directories")
    }

    /// No money and no grade on a card: the Live Activity files carry no price, currency or grade word. (Prices in AcademicOS are US dollars,
    /// and a Lock Screen card shows none.)
    func testNoPriceCurrencyOrGradeInTheCardFiles() throws {
        var scanned = 0
        for root in ["ios/App/AcademicWidgets", "ios/App/Shared"] {
            for file in try Self.swiftFiles(under: root) where file.lastPathComponent.hasPrefix("AcademicLive") {
                scanned += 1
                let text = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
                    .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
                for banned in ["KWD", "دينار", "د.ك", "price", "Price", "سعر", "grade:", "Grade(", "score", "نجح", "رسب"] {
                    XCTAssertFalse(text.contains(banned), "\(file.lastPathComponent) mentions \(banned)")
                }
            }
        }
        XCTAssertGreaterThanOrEqual(scanned, 4)
    }

    /// The celebration and season code never reach any image: no logo, icon or splash asset is named in the Live Activity files.
    func testNoImageAssetIsNamedInTheCardFiles() throws {
        for root in ["ios/App/AcademicWidgets", "ios/App/Shared"] {
            for file in try Self.swiftFiles(under: root) where file.lastPathComponent.hasPrefix("AcademicLive") {
                let text = try String(contentsOf: file, encoding: .utf8)
                XCTAssertFalse(text.contains("Image(\""), "\(file.lastPathComponent) draws a named image")
                XCTAssertFalse(text.contains("UIImage(named"), file.lastPathComponent)
                XCTAssertFalse(text.contains("AppIcon"), file.lastPathComponent)
            }
        }
    }

    /// Every region of the widget reads the render style (tinted and clear, best effort).
    func testEveryWidgetRegionReadsTheRenderStyle() throws {
        let src = try Self.source("ios/App/AcademicWidgets/AcademicLiveActivity.swift")
        XCTAssertEqual(src.components(separatedBy: "LiveRenderStyleReader {").count - 1, 5, "lock card, expanded, compact leading, compact trailing, minimal")
    }

    // MARK: every compiling target has the kit files the new views need (the reviews' lesson)

    func testEveryTargetThatCompilesThePatternViewsAlsoCompilesTheNewKitFiles() throws {
        let project = try Self.source("ios/App/App.xcodeproj/project.pbxproj")
        let phases = project.components(separatedBy: "/* Sources */ = {").dropFirst().map { $0.components(separatedBy: ");")[0] }
        let withPatternViews = phases.filter { $0.contains("LiveKitPatternViews.swift in Sources") }
        XCTAssertEqual(withPatternViews.count, 2, "the app and the widget extension")
        let needed = ["LiveKitSeasons.swift", "LiveKitCelebration.swift", "LiveKitCelebrationViews.swift", "LiveKitCalmState.swift", "LiveKitPatterns.swift"]
        for phase in withPatternViews { for f in needed { XCTAssertTrue(phase.contains("\(f) in Sources"), "a target compiles the pattern views without \(f)") } }
        // The Swift package the tests run is the same: the new files are linked next to the pattern views.
        for f in needed { XCTAssertTrue(FileManager.default.fileExists(atPath: Self.apple.appendingPathComponent("NativeTests/Sources/AcademicLogic/\(f)").path), f) }
    }

    // MARK: helpers

    private static let apple: URL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func source(_ path: String) throws -> String { try String(contentsOf: apple.appendingPathComponent(path), encoding: .utf8) }

    private static func swiftFiles(under path: String) throws -> [URL] {
        let root = apple.appendingPathComponent(path)
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { throw CocoaError(.fileNoSuchFile) }
        return e.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }
}
