import Foundation

// MARK: - The widgets' reading from the lists the open app has just loaded
//
// The same rules as the server's (src/server/academic-widget.ts). Titles, courses and names stay behind.

enum AcademicGlanceBuild {
    static let day: TimeInterval = 86_400

    static func role(_ role: String?) -> String? {
        APRole.isStudent(role) ? "student" : APRole.isTeacherHome(role) ? "teacher" : nil
    }

    static func student(projects: [APProject], upcoming: [APUpcoming], handedIn ids: [String] = [], now: Date, calendar: Calendar = .current) -> [AcademicGlanceProject] {
        // The dashboard's own list: `upcoming` drops a project once its date has passed.
        let handedIn = Set(upcoming.filter(\.received).compactMap(\.projectId)).union(ids)
        func station(_ raw: String, final: Bool) -> AcademicStation? {
            AcademicLiveBuild.moment(raw, calendar: calendar).map { AcademicStation(at: Int($0.due.timeIntervalSince1970), time: $0.hasTime, final: final) }
        }
        let rows = projects.compactMap { p -> AcademicGlanceProject? in
            let done = handedIn.contains(p.id)
            guard !p.id.isEmpty, !(p.status == "completed" && !done) else { return nil }
            var stations = p.milestones.prefix(20).compactMap { station($0.date, final: false) }
            if let final = p.finalDeadline.flatMap({ station($0, final: true) }) { stations.append(final) }
            stations.sort { ($0.at, $0.final ? 1 : 0) < ($1.at, $1.final ? 1 : 0) }
            guard let last = stations.last, last.date >= now.addingTimeInterval(-30 * day) else { return nil }
            return AcademicGlanceProject(id: p.id, kind: AcademicLiveKind.known(p.submissionType), received: done, stations: Array(stations.suffix(12)))
        }
        return Array(rows.sorted { ($0.stations.last!.at, $0.id) < ($1.stations.last!.at, $1.id) }.prefix(8))
    }

    static func teacher(_ teaching: [APTeaching], now: Date, calendar: Calendar = .current) -> [AcademicStation] {
        Array(teaching.compactMap { t -> AcademicStation? in
            guard let m = AcademicLiveBuild.moment(t.deadline, calendar: calendar) else { return nil }
            let left = m.due.timeIntervalSince(now)
            guard left >= -3600, left <= 7 * day else { return nil }
            return AcademicStation(at: Int(m.due.timeIntervalSince1970), time: m.hasTime, final: true)
        }.sorted { $0.at < $1.at }.prefix(6))
    }
}
