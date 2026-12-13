import SwiftUI

// MARK: - AcademicOS's identity on the watch
//
// The page's own dark tokens (DESIGN.md, colors-dark): the brand periwinkle `brand` #a6b6f7 for a touch of colour on the black
// ground (the same value as `AcademicPalette.tint` on the iPhone widgets), `brand-2` #c6d0fb for what is happening now, and the
// indigo `AcademicPalette.accent` #23346b for the card fill. No new colours.

enum AcademicWristStyle {
    static let brand = Color(red: 166 / 255, green: 182 / 255, blue: 247 / 255)
    static let brand2 = Color(red: 198 / 255, green: 208 / 255, blue: 251 / 255)
    static let indigo = Color(red: 35 / 255, green: 52 / 255, blue: 107 / 255)
    static let deep = Color(red: 15 / 255, green: 18 / 255, blue: 32 / 255)

    static var field: LinearGradient {
        LinearGradient(colors: [indigo, deep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func symbol(for kind: AcademicWristDeadline.Kind) -> String {
        switch kind {
        case .teach: return "person.3"
        case .defense: return "person.wave.2"
        case .project: return "folder"
        case .assignment: return "doc.text"
        case .deadline: return "calendar.badge.clock"
        }
    }

    static func symbol(for day: WatchDay) -> String {
        switch day {
        case .waiting: return "iphone"
        case .signedOut: return "person.crop.circle.badge.exclamationmark"
        case .stale, .partial: return "clock.arrow.circlepath"
        case .weekend: return "sun.max"
        case .empty: return "calendar"
        case .finished: return "checkmark.circle"
        case .focus: return "calendar.badge.clock"
        }
    }

    static let theme = WatchKitTheme(accent: brand, highlight: brand2, card: indigo.opacity(0.85))
}

/// The widget kinds, shared by the app (which reloads them) and the widget extension (which draws them).
enum AcademicWristKinds {
    static let face = "AcademicWatchNext"
    static let stack = "AcademicWatchStack"
}
