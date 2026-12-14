import Foundation

// MARK: - When the wrist taps (pure rules; the tap itself is the kit's `WatchKitHaptic.play`)
//
// A student's deadline gets two «تذكير» taps at most, and nothing else taps:
//   • a day before. For a date-only deadline (it falls at the end of its day) the tap is at 10:00 on the day before, inside
//     waking hours; for a stated time it is 24 hours before;
//   • an hour before, only for a deadline with a stated time, and only when the iPhone's Lock Screen card will not sound its own
//     one-hour alert (that alert reaches the watch by itself; tapping too would be twice for one moment).
// An instructor's moments never tap (their count is never an alert, as on the Lock Screen card). One event id each, so the same
// deadline read again never taps twice. A cue found late is consumed: the day-before tap is still worth it within 30 minutes,
// the hour tap within 5 (the Lock Screen alert's own band); later it is skipped, never played. Quiet hours are the kit's.

struct AcademicCue: Equatable {
    let id: String
    let at: Date
    let kind: WatchHapticKind
    /// How late it may still be played.
    let grace: TimeInterval
}

enum AcademicCues {
    static let dayGrace: TimeInterval = 30 * 60
    static let hourGrace: TimeInterval = 5 * 60
    /// The hour (on the reading's clock) of a date-only deadline's day-before tap.
    static let dateOnlyHour = 10

    static func cues(_ moments: [AcademicWristDeadline], facts: AcademicWristFacts, zone: TimeZone) -> [AcademicCue] {
        guard facts.role == .student else { return [] }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        var out: [AcademicCue] = []
        for d in moments where !d.isTeach {
            let key = "acd.\(Int(d.due.timeIntervalSince1970))"
            let dayBefore: Date
            if d.hasTime {
                dayBefore = d.due.addingTimeInterval(-24 * 3600)
            } else {
                let prior = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: d.due)) ?? d.due.addingTimeInterval(-24 * 3600)
                dayBefore = cal.date(byAdding: .hour, value: dateOnlyHour, to: prior) ?? prior
            }
            out.append(AcademicCue(id: key + ".day", at: dayBefore, kind: .reminder, grace: dayGrace))
            if d.hasTime, !facts.phoneAlertsHour {
                out.append(AcademicCue(id: key + ".hour", at: d.due.addingTimeInterval(-3600), kind: .reminder, grace: hourGrace))
            }
        }
        return out.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }

    /// `play`: the one current cue (the latest due one, if it is still within its grace). `consume`: every due cue, never to be
    /// played later. A cue for a moment that has already passed is consumed too.
    static func resume(_ cues: [AcademicCue], at now: Date, taken: Set<String>) -> (play: AcademicCue?, consume: [AcademicCue]) {
        let due = cues.filter { $0.at <= now && !taken.contains($0.id) }
        let current = due.last.flatMap { now.timeIntervalSince($0.at) <= $0.grace ? $0 : nil }
        return (current, due)
    }

    /// The next moment the watch should be woken for (a background refresh asks for it).
    static func nextWake(_ cues: [AcademicCue], after now: Date, taken: Set<String>) -> Date? {
        cues.filter { $0.at > now && !taken.contains($0.id) }.map(\.at).min()
    }
}

/// The one switch that waits on the owner (prompt §9, decision 6: each app's default quiet hours). Until he decides, the wrist
/// keeps the kit's standard window, 22:00 to 07:00 on the reading's own clock, the safest of the family's defaults.
enum AcademicWristFlags {
    static var quietHours: WatchQuietHours { .chosen() }
}
