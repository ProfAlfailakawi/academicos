import SwiftUI

// MARK: - «شاشة القفل»: the one place for the Lock Screen card
//
// One row per screen opens it: «المزيد» on the phone, the sidebar on iPad and iPhone Duo open. The page is the shared
// `LiveScreenPage`: the card's picture, one main switch, then only what the signed-in role can receive. It works without network:
// the choices are kept on the phone and reach the server when it can be reached.

/// Remembers the card switches as the page last saw them, so an edit to quiet hours cannot undo a «stop» answered meanwhile.
private final class CardSwitchMemory { var on: [String: Bool]; init(_ on: [String: Bool]) { self.on = on } }

struct AcademicCardsScreen: View {
    let english: Bool
    var body: some View { AcademicCardsPage(english: english) }
}

private struct AcademicCardsPage: View {
    @StateObject private var model: LiveControlCenterModel
    @State private var cardUp = false
    @Environment(\.scenePhase) private var phase
    private let english: Bool
    private let kinds: [String]

    init(english: Bool) {
        self.english = english
        let kinds = AcademicCardKinds.of(role: AcademicNative.shared.role)
        self.kinds = kinds
        let memory = CardSwitchMemory(AcademicCalm.book.switches)
        _model = StateObject(wrappedValue: LiveControlCenterModel(
            kinds: kinds.map { kind in
                LiveControlKind(kind: kind, title: AcademicCardWords.kindTitle(kind, english: english),
                                detail: AcademicCardWords.kindDetail(kind, english: english),
                                symbol: kind == AcademicCardKinds.teach ? "person.2.fill" : "hourglass",
                                hasAlert: AcademicCardKinds.withAlert.contains(kind))
            },
            settings: AcademicCalm.book.screen(kinds: kinds), english: english,
            onChange: { edited in
                MainActor.assumeIsolated {
                    guard edited != AcademicCalm.book.screen(kinds: kinds) else { return }
                    // The rules (a «stop» stands unless the card switch itself goes off to on) live in the tested book.
                    memory.on = AcademicCalm.book.saveScreen(edited, kinds: kinds, switchesSeen: memory.on)
                    AcademicLive.settingsChanged()
                }
            }))
    }

    var body: some View {
        LiveScreenPage(tint: AcademicLiveColors.indigo, summary: AcademicCardWords.summary(kinds: kinds, english: english),
                       privacy: AcademicCardWords.privacy(english: english), model: model,
                       // Quiet hours and the sound switch also silence this phone's ordinary notifications, for every role.
                       notificationSound: AcademicCardKinds.deadline,
                       hideToday: cardUp ? { Task { @MainActor in await AcademicLive.hide() } } : nil) { preview }
            .onAppear {
                model.settings = AcademicCalm.book.screen(kinds: kinds)
                cardUp = AcademicLive.running
            }
            // The last kind switched off is the main switch off: the page says so.
            .onChange(of: model.settings) { settings in
                let stored = AcademicCalm.book.screen(kinds: kinds)
                if settings != stored { model.settings = stored }
                // A card that was just switched off takes a moment to leave.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    cardUp = AcademicLive.running
                }
            }
            .onChange(of: phase) { _ in cardUp = AcademicLive.running }
    }

    /// The card itself (the widget draws this same view), with a made-up moment and counts.
    private var preview: some View {
        let now = Date()
        var state = AcademicLiveState(due: now.addingTimeInterval(3 * 3600 + 20 * 60), hasTime: true, others: 0, arabic: !english)
        if kinds == [AcademicCardKinds.teach] {
            state.moment = AcademicLiveMoment.teach
            state.done = 12
            state.total = 40
        } else {
            state.done = 3
            state.total = 5
        }
        return AcademicLiveCard(state: state, surface: .lockScreen, now: now, frozenAt: now)
            .background(AcademicLiveFace.ground(dark: true), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
