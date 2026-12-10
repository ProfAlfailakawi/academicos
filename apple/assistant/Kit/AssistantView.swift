import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// MARK: - The assistant sheet (shared kit: copy as it is; the app supplies an AssistantHost)
//
// Text and cards only: nothing is spoken or played by the app (VoiceOver, when the person runs it, reads new cards). The first card is the app's «ملخص اليوم». A read-only answer
// shows at once; a screen opens only when its button is tapped; a change shows what will happen and runs only after
// «تأكيد», with «إلغاء» beside it. What the person types stays on the device.

/// What an app supplies to the sheet. Every card is built by the app from its own data, never from model text.
@MainActor
protocol AssistantHost: AnyObject {
    var english: Bool { get }
    /// The allow-list for the person signed in now (role, platform and state decide what is in it).
    func actions() -> [AssistantAction]
    /// The screens the page published for this account: an «open» may name only these.
    func destinations() -> [AssistantDestination]
    /// «ملخص اليوم», the first card.
    func briefCard() async -> AssistantCard
    /// A read-only answer, a card with an «open» button, or (for a change) the card that asks for «تأكيد».
    func card(for plan: AssistantPlan) async -> AssistantCard
    /// The change itself, after «تأكيد»; the card says what happened.
    func perform(_ plan: AssistantPlan) async -> AssistantCard
    /// A card's button: called once the sheet has closed.
    func open(_ target: AssistantTarget)
}

@MainActor
final class AssistantSession: ObservableObject {
    enum Entry: Identifiable, Equatable {
        case said(UUID, String)
        case card(AssistantCard)
        var id: UUID {
            switch self {
            case .said(let id, _): return id
            case .card(let c): return c.id
            }
        }
    }
    enum Decision: Equatable { case running, confirmed, cancelled }

    let host: AssistantHost
    @Published private(set) var brief: AssistantCard?
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var decisions: [UUID: Decision] = [:]
    @Published private(set) var busy = false
    @Published var draft = ""
    /// Which engine read the last typed request (kept for tests and support; not shown).
    private(set) var lastEngine: AssistantEngineKind?

    init(host: AssistantHost) { self.host = host }

    var english: Bool { host.english }
    var chips: [AssistantAction] { host.actions().filter(\.suggested) }
    private func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    func start() async {
        if brief == nil { brief = await host.briefCard() }
    }

    func send() {
        let text = String(draft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        guard !text.isEmpty, !busy else { return }
        draft = ""
        entries.append(.said(UUID(), text))
        busy = true
        Task {
            let matcher = AssistantMatcher(actions: host.actions(), destinations: host.destinations())
            let result = await AssistantEngine.plan(for: text, matcher: matcher)
            lastEngine = result.engine
            if let plan = result.plan { add(await host.card(for: plan)) } else { add(notUnderstood()) }
            busy = false
        }
    }

    /// A suggestion chip: its action, without reading any text.
    func choose(_ action: AssistantAction) {
        guard !busy else { return }
        let matcher = AssistantMatcher(actions: host.actions(), destinations: host.destinations())
        guard let plan = matcher.validate(AssistantPlan(action: action.id)) else { return }
        entries.append(.said(UUID(), action.chip(english: english)))
        busy = true
        Task {
            add(await host.card(for: plan))
            busy = false
        }
    }

    /// «تأكيد»: the card's plan, checked again against the allow-list as it is now, runs once.
    func confirm(_ card: AssistantCard) {
        guard decisions[card.id] == nil, let plan = card.confirm else { return }
        let matcher = AssistantMatcher(actions: host.actions(), destinations: host.destinations())
        guard let checked = matcher.validate(plan) else { decisions[card.id] = .cancelled; return }
        decisions[card.id] = .running
        KitHaptics.tap()
        Task {
            let result = await host.perform(checked)
            decisions[card.id] = .confirmed
            add(result)
            if result.tone == .done { KitHaptics.success() } else if result.tone == .problem { KitHaptics.error() }
        }
    }

    /// A new card joins the conversation, and VoiceOver reads it out (title, then text) without moving focus.
    private func add(_ card: AssistantCard) {
        entries.append(.card(card))
        Self.announce(card.text.isEmpty ? card.title : card.title + ". " + card.text)
    }

    static func announce(_ text: String) {
        #if os(iOS)
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: text)
        #elseif os(macOS)
        guard let window = NSApp.keyWindow else { return }
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        #endif
    }

    func cancel(_ card: AssistantCard) {
        guard decisions[card.id] == nil else { return }
        decisions[card.id] = .cancelled
        KitHaptics.select()
    }

    private func notUnderstood() -> AssistantCard {
        AssistantCard(symbol: "questionmark.bubble", title: say("لم أفهم الطلب", "I didn't catch that"),
                      text: say("جرّب كلمات أبسط، أو اختر من الاقتراحات أدناه.", "Try simpler words, or pick a suggestion below."),
                      tone: .warning)
    }
}

struct AssistantSheet: View {
    @StateObject private var session: AssistantSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var typing: Bool
    /// Extra rows under the brief card (the brief's switch and time).
    private let briefFooter: AnyView?
    /// Debug builds only (screenshots): a request typed as soon as the sheet opens.
    private let firstRequest: String?

    init(host: AssistantHost, briefFooter: AnyView? = nil, firstRequest: String? = nil) {
        _session = StateObject(wrappedValue: AssistantSession(host: host))
        self.briefFooter = briefFooter
        #if DEBUG
        self.firstRequest = firstRequest
        #else
        self.firstRequest = nil
        #endif
    }

    private var english: Bool { session.english }
    private func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let brief = session.brief {
                            AssistantCardView(card: brief, decision: nil, english: english, footer: briefFooter,
                                              onOpen: open, onConfirm: { _ in }, onCancel: { _ in })
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                                .accessibilityLabel(say("يُعدّ ملخص اليوم", "Preparing today's brief"))
                        }
                        ForEach(session.entries) { entry in
                            switch entry {
                            case .said(_, let text):
                                AssistantBubble(text: text)
                            case .card(let card):
                                AssistantCardView(card: card, decision: session.decisions[card.id], english: english, footer: nil,
                                                  onOpen: open, onConfirm: session.confirm, onCancel: session.cancel)
                                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
                            }
                        }
                        if session.busy {
                            ProgressView().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                                .accessibilityLabel(say("يعمل على طلبك", "Working on your request"))
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(16)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .animation(KitMotion.animation(KitMotion.quick, reduce: reduceMotion), value: session.entries)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: session.entries.count) { _ in
                    withAnimation(KitMotion.animation(KitMotion.quick, reduce: reduceMotion)) { proxy.scrollTo("end", anchor: .bottom) }
                }
            }
            .background(KitBackdrop().ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle(say("المساعد", "Assistant"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(say("تم", "Done")) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .environment(\.layoutDirection, english ? .leftToRight : .rightToLeft)
        .tint(KitTheme.accent)
        .task {
            await session.start()
            await AssistantBriefCenter.shared.readPermission()
            if let firstRequest, session.entries.isEmpty { session.draft = firstRequest; session.send() }
            // With a keyboard at hand (iPad, Mac) the field is ready at once; on iPhone the brief stays in view.
            if sizeClass == .regular { typing = true }
        }
    }

    private var composer: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // Suggestions are neutral: the one action in the app's colour is sending (or «تأكيد» on a card).
                    ForEach(session.chips) { action in
                        Button { session.choose(action) } label: {
                            Label(action.chip(english: english), systemImage: action.symbol)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(KitTheme.textPrimary)
                                .padding(.horizontal, KitTheme.Space.m).padding(.vertical, KitTheme.Space.s)
                                .background(Capsule().fill(KitTheme.surface))
                                .overlay(Capsule().strokeBorder(KitTheme.separator, lineWidth: 0.8))
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(KitPress())
                        .disabled(session.busy)
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 8) {
                TextField(say("اكتب طلبك، مثل: ما الذي يحتاجني؟", "Type a request, like: what needs me?"), text: $session.draft)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { session.send() }
                    .padding(.horizontal, KitTheme.Space.m).padding(.vertical, KitTheme.Space.m)
                    .background(RoundedRectangle(cornerRadius: KitTheme.Radius.l, style: .continuous).fill(KitTheme.surface))
                    .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.l, style: .continuous).strokeBorder(KitTheme.separator, lineWidth: 0.8))
                Button { session.send() } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(KitTheme.accent)
                .disabled(session.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || session.busy)
                .accessibilityLabel(say("إرسال", "Send"))
            }
            .padding(.horizontal, 16)
            Text(say("ما تكتبه يبقى على جهازك. لا يتغيّر شيء قبل أن تضغط «تأكيد».",
                     "What you type stays on this device. Nothing changes until you tap Confirm."))
                .font(.caption)
                .foregroundStyle(KitTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
        }
        .padding(.top, 10).padding(.bottom, 8)
        .background(.bar)
    }

    /// A card's button: the sheet closes, then the app opens the place (never while the sheet is still on screen).
    private func open(_ target: AssistantTarget) {
        KitHaptics.select()
        let host = session.host
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            host.open(target)
        }
    }
}

struct AssistantBubble: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.body)
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: KitTheme.Radius.l, style: .continuous).fill(KitTheme.brand))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.leading, 48)
            .accessibilityLabel(text)
    }
}

struct AssistantCardView: View {
    let card: AssistantCard
    let decision: AssistantSession.Decision?
    let english: Bool
    let footer: AnyView?
    let onOpen: @MainActor (AssistantTarget) -> Void
    let onConfirm: @MainActor (AssistantCard) -> Void
    let onCancel: @MainActor (AssistantCard) -> Void

    private func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    private var tint: Color {
        switch card.tone {
        case .neutral: return KitTheme.accent
        case .done: return KitTheme.success
        case .warning: return KitTheme.warning
        case .problem: return KitTheme.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: card.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(tint.opacity(0.14)))
                    .accessibilityHidden(true)
                Text(card.title)
                    .font(KitTheme.headline())
                    .foregroundStyle(KitTheme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
            }
            if !card.text.isEmpty {
                Text(card.text)
                    .font(.body)
                    .foregroundStyle(KitTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !card.rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(card.rows.enumerated()), id: \.element.id) { i, row in
                        if i > 0 { Divider().overlay(KitTheme.separator) }
                        rowView(row)
                    }
                }
            }
            if !card.links.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { linkButtons }
                    VStack(alignment: .leading, spacing: 8) { linkButtons }
                }
            }
            if card.confirm != nil { confirmArea }
            if let footer {
                Divider().overlay(KitTheme.separator)
                footer
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard(padding: 16)
    }

    @ViewBuilder private func rowView(_ row: AssistantRow) -> some View {
        let content = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(row.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(KitTheme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Text(row.detail)
                .font(.footnote.monospacedDigit())
                .foregroundStyle(KitTheme.textSecondary)
                .lineLimit(1)
            if row.target != nil {
                Image(systemName: english ? "chevron.right" : "chevron.left")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(KitTheme.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, KitTheme.Space.s)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        if let target = row.target {
            Button { onOpen(target) } label: { content }.buttonStyle(.plain)
        } else {
            // One element for VoiceOver: "title, detail".
            content.accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var linkButtons: some View {
        ForEach(card.links) { link in
            Button { onOpen(link.target) } label: {
                Text(link.title).font(.subheadline.weight(.semibold)).padding(.horizontal, KitTheme.Space.xs)
                    .frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .tint(KitTheme.textPrimary)
            .frame(minHeight: 44)
        }
    }

    @ViewBuilder private var confirmArea: some View {
        switch decision {
        case nil:
            HStack(spacing: 10) {
                Button { onConfirm(card) } label: {
                    Text(say("تأكيد", "Confirm")).font(.body.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                // The brand colour in both appearances: white text stays readable in dark mode too.
                .tint(KitTheme.brand)
                Button { onCancel(card) } label: {
                    Text(say("إلغاء", "Cancel")).font(.body.weight(.semibold)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(KitTheme.textSecondary)
            }
            .controlSize(.large)
        case .running?:
            HStack(spacing: 8) { ProgressView(); Text(say("جارٍ التنفيذ…", "Working…")).font(.subheadline) }
                .foregroundStyle(KitTheme.textSecondary)
        case .confirmed?:
            Label(say("أكّدت هذا الطلب", "You confirmed this"), systemImage: "checkmark.circle")
                .font(.subheadline).foregroundStyle(KitTheme.textSecondary)
        case .cancelled?:
            Label(say("أُلغي — لم يتغيّر شيء", "Cancelled — nothing changed"), systemImage: "xmark.circle")
                .font(.subheadline).foregroundStyle(KitTheme.textSecondary)
        }
    }
}
