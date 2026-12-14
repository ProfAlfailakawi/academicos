import SwiftUI

// MARK: - One screen (level B), the crown scrolls it
//
// The hero: the next moment (a student's deadline, or the students' deadline of an instructor's course) with its count, then
// the next three, then «افتح على الآيفون». Nothing redraws each second except the system's own count; on the dimmed Always-On
// display the count becomes a still word («5 ساعات»).

struct AcademicRootView: View {
    @ObservedObject private var receiver = WatchReceiver.shared
    @Environment(\.scenePhase) private var scenePhase
    private let text = AcademicWristText.current

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                DeadlinePage(snapshot: receiver.snapshot, now: context.date, text: text)
            }
        }
        .containerBackground(AcademicWristStyle.field, for: .navigation)
        .tint(AcademicWristStyle.brand)
        .watchKitTheme(AcademicWristStyle.theme)
        .watchLanguage(arabic: text.arabic)
        .onAppear { receiver.ask(); AcademicReminders.shared.watchWhileVisible() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { receiver.ask(); AcademicReminders.shared.watchWhileVisible() } else { AcademicReminders.shared.stopWatching() }
        }
        .onChange(of: receiver.snapshot) { _, _ in Task { await AcademicReminders.shared.runDue() } }
    }
}

private struct DeadlinePage: View {
    let snapshot: WatchSnapshot?
    let now: Date
    let text: AcademicWristText
    private let handoff = WatchHandoff.activityType(bundleID: "com.dralfailakawi.academicos")

    var body: some View {
        let face = AcademicWrist.face(snapshot, at: now)
        let zone = snapshot?.timeZone ?? .current
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let defense = AcademicWrist.defenseToday(snapshot, at: now) {
                    Label(text.defenseToday, systemImage: AcademicWristStyle.symbol(for: defense.kind))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AcademicWristStyle.brand2)
                }
                switch face {
                case .deadline(let d, let others), .teach(let d, let others):
                    HeroCard(moment: d, others: others, readAt: snapshot?.readAt ?? now, now: now, zone: zone, text: text)
                    let rest = AcademicWrist.nextThree(snapshot, at: now).dropFirst()
                    if !rest.isEmpty {
                        NextList(moments: Array(rest), now: now, zone: zone, text: text)
                    }
                    WatchOpenOnPhone(route: d.isTeach ? "courses" : "calendar", activityType: handoff, words: text.kit)
                case .state(let day):
                    if let lines = text.card(for: day, now: now, zone: zone) {
                        WatchKitStateCard(symbol: AcademicWristStyle.symbol(for: day), lines: lines)
                    }
                    if day != .signedOut {
                        WatchOpenOnPhone(route: "calendar", activityType: handoff, words: text.kit)
                    }
                }
                if let s = snapshot, s.status == .signedIn, AcademicWrist.isTrusted(s, at: now) {
                    WatchKitUpdatedLine(readAt: s.readAt, now: now, zone: s.timeZone, words: text.kit)
                }
                WatchKitQuietHoursLink(arabic: text.kit.arabic)
            }
            .padding(.horizontal, 2)
        }
        .navigationTitle(text.appName)
    }
}

/// The one hero: what the moment is, the count to it, when it falls, and its count (ready, or handed in).
private struct HeroCard: View {
    let moment: AcademicWristDeadline
    let others: Int
    let readAt: Date
    let now: Date
    let zone: TimeZone
    let text: AcademicWristText
    @Environment(\.isLuminanceReduced) private var dimmed
    @Environment(\.watchKitTheme) private var theme

    var body: some View {
        let tone = WatchDeadline.tone(deadline: moment.due, now: now)
        VStack(alignment: .leading, spacing: 4) {
            Label(text.title(moment.kind), systemImage: AcademicWristStyle.symbol(for: moment.kind))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.accent)
            if AcademicWrist.showsLiveCount(moment, at: now) {
                WatchDeadlineFace(deadline: moment.due, readAt: readAt, now: now, words: text.kit, zone: zone, reachedText: text.ended)
            } else {
                Text(WatchDeadline.coarse(moment.due.timeIntervalSince(now), words: text.kit))
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(theme.color(for: tone))
            }
            Text(text.due(moment, now: now, zone: zone))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let p = moment.progress {
                if moment.isTeach {
                    Text(text.submitted(p)).font(.footnote.weight(.semibold))
                    ProgressView(value: p.fraction).tint(theme.accent)
                } else {
                    Text(text.ready(p)).font(.footnote.weight(.semibold))
                    ProgressView(value: p.fraction).tint(p.isComplete ? theme.highlight : theme.accent)
                }
            } else if let line = text.count(moment) {
                Text(line).font(.footnote.weight(.semibold))
            }
            if !dimmed, let more = text.others(others) {
                Text(more).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.card) }
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(theme.accent.opacity(0.4), lineWidth: 1) }
    }
}

/// «المواعيد القادمة»: the next two after the hero (three in all). A kind word, when, and a count; never a title.
private struct NextList: View {
    let moments: [AcademicWristDeadline]
    let now: Date
    let zone: TimeZone
    let text: AcademicWristText
    @Environment(\.watchKitTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text.nextThree).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(Array(moments.enumerated()), id: \.offset) { _, d in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: AcademicWristStyle.symbol(for: d.kind)).font(.footnote).foregroundStyle(theme.accent).frame(width: 18)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(text.title(d.kind)).font(.footnote)
                        Text([text.due(d, now: now, zone: zone), text.countShort(d)].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
