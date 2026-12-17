import XCTest
@testable import AcademicLogic

private let glanceNow = Date(timeIntervalSince1970: 1_800_000_000)
private let glanceDay = 86_400

private func station(_ days: Double, time: Bool = false, final: Bool = false) -> AcademicStation {
    AcademicStation(at: Int(glanceNow.timeIntervalSince1970 + days * 86_400), time: time, final: final)
}

final class AcademicGlanceTests: XCTestCase {
    private func glance(english: Bool = false) -> AcademicGlance {
        AcademicGlance(english: english, role: "student", projects: [
            AcademicGlanceProject(id: "a", kind: "project", received: false, stations: [station(-3), station(9, final: true)]),
            AcademicGlanceProject(id: "b", kind: "assignment", received: false, stations: [station(2, final: true)]),
            AcademicGlanceProject(id: "c", received: true, stations: [station(1, final: true)]),
        ], teach: [])
    }

    func testNearestMomentSkipsWhatWasHandedIn() {
        XCTAssertEqual(glance().upcoming(after: glanceNow).first?.station, station(2, final: true))
        XCTAssertEqual(glance().project(nil, now: glanceNow).project?.id, "b")
    }

    func testAGoneChoiceFallsBackAndSaysSo() {
        XCTAssertEqual(glance().project("a", now: glanceNow).project?.id, "a")
        let gone = glance().project("zz", now: glanceNow)
        XCTAssertEqual(gone.project?.id, "b")
        XCTAssertTrue(gone.missing)
    }

    func testAgeAndSignedOut() {
        XCTAssertEqual(AcademicGlanceState.of(saved: nil, briefing: nil, now: glanceNow), .signedOut)
        let saved = GlanceSaved(reading: glance(), hash: "", checkedAt: glanceNow)
        for (hours, age) in [(11.0, GlanceAge.fresh), (13, .old), (49, .expired)] {
            let state = AcademicGlanceState.of(saved: saved, briefing: nil, now: glanceNow.addingTimeInterval(hours * 3600))
            XCTAssertEqual(state.age, age)
            XCTAssertEqual(state.shown == nil, age == .expired)
        }
    }

    func testBuildFromTheAppsListsMatchesTheServerRules() throws {
        let projects = [
            APProject(id: "p1", title: "SECRET", course: "SECRET", status: "in_progress", finalDeadline: "2027-01-20", milestones: []),
            APProject(id: "p2", title: "SECRET", status: "completed", finalDeadline: "2027-01-20"),
        ]
        let rows = AcademicGlanceBuild.student(projects: projects, upcoming: [], now: glanceNow)
        XCTAssertEqual(rows.map(\.id), ["p1"])
        XCTAssertEqual(rows[0].stations.map(\.final), [true])
        let text = String(decoding: try JSONEncoder().encode(rows), as: UTF8.self)
        XCTAssertFalse(text.contains("SECRET"))
        let received = AcademicGlanceBuild.student(projects: projects, upcoming: [APUpcoming(id: "d", title: "", date: "2027-01-20", projectId: "p2", type: "deadline", received: true)], now: glanceNow)
        XCTAssertEqual(received.first { $0.id == "p2" }?.received, true)
    }

    func testReceivedComesFromTheDashboardListAfterTheDatePasses() {
        let done = [APProject(id: "p2", title: "", status: "completed", finalDeadline: "2027-01-10")]
        XCTAssertEqual(AcademicGlanceBuild.student(projects: done, upcoming: [], handedIn: ["p2"], now: glanceNow).first?.received, true)
        XCTAssertEqual(APNoticeFeed.handedIn(from: ["summary": ["handedIn": ["p2"]]]), ["p2"])
    }

    func testRolesAndChoiceNamesCarryNoTitle() {
        XCTAssertNil(AcademicGlanceBuild.role("superadmin"))
        XCTAssertEqual(AcademicGlanceBuild.role("professor"), "teacher")
        XCTAssertTrue(AcademicGlanceWords.choice(glance().projects[0], index: 0, english: true).hasPrefix("Project 1 · "))
    }

    func testTheTrackKeepsTheFinalStation() {
        let all = (0..<12).map { station(Double($0 - 4), final: $0 == 11) }
        let shown = AcademicTrack.window(all, now: glanceNow)
        XCTAssertEqual(shown.count, 5)
        XCTAssertTrue(shown.last!.final)
    }

    func testTheServersAnswerDecodes() throws {
        let json = #"{"english":false,"role":"student","projects":[{"id":"a","received":false,"stations":[{"at":1800000000,"time":false,"final":true}]}],"teach":[]}"#
        XCTAssertEqual(try JSONDecoder().decode(AcademicGlance.self, from: Data(json.utf8)).projects.count, 1)
    }
}
