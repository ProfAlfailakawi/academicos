#if canImport(SwiftUI)
import SwiftUI
import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import AcademicLogic

// AcademicOS's screenshot gallery (charter 4.7). The kit's catalog is not edited for one app: this file holds AcademicOS's own states
// and the same picture frame, and writes PNGs only when LIVE_GALLERY_DIR names a folder (never committed). Timers are frozen at
// `galleryNow`, so the pictures are the same on every run. See apple/LiveActivityKit/GALLERY.md and apple/LIVE_ACTIVITY.md.

let academicGalleryNow = Date(timeIntervalSince1970: 1_800_000_000)

/// A day inside Ramadan 1448 (8 Feb to 8 Mar 2027), for the season frames.
let academicGalleryRamadan = Date(timeIntervalSince1970: 1_803_000_000)   // 2027-02-18

struct AcademicGalleryEntry {
    var id: String
    var stale = false
    /// The card's clock; the default is `academicGalleryNow`. The Ramadan frames use a day inside Ramadan.
    var at: Date? = nil
    /// Draw the one frame at the top of the celebration's bounce (the moment itself is never drawn by the gallery's own clock).
    var peak = false
    var make: (Bool) -> AcademicLiveState
    var clock: Date { at ?? academicGalleryNow }
}

enum AcademicGalleryCatalog {
    private static let now = academicGalleryNow
    private static func due(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }
    private static func deadline(_ seconds: TimeInterval, kind: String? = "project", hasTime: Bool = true, others: Int = 0, waiting: Int = 0,
                                 done: Int? = nil, total: Int? = nil, received: Bool = false, english: Bool) -> AcademicLiveState {
        var s = AcademicLiveState(due: due(seconds), hasTime: hasTime, others: others, arabic: !english, kind: kind, received: received,
                                  moment: "deadline", done: done, total: total, waiting: waiting)
        s.waiting = waiting
        return s
    }
    /// A hand-in with a real server time 20 seconds before `at`.
    private static func handedIn(at: Date, english: Bool) -> AcademicLiveState {
        var s = AcademicLiveState(due: at.addingTimeInterval(2 * 3600), hasTime: true, others: 0, arabic: !english, kind: "project", received: true,
                                  moment: "deadline", receivedAt: at.addingTimeInterval(-20))
        s.waiting = 0
        return s
    }
    private static func teach(_ seconds: TimeInterval, done: Int?, total: Int?, others: Int = 0, waiting: Int = 0, english: Bool) -> AcademicLiveState {
        AcademicLiveState(due: due(seconds), hasTime: true, others: others, arabic: !english, moment: "teach", done: done, total: total, waiting: waiting)
    }

    static let entries: [AcademicGalleryEntry] = [
        AcademicGalleryEntry(id: "deadline-far") { en in deadline(6 * 3600 + 1500, kind: "assignment", done: 1, total: 4, english: en) },
        AcademicGalleryEntry(id: "deadline-near") { en in deadline(40 * 60, kind: "project", done: 3, total: 5, english: en) },
        AcademicGalleryEntry(id: "deadline-near-plus1") { en in deadline(40 * 60, kind: "defense", waiting: 1, english: en) },
        AcademicGalleryEntry(id: "deadline-date-only") { en in deadline(3 * 3600, kind: nil, hasTime: false, others: 2, english: en) },
        AcademicGalleryEntry(id: "deadline-over") { en in deadline(-120, english: en) },
        AcademicGalleryEntry(id: "deadline-stale", stale: true) { en in deadline(-900, english: en) },
        AcademicGalleryEntry(id: "deadline-received") { en in deadline(2 * 3600, received: true, english: en) },
        AcademicGalleryEntry(id: "deadline-handed-in") { en in handedIn(at: academicGalleryNow, english: en) },
        AcademicGalleryEntry(id: "deadline-handed-in-peak", peak: true) { en in handedIn(at: academicGalleryNow, english: en) },
        AcademicGalleryEntry(id: "season-ramadan-near", at: academicGalleryRamadan) { en in
            AcademicLiveState(due: academicGalleryRamadan.addingTimeInterval(40 * 60), hasTime: true, others: 0, arabic: !en, kind: "project", moment: "deadline", done: 3, total: 5) },
        AcademicGalleryEntry(id: "season-ramadan-handed-in", at: academicGalleryRamadan) { en in handedIn(at: academicGalleryRamadan, english: en) },
        AcademicGalleryEntry(id: "teach-individual") { en in teach(3 * 3600, done: 12, total: 40, english: en) },
        AcademicGalleryEntry(id: "teach-near-count-only") { en in teach(35 * 60, done: 5, total: nil, english: en) },
        AcademicGalleryEntry(id: "teach-near-plus1") { en in teach(35 * 60, done: 33, total: 40, waiting: 1, english: en) },
        AcademicGalleryEntry(id: "teach-no-count") { en in teach(5 * 3600, done: nil, total: nil, others: 1, english: en) },
        AcademicGalleryEntry(id: "teach-stale", stale: true) { en in teach(-600, done: 12, total: 40, english: en) },
    ]

    /// The bare card of one state on one surface. Lock Screen, expanded and Always-On carry the one action the widget carries.
    @MainActor
    static func card(_ entry: AcademicGalleryEntry, surface: LiveSurface, english: Bool) -> AnyView {
        let s = entry.make(english)
        let zone = TimeZone(identifier: "Asia/Kuwait")!
        let clock = entry.clock
        if [.lockScreen, .expanded, .alwaysOn].contains(surface) {
            let card = AcademicLiveCard(state: s, stale: entry.stale, surface: surface, now: clock, frozenAt: clock, timeZone: zone, celebrates: false) {
                if !s.received { AcademicHideLabel(arabic: s.arabic) }
            }
            return entry.peak ? AnyView(card.environment(\.liveCelebrationPhase, .peak)) : AnyView(card)
        }
        if surface == .compact {
            return AnyView(HStack(spacing: 0) {
                AcademicLiveCompactLeading(state: s, stale: entry.stale, now: clock)
                Spacer(minLength: 70)
                AcademicLiveCompactTrailing(state: s, stale: entry.stale, now: clock, frozenAt: clock)
            }.padding(.horizontal, 14))
        }
        if surface == .minimal { return AnyView(AcademicLiveMinimal(state: s, stale: entry.stale, now: clock)) }
        return AnyView(AcademicLiveCard(state: s, stale: entry.stale, surface: surface, now: clock, frozenAt: clock, timeZone: zone, celebrates: false))
    }
}

enum AcademicGalleryChrome {
    static let accessibilitySizes: [(name: String, size: DynamicTypeSize)] = [("ax1", .accessibility1), ("ax3", .accessibility3)]
    static let accessibilitySurfaces: [LiveSurface] = [.lockScreen, .expanded, .small, .stand]

    @MainActor
    static func framed(_ card: AnyView, surface: LiveSurface, english: Bool, scheme: ColorScheme, typeSize: DynamicTypeSize = .large) -> AnyView {
        let size = surface.designSize
        // A Live Activity banner may be up to 160 points tall (the system's cap); with the action the card uses that room.
        let height = [.lockScreen, .expanded, .alwaysOn].contains(surface) ? 160 : size.height
        let ground: Color = surface == .small ? Color(white: 0.09)
            : (surface.forcesDark ? .black : (surface == .lockScreen || surface == .stand ? AcademicLiveFace.ground(dark: scheme == .dark) : (scheme == .dark ? Color(white: 0.13) : Color(white: 0.95))))
        return AnyView(card.frame(width: size.width, height: height).background(ground)
            .liveCardLanguage(english: english)
            .environment(\.colorScheme, surface.forcesDark ? .dark : scheme)
            .environment(\.dynamicTypeSize, typeSize))
    }
}

enum AcademicGalleryRenderer {
    @MainActor
    static func png(_ view: some View, scale: CGFloat = 2) -> Data? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// `<state>/<surface>-<light|dark>-<ar|en>.png` (+ `-ax1|ax3`), and `index.html`. Returns the PNG count.
    @MainActor
    static func writeAll(to dir: URL) throws -> Int {
        let fm = FileManager.default
        var count = 0
        var html = "<!doctype html><meta charset=utf-8><title>AcademicOS Live Activity gallery</title><style>body{font:13px system-ui;margin:16px;background:#888}h2{margin:24px 0 4px}table{border-collapse:collapse}td,th{padding:4px;vertical-align:top}img{display:block;max-width:420px}</style><h1>AcademicOS Live Activity gallery</h1>"
        for entry in AcademicGalleryCatalog.entries {
            let folder = dir.appendingPathComponent(entry.id)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            html += "<h2>\(entry.id)</h2><table><tr><th>surface</th><th>light ar</th><th>light en</th><th>dark ar</th><th>dark en</th></tr>"
            for surface in LiveSurface.allCases {
                html += "<tr><th>\(surface.rawValue)</th>"
                for scheme in [ColorScheme.light, .dark] {
                    for english in [false, true] {
                        let name = "\(surface.rawValue)-\(scheme == .dark ? "dark" : "light")-\(english ? "en" : "ar").png"
                        let view = AcademicGalleryChrome.framed(AcademicGalleryCatalog.card(entry, surface: surface, english: english), surface: surface, english: english, scheme: scheme)
                        guard let data = png(view) else { throw CocoaError(.fileWriteUnknown) }
                        try data.write(to: folder.appendingPathComponent(name))
                        html += "<td><img src=\"\(entry.id)/\(name)\"></td>"
                        count += 1
                    }
                }
                html += "</tr>"
            }
            for (name, size) in AcademicGalleryChrome.accessibilitySizes {
                for surface in AcademicGalleryChrome.accessibilitySurfaces {
                    html += "<tr><th>\(surface.rawValue) \(name)</th>"
                    for english in [false, true] {
                        let file = "\(surface.rawValue)-light-\(english ? "en" : "ar")-\(name).png"
                        let view = AcademicGalleryChrome.framed(AcademicGalleryCatalog.card(entry, surface: surface, english: english), surface: surface, english: english, scheme: .light, typeSize: size)
                        guard let data = png(view) else { throw CocoaError(.fileWriteUnknown) }
                        try data.write(to: folder.appendingPathComponent(file))
                        html += "<td><img src=\"\(entry.id)/\(file)\"></td>"
                        count += 1
                    }
                    html += "</tr>"
                }
            }
            html += "</table>"
        }
        try html.write(to: dir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        return count
    }
}

final class AcademicLiveGalleryTests: XCTestCase {
    @MainActor
    func testWriteTheAcademicGallery() throws {
        guard let path = ProcessInfo.processInfo.environment["LIVE_GALLERY_DIR"], !path.isEmpty else {
            throw XCTSkip("Set LIVE_GALLERY_DIR to a scratch folder to write AcademicOS's gallery.")
        }
        let n = try AcademicGalleryRenderer.writeAll(to: URL(fileURLWithPath: path, isDirectory: true))
        let perEntry = LiveSurface.allCases.count * 4 + AcademicGalleryChrome.accessibilitySizes.count * AcademicGalleryChrome.accessibilitySurfaces.count * 2
        XCTAssertEqual(n, AcademicGalleryCatalog.entries.count * perEntry)
    }

    /// Every state renders on every surface in both languages; each picture is a real PNG that is not blank.
    @MainActor
    func testEveryAcademicStateRendersOnEverySurfaceInBothLanguages() throws {
        XCTAssertEqual(Set(AcademicGalleryCatalog.entries.map(\.id)).count, AcademicGalleryCatalog.entries.count)
        for entry in AcademicGalleryCatalog.entries {
            for surface in LiveSurface.allCases {
                var seen: [Bool: Data] = [:]
                for english in [false, true] {
                    let view = AcademicGalleryChrome.framed(AcademicGalleryCatalog.card(entry, surface: surface, english: english), surface: surface, english: english, scheme: .light)
                    let data = try XCTUnwrap(AcademicGalleryRenderer.png(view, scale: 1), "\(entry.id) \(surface) \(english)")
                    XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
                    XCTAssertGreaterThan(Self.distinctColours(data), 2, "blank: \(entry.id) \(surface) english=\(english)")
                    seen[english] = data
                }
                if surface == .lockScreen { XCTAssertNotEqual(seen[true], seen[false], "\(entry.id): Arabic and English look the same") }
            }
        }
    }

    /// The catalog covers both moments, and in no state does a clock read 0:00 or a title, name, grade or address appear.
    func testCatalogCoversBothKindsAndShowsNothingPrivate() {
        let moments = Set(AcademicGalleryCatalog.entries.map { $0.make(false).moment })
        XCTAssertEqual(moments, ["deadline", "teach"])
        for entry in AcademicGalleryCatalog.entries {
            for english in [false, true] {
                let state = entry.make(english)
                let summary = AcademicLiveFace.summary(for: state, now: entry.clock, stale: entry.stale, timeZone: TimeZone(identifier: "Asia/Kuwait")!)
                let words = [summary.hero, summary.title ?? "", summary.footnote ?? "", summary.compactValue, summary.chip ?? "", summary.spoken(english: english)].joined(separator: " | ")
                XCTAssertNil(words.range(of: "(^|[^0-9])0:00", options: .regularExpression), "\(entry.id): \(words)")
                for secret in ["A+", "درجة", "grade", "@", "KD"] { XCTAssertFalse(words.contains(secret), "\(entry.id): \(secret)") }
            }
        }
    }

    private static func distinctColours(_ png: Data) -> Int {
        guard let src = CGImageSourceCreateWithData(png as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil),
              let bytes = img.dataProvider?.data as Data? else { return 0 }
        var seen = Set<UInt32>()
        let step = max(4, (bytes.count / 4000) * 4)
        var i = 0
        while i + 3 < bytes.count {
            seen.insert(UInt32(bytes[i]) << 16 | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2]))
            i += step
            if seen.count > 8 { break }
        }
        return seen.count
    }
}
#endif
