#if canImport(SwiftUI)
import SwiftUI
import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import AcademicLogic

/// Pictures of every widget state. Written only when GLANCE_GALLERY_DIR names a folder; never committed.
final class AcademicGlanceGalleryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func station(_ days: Double, time: Bool = false, final: Bool = false) -> AcademicStation {
        AcademicStation(at: Int(now.timeIntervalSince1970 + days * 86_400), time: time, final: final)
    }

    private func states(_ english: Bool) -> [(String, AcademicGlanceState)] {
        let normal = AcademicGlance(english: english, role: "student", projects: [
            AcademicGlanceProject(id: "a", kind: "project", received: false, stations: [station(-9), station(-2), station(3), station(12), station(20, final: true)])], teach: [])
        var busy = normal
        busy.projects = [AcademicGlanceProject(id: "b", kind: "defense", received: false, stations: (0..<12).map { station(Double($0 - 3) + 0.4, time: true, final: $0 == 11) }),
                         AcademicGlanceProject(id: "c", kind: "assignment", received: true, stations: [station(1, final: true)])] + normal.projects
        var empty = normal; empty.projects = []
        let teacher = AcademicGlance(english: english, role: "teacher", projects: [], teach: [station(0.3, time: true, final: true), station(2, final: true), station(6, final: true)])
        func at(_ g: AcademicGlance, _ age: GlanceAge) -> AcademicGlanceState {
            .reading(g, age: age, checkedAt: now.addingTimeInterval(age == .fresh ? 0 : -20 * 3600))
        }
        let briefing = AcademicBriefing(account: "x", role: "admin", updatedAt: now, headline: english ? "2 items need your attention" : "عنصران يحتاجان انتباهك",
                                        detail: english ? "Next deadline in 3 days" : "أقرب موعد بعد 3 أيام", primary: 2, primaryLabel: "", secondary: 0, secondaryLabel: "",
                                        destination: "", arabic: !english)
        return [("normal", at(normal, .fresh)), ("busy", at(busy, .fresh)), ("empty", at(empty, .fresh)), ("teacher", at(teacher, .fresh)),
                ("old", at(normal, .old)), ("expired", at(normal, .expired)), ("briefing", .briefing(briefing, age: .fresh)), ("signed-out", .signedOut)]
    }

    @MainActor func testGallery() throws {
        guard let dir = ProcessInfo.processInfo.environment["GLANCE_GALLERY_DIR"] else { return }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let sizes: [(AcademicFaceSize, String, CGSize)] = [(.small, "small", CGSize(width: 158, height: 158)), (.medium, "medium", CGSize(width: 338, height: 158)), (.large, "large", CGSize(width: 338, height: 354))]
        for english in [false, true] {
            for light in [true, false] {
                let ink = AcademicInk(light: light, plain: false)
                for (id, state) in states(english) {
                    for (size, sizeName, box) in sizes {
                        let buttons = AnyView(HStack { ForEach(["bell.badge", "calendar"], id: \.self) { Label($0 == "calendar" ? (english ? "Deadlines" : "المواعيد") : (english ? "Needs me" : "ما يحتاجني"), systemImage: $0).font(.caption.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 4).background(Capsule().strokeBorder(ink.line)) } }.foregroundStyle(ink.brand))
                        var faces: [(String, AnyView)] = []
                        if size != .large { faces.append(("now", AnyView(AcademicNowFace(state: state, now: now, size: size, ink: ink, actions: size == .small ? nil : buttons)))) }
                        if size != .small { faces.append(("path", AnyView(AcademicPathFace(state: state, now: now, size: size, ink: ink, actions: size == .large ? buttons : nil)))) }
                        for (name, face) in faces {
                            try write(face.padding(14).frame(width: box.width, height: box.height)
                                .background(AcademicPaper(ink: ink, rightToLeft: !english)).clipShape(RoundedRectangle(cornerRadius: 22))
                                .environment(\.layoutDirection, english ? .leftToRight : .rightToLeft)
                                .environment(\.colorScheme, light ? .light : .dark), "\(dir)/\(name)-\(sizeName)-\(id)-\(english ? "en" : "ar")-\(light ? "light" : "dark").png")
                        }
                    }
                }
            }
        }
    }

    @MainActor private func write(_ view: some View, _ path: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.cgImage)
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }
}
#endif
