import SwiftUI

// MARK: - The faces (shared with the screenshot gallery; the widget file only places them)

enum AcademicFaceSize { case small, medium, large }

private struct AcademicHeader: View {
    let title: String
    let state: AcademicGlanceState
    let now: Date
    let ink: AcademicInk
    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(ink.sealText).lineLimit(1)
            Spacer(minLength: 4)
            if state.age != .fresh, let at = state.checkedAt {
                Image(systemName: "clock.arrow.circlepath").font(.caption2).foregroundStyle(ink.muted)
                Text(AcademicGlanceWords.stale(at, now: now, english: state.english)).font(.caption2).foregroundStyle(ink.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

/// Signed out, expired, or nothing ahead: one calm sentence, no numbers.
private struct AcademicQuiet: View {
    let title: String
    let line: String
    let symbol: String
    let ink: AcademicInk
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(ink.brand)
            Spacer(minLength: 0)
            Text(title).font(.system(.headline, design: .serif).weight(.bold)).foregroundStyle(ink.ink).lineLimit(2)
            Text(line).font(.caption).foregroundStyle(ink.muted).lineLimit(2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private func academicQuiet(_ state: AcademicGlanceState, ink: AcademicInk) -> AcademicQuiet {
    let en = state.english
    if state == .signedOut {
        return AcademicQuiet(title: AcademicGlanceWords.say("دفترك ينتظرك", "Your plan is waiting", en),
                             line: AcademicGlanceWords.say("افتح أكاديمك وسجّل الدخول", "Open AcademicOS and sign in", en), symbol: "book.closed", ink: ink)
    }
    return AcademicQuiet(title: AcademicGlanceWords.say("لم تُحدَّث منذ مدة", "Not updated for a while", en),
                         line: AcademicGlanceWords.say("افتح أكاديمك لقراءة جديدة", "Open AcademicOS to read again", en), symbol: "clock.badge.questionmark", ink: ink)
}

private struct AcademicCounts: View {
    let b: AcademicBriefing
    let state: AcademicGlanceState
    let now: Date
    let ink: AcademicInk
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AcademicHeader(title: AcademicGlanceWords.say("أكاديمك", "AcademicOS", state.english), state: state, now: now, ink: ink)
            Spacer(minLength: 0)
            Text(b.headline).font(.system(.headline, design: .serif).weight(.bold)).foregroundStyle(ink.ink).lineLimit(3)
            if !b.detail.isEmpty { Text(b.detail).font(.caption).foregroundStyle(ink.muted).lineLimit(2) }
        }
        .opacity(state.age == .old ? 0.7 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// «ما أقرب موعد؟»
struct AcademicNowFace: View {
    let state: AcademicGlanceState
    let now: Date
    let size: AcademicFaceSize
    let ink: AcademicInk
    var actions: AnyView? = nil

    var body: some View {
        switch state {
        case .briefing(let b, let age) where age != .expired:
            AcademicCounts(b: b, state: state, now: now, ink: ink)
        case .reading(let g, let age, _) where age != .expired:
            content(g, old: age == .old)
        default:
            academicQuiet(state, ink: ink)
        }
    }

    @ViewBuilder private func content(_ g: AcademicGlance, old: Bool) -> some View {
        let ahead = g.upcoming(after: now)
        let en = g.english
        if let m = ahead.first {
            let days = AcademicGlanceWords.days(to: m.station.date, from: now)
            VStack(alignment: .leading, spacing: 8) {
                AcademicHeader(title: AcademicGlanceWords.say("أقرب موعد", "Next deadline", en), state: state, now: now, ink: ink)
                HStack(spacing: 12) {
                    words(m, others: ahead.count - 1, en: en, old: old)
                    if size != .small { AcademicSeal(days: days, unit: AcademicGlanceWords.unit(days, english: en), ink: ink).frame(width: 82, height: 82) }
                }
                .opacity(old ? 0.7 : 1)
                if size == .small {
                    AcademicSeal(days: days, unit: AcademicGlanceWords.unit(days, english: en), ink: ink).opacity(old ? 0.7 : 1)
                } else if let actions { actions }
            }
        } else {
            AcademicQuiet(title: AcademicGlanceWords.nothing(g),
                          line: old ? AcademicGlanceWords.stale(state.checkedAt ?? now, now: now, english: en)
                                    : AcademicGlanceWords.say("صفحة هادئة", "A quiet page", en), symbol: "checkmark.seal", ink: ink)
        }
    }

    private func words(_ m: AcademicNextMoment, others: Int, en: Bool, old: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(AcademicGlanceWords.kind(m, english: en)).font(.system(size == .small ? .subheadline : .title3, design: .serif).weight(.bold))
                .foregroundStyle(ink.ink).lineLimit(size == .small ? 1 : 2).minimumScaleFactor(0.7)
            // The system's own timer in the last day of a stated time; an old reading never counts down.
            if !old, m.station.time, m.station.date.timeIntervalSince(now) < 24 * 3600, size != .small {
                Text(m.station.date, style: .timer).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(ink.sealText)
            }
            Text(verbatim: size == .small ? AcademicGlanceWords.date(m.station)
                 : AcademicGlanceWords.when(m.station.date, now: now, english: en) + " · " + AcademicGlanceWords.date(m.station))
                .font(.caption).foregroundStyle(ink.muted).lineLimit(1).minimumScaleFactor(0.7)
            if size != .small, others > 0 {
                Text(verbatim: en ? "+\(others) more ahead" : "وبعده \(others)").font(.caption2).foregroundStyle(ink.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// «أين وصل مشروعي؟»
struct AcademicPathFace: View {
    let state: AcademicGlanceState
    let now: Date
    let size: AcademicFaceSize
    let ink: AcademicInk
    var chosen: String? = nil
    var actions: AnyView? = nil

    var body: some View {
        switch state {
        case .briefing(let b, let age) where age != .expired:
            VStack(spacing: 8) { AcademicCounts(b: b, state: state, now: now, ink: ink); if let actions { actions } }
        case .reading(let g, let age, _) where age != .expired:
            content(g, old: age == .old)
        default:
            VStack(spacing: 8) { academicQuiet(state, ink: ink); if let actions, size != .small { actions } }
        }
    }

    private struct Row: Identifiable { let id: String; let project: AcademicGlanceProject }

    private func rows(_ g: AcademicGlance) -> [Row] {
        if g.teacher {
            return g.teach.isEmpty ? [] : [Row(id: "teach", project: AcademicGlanceProject(id: "teach", received: false, stations: g.teach))]
        }
        guard let first = g.project(chosen, now: now).project else { return [] }
        let others = g.projects.filter { $0.id != first.id }
        return ([first] + (size == .large ? Array(others.prefix(2)) : [])).map { Row(id: $0.id, project: $0) }
    }

    @ViewBuilder private func content(_ g: AcademicGlance, old: Bool) -> some View {
        let en = g.english
        let list = rows(g)
        if list.isEmpty {
            VStack(spacing: 8) {
                AcademicQuiet(title: g.teacher ? AcademicGlanceWords.nothing(g) : AcademicGlanceWords.say("لا مشروع على الطاولة", "No project on the desk", en),
                              line: AcademicGlanceWords.say("يظهر مساره حين يكون له موعد", "Its path appears once it has a date", en), symbol: "point.topleft.down.to.point.bottomright.curvepath", ink: ink)
                if let actions, size != .small { actions }
            }
        } else {
            VStack(alignment: .leading, spacing: size == .large ? 12 : 4) {
                AcademicHeader(title: g.teacher ? AcademicGlanceWords.say("مواعيد طلابك", "Student deadlines", en)
                                                : AcademicGlanceWords.say("مسار المشروع", "Project path", en), state: state, now: now, ink: ink)
                if !g.teacher, g.project(chosen, now: now).missing {
                    Text(AcademicGlanceWords.say("المشروع المختار لم يعد هنا", "The chosen project is gone", en)).font(.caption2).foregroundStyle(ink.sealText).lineLimit(1)
                }
                ForEach(list) { row in
                    block(row.project, index: g.projects.firstIndex { $0.id == row.project.id }, en: en).opacity(old ? 0.7 : 1)
                }
                Spacer(minLength: 0)
                if let actions { actions }
            }
        }
    }

    private func block(_ p: AcademicGlanceProject, index: Int?, en: Bool) -> some View {
        let next = p.received ? nil : p.stations.first { $0.date > now }
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                if let index { Text(AcademicGlanceWords.choice(p, index: index, english: en)).font(.caption.weight(.semibold)).foregroundStyle(ink.ink) }
                Spacer(minLength: 0)
                if let next { Text(AcademicGlanceWords.when(next.date, now: now, english: en)).font(.caption.weight(.bold)).foregroundStyle(ink.sealText) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            AcademicTrack(stations: p.stations, received: p.received, now: now, ink: ink, rightToLeft: !en)
                .frame(height: 30)
                .accessibilityElement().accessibilityLabel(Text(verbatim: AcademicGlanceWords.path(p, now: now, english: en)))
            Text(AcademicGlanceWords.path(p, now: now, english: en)).font(.caption2).foregroundStyle(ink.muted).lineLimit(1)
        }
    }
}

// MARK: - The Lock Screen: a number, a kind and a date. Never a name.

struct AcademicCircularFace: View {
    let state: AcademicGlanceState
    let now: Date
    var body: some View {
        if let g = state.shown, state.age == .fresh, let m = g.upcoming(after: now).first {
            let days = AcademicGlanceWords.days(to: m.station.date, from: now)
            VStack(spacing: -1) {
                Text(verbatim: days == 0 ? "!" : String(days)).font(.system(.title2, design: .serif).weight(.bold)).monospacedDigit()
                Text(AcademicGlanceWords.unit(days, english: g.english)).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: AcademicGlanceWords.kind(m, english: g.english) + " " + AcademicGlanceWords.when(m.station.date, now: now, english: g.english)))
        } else {
            Image(systemName: state.shown != nil && state.age == .fresh ? "checkmark.seal" : "clock.badge.questionmark").font(.title3)
                .accessibilityLabel(Text(verbatim: AcademicGlanceLine.words(state, now: now)))
        }
    }
}

enum AcademicGlanceLine {
    static func words(_ state: AcademicGlanceState, now: Date) -> String {
        let en = state.english
        switch state.age {
        case .old: return AcademicGlanceWords.say("قراءة قديمة", "Old reading", en)
        case .expired: return AcademicGlanceWords.say("افتح أكاديمك", "Open AcademicOS", en)
        case .fresh: break
        }
        switch state {
        case .signedOut: return AcademicGlanceWords.say("افتح أكاديمك", "Open AcademicOS", en)
        case .briefing(let b, _): return b.headline
        case .reading(let g, _, _):
            guard let m = g.upcoming(after: now).first else { return AcademicGlanceWords.nothing(g) }
            return AcademicGlanceWords.kind(m, english: en) + " · " + AcademicGlanceWords.when(m.station.date, now: now, english: en)
        }
    }
}

struct AcademicRectangularFace: View {
    let state: AcademicGlanceState
    let now: Date
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let g = state.shown, state.age == .fresh, let m = g.upcoming(after: now).first {
                Text(AcademicGlanceWords.kind(m, english: g.english)).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                Text(verbatim: AcademicGlanceWords.when(m.station.date, now: now, english: g.english) + " · " + AcademicGlanceWords.date(m.station)).font(.caption).lineLimit(1)
            } else {
                Text(AcademicGlanceLine.words(state, now: now)).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
