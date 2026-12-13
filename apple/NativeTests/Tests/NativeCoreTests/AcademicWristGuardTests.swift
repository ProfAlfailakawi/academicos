import XCTest

/// AcademicOS's own privacy scan, on top of the kit's `WatchGuard` (which is shared and not edited here): across every shipped
/// Swift file of the watch app, its widgets, the shared wrist files and the iPhone's sender, no code or string may name a
/// person, a course or project or assignment by name, a question, a message, an email, an address or a phone number.
/// (Comments are stripped first: they may say what is never sent.)
final class AcademicWristGuardTests: XCTestCase {
    private let apple: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static let forbidden = #"(?i)studentname|coursename|projectname|assignmenttitle|\bemail\b|\baddress|phone ?number|\bmobile\b|question|\bmessages?\b|feedback|\bcomment|السؤال|الأسئلة|الرسالة|اسم الطالب|العنوان|الجوال|البريد|الملاحظات"#

    static func violations(in code: String) -> [String] {
        var out: [String] = []
        var search = code.startIndex..<code.endIndex
        while let r = code.range(of: forbidden, options: .regularExpression, range: search) {
            out.append(String(code[r])); search = r.upperBound..<code.endIndex
        }
        return out
    }

    private var roots: [URL] {
        [apple.appendingPathComponent("watch"), apple.appendingPathComponent("ios/App/App/AcademicWatchLink.swift")]
    }

    func testTheScannerCatchesWhatItIsFor() {
        XCTAssertFalse(Self.violations(in: "Text(row.studentName)").isEmpty)
        XCTAssertFalse(Self.violations(in: "let q = question.text").isEmpty)
        XCTAssertFalse(Self.violations(in: #"Text("السؤال")"#).isEmpty)
        XCTAssertTrue(Self.violations(in: WatchGuard.strippingComments("Text(kind) // never a question")).isEmpty)
    }

    func testNoNameQuestionMessageEmailAddressOrPhoneAnywhereOnTheWrist() throws {
        var found: [String] = []
        let files = try WatchGuard.swiftFiles(under: roots)
        XCTAssertGreaterThanOrEqual(files.count, 11)
        for f in files {
            let v = Self.violations(in: try WatchGuard.code(of: f))
            if !v.isEmpty { found.append("\(f.lastPathComponent): \(v)") }
        }
        XCTAssertEqual(found, [])
    }

    /// `NativeCoreTests/WatchGuard.swift` is a copy of the kit's file: they must not drift apart.
    func testTheGuardIsTheKitsOwnFile() throws {
        let kit = try Data(contentsOf: apple.appendingPathComponent("WatchKit/Tests/WatchKitTests/WatchGuard.swift"))
        let here = try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("WatchGuard.swift"))
        XCTAssertEqual(kit, here)
    }
}
