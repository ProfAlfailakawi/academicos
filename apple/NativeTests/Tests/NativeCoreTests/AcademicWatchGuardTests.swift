import XCTest

/// What must never reach AcademicOS's wrist, scanned over every shipped file of the watch app, its widgets, the shared kit and
/// the iPhone's sender (the scan is `WatchGuard`, one file shared with the kit's own tests).
final class AcademicWatchGuardTests: XCTestCase {
    private let apple: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private var roots: [URL] {
        [apple.appendingPathComponent("watch"), apple.appendingPathComponent("WatchKit/Sources"),
         apple.appendingPathComponent("ios/App/App/AcademicWatchLink.swift")]
    }

    func testTheShippedWatchFilesAreFound() throws {
        let names = try WatchGuard.swiftFiles(under: roots).map(\.lastPathComponent)
        for expected in ["AcademicWatchApp.swift", "AcademicWristViews.swift", "AcademicWatchWidgets.swift", "AcademicWrist.swift",
                         "AcademicWristFace.swift", "WatchKitSnapshot.swift", "AcademicWatchLink.swift"] {
            XCTAssertTrue(names.contains(expected), "\(expected) is scanned")
        }
    }

    func testNoMoneyGradesSpeechLoudEffectsOrNetworkAnywhere() throws {
        XCTAssertEqual(try WatchGuard.violations(under: roots), [])
    }

    func testOnlyTheKitsOneFunctionTapsTheWrist() throws {
        XCTAssertEqual(try WatchGuard.deviceCallSites(under: roots), ["WatchKitHapticPlayer.swift": 1])
    }

    /// The iPhone's sender keeps no title, id, name or token, and calls no endpoint of its own (it reuses the dashboard reading).
    func testTheIPhoneSendsNoTitleNoNameNoTokenAndCallsNothing() throws {
        let link = try WatchGuard.code(of: apple.appendingPathComponent("ios/App/App/AcademicWatchLink.swift"))
        for word in [".title", ".id,", "cookie", "password", "token", "/api/", "api.get", "name"] {
            XCTAssertFalse(link.lowercased().contains(word), "AcademicWatchLink never touches \(word)")
        }
        let reading = try WatchGuard.code(of: apple.appendingPathComponent("watch/Shared/AcademicWrist.swift"))
        XCTAssertTrue(reading.contains(#"title: """#), "every moment crosses with an empty title")
    }

    /// Only a live reading updates the watch; signing out empties it; the watch's handoff opens a screen, never a record.
    func testTheHooksAreInPlace() throws {
        let data = try WatchGuard.code(of: apple.appendingPathComponent("ios/App/App/Screens/AcademicData.swift"))
        XCTAssertTrue(data.contains("AcademicWatchLink.shared.readingChanged(upcoming: v.upcoming, teaching: v.teaching, live: v.isLiveReading(stale: stale))"))
        let companion = try WatchGuard.code(of: apple.appendingPathComponent("ios/App/App/Screens/AcademicCompanion.swift"))
        XCTAssertTrue(companion.contains("AcademicWatchLink.shared.signedOut()"))
        XCTAssertTrue(companion.contains("AcademicWatchLink.open(activity: activity)"))
        let app = try WatchGuard.code(of: apple.appendingPathComponent("ios/App/App/AppDelegate.swift"))
        let launch = try XCTUnwrap(app.range(of: "didFinishLaunchingWithOptions"))
        let activate = try XCTUnwrap(app.range(of: "AcademicWatchLink.shared.activate()"))
        XCTAssertTrue(launch.upperBound < activate.lowerBound)
        let plist = try String(contentsOf: apple.appendingPathComponent("ios/App/App/Info.plist"), encoding: .utf8)
        XCTAssertTrue(plist.contains("com.dralfailakawi.academicos.watch.open"))
    }

    /// The watch runs with its iPhone only, keeps its reading in its own keychain group, and declares no background mode.
    func testTheWatchPlistsAndEntitlements() throws {
        let app = try String(contentsOf: apple.appendingPathComponent("watch/App/Info.plist"), encoding: .utf8)
        XCTAssertTrue(app.contains("<string>com.dralfailakawi.academicos</string>"))
        XCTAssertTrue(app.contains("$(AppIdentifierPrefix)com.dralfailakawi.academicos.watch"))
        XCTAssertFalse(app.contains("WKBackgroundModes"))
        for path in ["watch/App/AcademicWatch.entitlements", "watch/Widgets/AcademicWatchWidgets.entitlements"] {
            let e = try String(contentsOf: apple.appendingPathComponent(path), encoding: .utf8)
            XCTAssertTrue(e.contains("$(AppIdentifierPrefix)com.dralfailakawi.academicos.watch"), path)
        }
        let widgets = try String(contentsOf: apple.appendingPathComponent("watch/Widgets/Info.plist"), encoding: .utf8)
        XCTAssertTrue(widgets.contains("com.apple.widgetkit-extension"))
    }
}
