import Foundation

// MARK: - Sample readings for the gallery and for review on a simulator (never real data, never sent anywhere)

enum AcademicWristSample {
    static func snapshot(_ name: String, at now: Date) -> WatchSnapshot? {
        let zone = TimeZone.current
        let student = AcademicWristFacts(role: .student, phoneAlertsHour: true)
        let teacher = AcademicWristFacts(role: .teacher)
        let deadlines = [
            AcademicWristDeadline(due: now.addingTimeInterval(5 * 3600 + 20 * 60), hasTime: true, kind: .assignment, done: 3, total: 5),
            AcademicWristDeadline(due: now.addingTimeInterval(2 * 24 * 3600), hasTime: false, kind: .project),
            AcademicWristDeadline(due: now.addingTimeInterval(4 * 24 * 3600 + 3600), hasTime: true, kind: .defense),
        ]
        let teaching = [
            AcademicWristDeadline(due: now.addingTimeInterval(3 * 3600), hasTime: true, kind: .teach, done: 12, total: 40),
            AcademicWristDeadline(due: now.addingTimeInterval(26 * 3600), hasTime: true, kind: .teach, done: 5),
        ]
        switch name {
        case "waiting": return nil
        case "signedout": return .signedOut(at: now, zone: zone)
        case "stale":
            let old = now.addingTimeInterval(-26 * 3600)
            return AcademicWristBuilder.snapshot(deadlines: deadlines, teaching: [], facts: student, readAt: old, now: old, zone: zone)
        case "empty":
            return AcademicWristBuilder.snapshot(deadlines: [], teaching: [], facts: student, readAt: now, now: now, zone: zone)
        case "teacher":
            return AcademicWristBuilder.snapshot(deadlines: [], teaching: teaching, facts: teacher, readAt: now, now: now, zone: zone)
        case "defense":
            let today = [AcademicWristDeadline(due: now.addingTimeInterval(3 * 3600), hasTime: true, kind: .defense)]
            return AcademicWristBuilder.snapshot(deadlines: today, teaching: [], facts: student, readAt: now, now: now, zone: zone)
        default:
            return AcademicWristBuilder.snapshot(deadlines: deadlines, teaching: [], facts: student, readAt: now, now: now, zone: zone)
        }
    }
}
