import SwiftUI

// MARK: - «بطاقات شاشة القفل»: which card, which alert, quiet hours (the calm charter's one settings page)
//
// Mounted once per screen: a row in «المزيد» on the phone, a row in the sidebar on iPad and iPhone Duo open. It adds no search, help
// or bell, so it repeats no control the screen or the Duo rail has. The kit's model and strings drive it, but the page is
// AcademicOS's own: the kit's page also draws «إشعار عادي عند تعطيل البطاقة», a choice AcademicOS does not have (the ordinary
// notification is Account > notifications), so that section is not drawn here. The kit is not edited. The page works without
// network: the choices are kept on the phone and reach the server when it can be reached.

/// Remembers the card switches as the page last saw them, so an edit to quiet hours cannot undo a «stop» answered meanwhile.
private final class CardSwitchMemory { var on: [String: Bool]; init(_ on: [String: Bool]) { self.on = on } }

struct AcademicCardsScreen: View {
    let english: Bool
    var body: some View { AcademicCardsPage(english: english) }
}

private struct AcademicCardsPage: View {
    @StateObject private var model: LiveControlCenterModel
    private let english: Bool

    init(english: Bool) {
        self.english = english
        let memory = CardSwitchMemory(Dictionary(uniqueKeysWithValues: AcademicCardKinds.all.map { ($0, AcademicCalm.settings.cardAllowed(kind: $0)) }))
        var strings: LiveControlStrings = english ? .english : .arabic
        strings.title = AcademicCardWords.settingsRowTitle(english: english)
        strings.alertsFooter = AcademicCardWords.alertsFooter(english: english)
        strings.quietFooter = AcademicCardWords.quietFooter(english: english)
        let kinds = [AcademicCardKinds.deadline, AcademicCardKinds.teach].map { kind in
            LiveControlKind(kind: kind, title: AcademicCardWords.kindTitle(kind, english: english),
                            detail: AcademicCardWords.kindDetail(kind, english: english),
                            symbol: kind == AcademicCardKinds.teach ? "person.2.fill" : "hourglass",
                            hasAlert: AcademicCardKinds.withAlert.contains(kind))
        }
        _model = StateObject(wrappedValue: LiveControlCenterModel(
            kinds: kinds, settings: AcademicCalm.settings, english: english, strings: strings,
            onChange: { edited in
                // The rules (a «stop» stands unless the card switch itself goes off to on) live in the tested book.
                memory.on = AcademicCalm.book.saveEdit(edited, switchesSeen: memory.on)
                AcademicLive.settingsChanged()
            }))
    }

    var body: some View {
        let strings = model.strings
        Form {
            Section {
                ForEach(model.kinds) { kind in
                    Toggle(isOn: model.cardBinding(kind.kind)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label { Text(verbatim: kind.title) } icon: { Image(systemName: kind.symbol ?? "rectangle") }
                            if let detail = kind.detail { Text(verbatim: detail).font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
            } header: { Text(verbatim: strings.cardsHeader) } footer: { Text(verbatim: strings.cardsFooter) }

            Section {
                ForEach(model.kinds.filter(\.hasAlert)) { kind in
                    Toggle(isOn: model.alertBinding(kind.kind)) { Text(verbatim: AcademicCardWords.soundToggle(english: english)) }
                }
            } header: { Text(verbatim: strings.alertsHeader) } footer: { Text(verbatim: strings.alertsFooter) }

            Section {
                Toggle(isOn: model.quietEnabled) { Text(verbatim: strings.quietToggle) }
                if model.settings.quiet.enabled {
                    DatePicker(selection: model.quietStart, displayedComponents: .hourAndMinute) { Text(verbatim: strings.quietFrom) }
                    DatePicker(selection: model.quietEnd, displayedComponents: .hourAndMinute) { Text(verbatim: strings.quietTo) }
                }
            } header: { Text(verbatim: strings.quietHeader) } footer: { Text(verbatim: strings.quietFooter) }
        }
        .navigationTitle(Text(verbatim: strings.title))
        .environment(\.layoutDirection, english ? .leftToRight : .rightToLeft)
        .environment(\.locale, Locale(identifier: english ? "en_US" : "ar_KW@numbers=latn"))
    }
}
