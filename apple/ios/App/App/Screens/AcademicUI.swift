import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Language, direction, numbers

private struct APEnglishKey: EnvironmentKey { static let defaultValue = false }
private struct APEmbeddedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// The page's language is English: the native screens follow it word for word (the kit's own words too).
    var apEnglish: Bool { get { self[APEnglishKey.self] } set { self[APEnglishKey.self] = newValue } }
    /// «المزيد» already pushes the screen inside its own stack, so the screen must not open another one.
    var apEmbedded: Bool { get { self[APEmbeddedKey.self] } set { self[APEmbeddedKey.self] = newValue } }
}

enum AcademicLocale {
    /// Western digits and the Gregorian calendar in both languages (the page's own «latn» numbering).
    static func locale(english: Bool) -> Locale { Locale(identifier: english ? "en_US_POSIX" : "ar-u-nu-latn-ca-gregory") }

    static func format(_ date: Date, english: Bool, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = locale(english: english)
        f.calendar = Calendar(identifier: .gregorian)
        f.setLocalizedDateFormatFromTemplate(pattern)
        return f.string(from: date)
    }

    static func monthTitle(key: String, english: Bool) -> String {
        let p = key.split(separator: "-")
        guard p.count == 2, let y = Int(p[0]), let m = Int(p[1]) else { return key }
        var c = DateComponents(); c.year = y; c.month = m; c.day = 15; c.hour = 12
        let cal = Calendar(identifier: .gregorian)
        guard let d = cal.date(from: c) else { return key }
        return format(d, english: english, "LLLL yyyy")
    }
}

#if canImport(UIKit)
// MARK: - What a destination shows: the native screen, or the page as before

/// The web view is never taken out of the window (sign-in, payment, print, downloads and every web destination live in it).
/// The native screen is drawn above the very slot the page would have filled, and only while the page itself sits on that
/// destination's root: a project, a course or an assignment is a web screen, so the native layer steps aside for it, and a
/// «back» capsule brings the native screen again. Signed out, another language, another role: the page, exactly as before.
struct AcademicContent: View {
    @ObservedObject var model: ShellModel
    @ObservedObject private var native = AcademicNative.shared
    let id: String
    /// This tab page's identity as the owner of the page's rail mark (ShellRailMarkOwner).
    @State private var railOwner = UUID().uuidString
    let placement: ShellPlacement
    var stopsAtBottomBar = false
    var ignoredEdges: Edge.Set = [.top, .bottom]
    var embedded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Web-first: an iPhone tab that shows the page carries the side bar's top capsule (search, alerts). On iPhone
        // Duo closed the system lifts that toolbar group above the side tabs, as it did for the native screens;
        // elsewhere the navigation bar stays hidden, so there is one header only (the page's).
        if placement == .tabs, native.showsNative(for: id) == nil {
            NavigationStack {
                layered
                    .toolbar { ToolbarItemGroup(placement: .primaryAction) { ShellRailButtons() } }
                    .toolbar(railUp ? .visible : .hidden, for: .navigationBar)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .task(id: ShellRailButtons.railMark()) { model.showRail(railOwner, mark: ShellRailButtons.railMark()) }
                    .onDisappear { model.hideRail(railOwner) }
            }
        } else {
            layered
        }
    }

    /// The Duo-closed rail bar is up on this tab: the page then starts below it (a clear bar still takes taps).
    private var railUp: Bool {
        placement == .tabs && native.showsNative(for: id) == nil
            && ShellTabRail.showsBar(tabsOnSide: model.tabsOnSide, drawn: ShellRailButtons.drawnCount())
    }

    private var layered: some View {
        let screen = native.showsNative(for: id)
        return ZStack {
            WebSlot(placement: placement, stopsAtBottomBar: stopsAtBottomBar)
                .ignoresSafeArea(edges: railUp ? ignoredEdges.subtracting(.top) : ignoredEdges)
                .duoTabLoading()
                .accessibilityHidden(screen != nil)
                .allowsHitTesting(screen == nil)
                // A destination that stays web has no navigation bar of its own in the split view (the sidebar button is the shell's).
                .modifier(HideSplitBar(hidden: placement == .split && screen == nil))
            if let screen {
                APScreens.view(screen)
                    .environment(\.apEnglish, native.english)
                    .environment(\.apEmbedded, embedded)
                    .environment(\.layoutDirection, native.english ? .leftToRight : .rightToLeft)
                    .environment(\.locale, AcademicLocale.locale(english: native.english))
                    .id(native.english)
                    .background(KitBackdrop().ignoresSafeArea())
                    .kitPageEnter()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : KitMotion.quick, value: screen)
        // A page pushed from «المزيد» that stays web carries search and alerts in its bar, as in الجدول; on iPhone Duo
        // closed they make the side bar's top capsule. A native screen brings its own (APMenu), so never both.
        .toolbar {
            if embedded, placement == .stack, screen == nil {
                ToolbarItemGroup(placement: .primaryAction) { ShellRailButtons() }
            }
        }
        .overlay(alignment: .bottomLeading) {
            if screen == nil, native.offersReturn(to: id) {
                APReturnButton(id: id).padding(14).transition(.scale.combined(with: .opacity))
            }
        }
    }
}

struct HideSplitBar: ViewModifier {
    let hidden: Bool
    func body(content: Content) -> some View {
        if hidden { content.toolbar(.hidden, for: .navigationBar) } else { content }
    }
}
#endif

/// From a web screen opened out of a native list (a project, a course): back to that native list.
struct APReturnButton: View {
    let id: String
    @ObservedObject private var native = AcademicNative.shared
    var body: some View {
        let en = native.english
        Button { native.returnToNative(id) } label: {
            Label(en ? "Native screen" : "الشاشة الأصلية", systemImage: "rectangle.on.rectangle.angled")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(KitTheme.separator, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
        .buttonStyle(KitPress())
        .foregroundStyle(KitTheme.accent)
        .environment(\.layoutDirection, en ? .leftToRight : .rightToLeft)
        .accessibilityHint(en ? "Returns to the native screen" : "يعود إلى الشاشة الأصلية")
    }
}

@MainActor
enum APScreens {
    @ViewBuilder
    static func view(_ screen: APScreen) -> some View {
        switch screen {
        case .projects: ProjectsScreen()
        case .calendar: CalendarScreen()
        case .notifications: NotificationsScreen()
        case .courses: CoursesScreen()
        }
    }
}

// MARK: - Navigation: own stack, or the parent's

struct APStack<Content: View>: View {
    @Environment(\.apEmbedded) private var embedded
    @ViewBuilder var content: () -> Content
    var body: some View {
        if embedded { content() } else { NavigationStack { content() } }
    }
}

extension View {
    /// A sheet's title sits inline in its bar on iOS; a Mac sheet has no navigation bar to configure.
    @ViewBuilder func apInlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
    /// Course codes are typed in capitals on the iOS keyboard; a Mac keyboard needs no such hint.
    @ViewBuilder func apCapitalCharacters() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.characters)
        #else
        self
        #endif
    }
    /// A Mac sheet takes its size from its content: give forms a comfortable one (no effect on iOS).
    @ViewBuilder func apSheetSize(width: CGFloat = 520, height: CGFloat = 560) -> some View {
        #if os(macOS)
        frame(minWidth: width, idealWidth: width, minHeight: height, idealHeight: height)
        #else
        self
        #endif
    }
}

/// The reading width on a wide screen (iPad, Mac, Duo open): content never stretches edge to edge.
struct APReadable: ViewModifier {
    var maxWidth: CGFloat = 920
    func body(content: Content) -> some View { content.frame(maxWidth: maxWidth).frame(maxWidth: .infinity) }
}
extension View { func apReadable(_ width: CGFloat = 920) -> some View { modifier(APReadable(maxWidth: width)) } }

/// Refresh (⌘R on a keyboard) and «open on the web» in every native screen's bar.
struct APMenu: ToolbarContent {
    @Environment(\.apEnglish) private var en
    var screen: APScreen
    var refresh: () -> Void
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button { refresh() } label: { Label(en ? "Refresh" : "تحديث", systemImage: "arrow.clockwise") }
                    .keyboardShortcut("r", modifiers: .command)
                Button { AcademicNative.shared.forceWeb(screen.root) } label: { Label(en ? "Open this screen on the web" : "افتح هذه الشاشة في الويب", systemImage: "safari") }
            } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel(en ? "More options" : "المزيد من الخيارات")
        }
#if canImport(UIKit) // Duo rail: the shell that defines these buttons is iPhone/iPad only
        ShellRailSpacer()
        ToolbarItemGroup(placement: .primaryAction) {
            ShellRailButtons()
        }
#endif
    }
}

// MARK: - Depth: the brand hero, calm motion

/// The page's own deep brand surface (`.brand-hero`: #23346b → #101a3d, deeper at night), with a soft glow and slow arcs.
struct APHero<Content: View>: View {
    var tone: Color? = nil
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var drift = false

    private var top: Color { .kitDynamic(light: "#23346B", dark: "#16224F") }
    private var bottom: Color { .kitDynamic(light: "#101A3D", dark: "#0B1233") }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KitTheme.Radius.l + 4, style: .continuous)
        content
            .foregroundStyle(Color.white)
            .padding(KitTheme.Space.l + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                shape.fill(LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(ZStack {
                    // Slow, quiet arcs: depth, not decoration that competes with the numbers.
                    Circle().strokeBorder(Color(kitHex: "#A6B6F7").opacity(0.16), lineWidth: 1.2)
                        .frame(width: 220, height: 220).offset(x: drift ? 120 : 138, y: drift ? -70 : -84)
                    Circle().strokeBorder(Color(kitHex: "#A6B6F7").opacity(0.10), lineWidth: 1)
                        .frame(width: 320, height: 320).offset(x: drift ? 150 : 128, y: drift ? -90 : -72)
                    RadialGradient(colors: [(tone ?? Color(kitHex: "#A6B6F7")).opacity(0.30), .clear], center: .topTrailing, startRadius: 0, endRadius: 260)
                })
                .clipShape(shape)
                .allowsHitTesting(false)
            )
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7))
            .shadow(color: Color(kitHex: "#101A3D").opacity(scheme == .dark ? 0.55 : 0.28), radius: 18, y: 10)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
            }
            .accessibilityElement(children: .contain)
    }
}

/// A ring that draws itself once, then follows the number (no movement at all with Reduce Motion).
struct APRing: View {
    let value: Double          // 0...1
    var tint: Color = KitTheme.accent
    var track: Color = KitTheme.separator
    var lineWidth: CGFloat = 8
    var size: CGFloat = 64
    var label: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(track.opacity(0.75), lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.001, min(1, shown)))
                .stroke(AngularGradient(colors: [tint.opacity(0.75), tint], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * max(0.05, shown))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if let label {
                Text(verbatim: label).font(.system(size: size * 0.27, weight: .bold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, lineWidth + 2)
            }
        }
        .frame(width: size, height: size)
        .onAppear { animate(to: value) }
        .onChange(of: value) { animate(to: $0) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? "")
    }

    private func animate(to v: Double) {
        if reduceMotion { shown = v } else { withAnimation(.spring(response: 0.9, dampingFraction: 0.82)) { shown = v } }
    }
}

/// A figure with its name: a tinted glyph, the number, the caption. Tiles sit side by side and stack under a large text size.
/// The page's SegmentRing: one arc per part (e.g. critical / important / improve), with the total in the middle.
struct APSegmentRing: View {
    let segments: [(value: Double, tint: Color)]
    var size: CGFloat = 58
    var lineWidth: CGFloat = 7
    var label: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        let total = max(0.0001, segments.reduce(0) { $0 + $1.value })
        let gap = segments.count > 1 ? 0.02 : 0
        ZStack {
            Circle().stroke(KitTheme.separator.opacity(0.75), lineWidth: lineWidth)
            ForEach(Array(segments.enumerated()), id: \.offset) { i, seg in
                let start = segments.prefix(i).reduce(0) { $0 + $1.value } / total
                let end = start + seg.value / total
                Circle().trim(from: min(1, start * shown + gap / 2), to: max(start * shown + gap / 2, min(1, end * shown - gap / 2)))
                    .stroke(seg.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if let label {
                Text(verbatim: label).font(.system(size: size * 0.3, weight: .bold, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, lineWidth + 2).foregroundStyle(KitTheme.textPrimary)
            }
        }
        .frame(width: size, height: size)
        .onAppear { if reduceMotion { shown = 1 } else { withAnimation(.spring(response: 0.9, dampingFraction: 0.82)) { shown = 1 } } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? "")
    }
}

struct APStatTile: View {
    let symbol: String
    let value: String
    let caption: String
    var tint: Color = KitTheme.accent
    var onHero = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold))
                .foregroundStyle(onHero ? Color.white : tint)
                .frame(width: 30, height: 30)
                .background((onHero ? Color.white : tint).opacity(onHero ? 0.16 : 0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(verbatim: value).font(KitTheme.number(.title2)).contentTransition(.numericText())
                .foregroundStyle(onHero ? Color.white : KitTheme.textPrimary)
            Text(caption).font(.footnote).foregroundStyle(onHero ? Color.white.opacity(0.78) : KitTheme.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(KitTheme.Space.m)
        .background(onHero ? AnyShapeStyle(Color.white.opacity(0.10)) : AnyShapeStyle(KitTheme.surface), in: RoundedRectangle(cornerRadius: KitTheme.Radius.m, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.m, style: .continuous).strokeBorder(onHero ? Color.white.opacity(0.14) : KitTheme.separator.opacity(0.7), lineWidth: 0.6))
        .accessibilityElement(children: .combine)
    }
}

/// Side by side; stacked once the text is large (the lesson of the earlier apps: never squeeze a figure into a narrow column).
struct APAdaptiveRow<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        layout { content }
    }
}

extension APStatus.Tone {
    var color: Color {
        switch self {
        case .neutral: return KitTheme.textSecondary
        case .brand: return KitTheme.accent
        case .info: return KitTheme.info
        case .warning: return KitTheme.warning
        case .danger: return KitTheme.danger
        case .success: return KitTheme.success
        }
    }
}

extension APPriority {
    var color: Color {
        switch self {
        case .critical: return KitTheme.danger
        case .important: return KitTheme.warning
        case .normal: return KitTheme.accent
        }
    }
}

/// A calm entrance as a row scrolls into view (iOS 17+; with Reduce Motion, none).
struct APScrollFade: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *), !reduceMotion {
            content.scrollTransition(.animated(.easeOut(duration: 0.25))) { c, phase in
                c.opacity(phase.isIdentity ? 1 : 0.55).scaleEffect(phase.isIdentity ? 1 : 0.97)
            }
        } else { content }
    }
}
extension View { func apScrollFade() -> some View { modifier(APScrollFade()) } }

// MARK: - States: designed, never bare text

/// Nothing here yet: a glow, a glyph that floats very slowly, one sentence, one door out.
struct APEmptyState: View {
    let symbol: String
    let title: String
    var message: String?
    var tint: Color = KitTheme.accent
    var actionTitle: String?
    var action: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    var body: some View {
        VStack(spacing: KitTheme.Space.m) {
            ZStack {
                Circle().fill(RadialGradient(colors: [tint.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 70)).frame(width: 140, height: 140)
                Circle().strokeBorder(tint.opacity(0.22), lineWidth: 1).frame(width: 96, height: 96)
                Circle().strokeBorder(tint.opacity(0.10), lineWidth: 1).frame(width: 124, height: 124)
                Image(systemName: symbol).font(.system(size: 36, weight: .light)).foregroundStyle(tint)
                    .offset(y: up ? -4 : 3)
            }
            .accessibilityHidden(true)
            Text(title).font(KitTheme.headline()).multilineTextAlignment(.center)
            if let message { Text(message).font(.subheadline).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.center) }
            if let actionTitle, let action {
                Button(action: action) { Text(actionTitle).font(.subheadline.weight(.semibold)).padding(.horizontal, 6) }
                    .buttonStyle(.borderedProminent).tint(KitTheme.brand).controlSize(.large)
            }
        }
        .frame(maxWidth: 380).padding(KitTheme.Space.xl)
        .frame(maxWidth: .infinity).padding(.top, 30)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { up = true }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The server or the network said no: what happened in plain words, try again, or leave for the web.
struct APErrorState: View {
    let error: KitError
    var retry: () -> Void
    @Environment(\.apEnglish) private var en

    var body: some View {
        let symbol: String = {
            switch error {
            case .offline, .timeout: return "wifi.slash"
            case .unauthorized: return "lock.fill"
            case .forbidden: return "hand.raised.fill"
            default: return "exclamationmark.triangle.fill"
            }
        }()
        let hint: String? = {
            switch error {
            case .offline, .timeout: return en ? "Your last saved reading appears here as soon as there is one." : "تظهر هنا آخر قراءة محفوظة متى وُجدت."
            case .unauthorized: return en ? "Open the page to sign in again." : "افتح الصفحة لتسجّل الدخول من جديد."
            default: return nil
            }
        }()
        VStack(spacing: KitTheme.Space.m) {
            ZStack {
                Circle().fill(KitTheme.danger.opacity(0.12)).frame(width: 84, height: 84)
                Image(systemName: symbol).font(.system(size: 30, weight: .semibold)).foregroundStyle(KitTheme.danger)
            }
            .accessibilityHidden(true)
            Text(error.message).font(KitTheme.headline()).multilineTextAlignment(.center)
            if let hint { Text(hint).font(.subheadline).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.center) }
            if error != .unauthorized {
                Button { KitHaptics.tap(); retry() } label: { Label(en ? "Try again" : "أعد المحاولة", systemImage: "arrow.clockwise").font(.subheadline.weight(.semibold)) }
                    .buttonStyle(.borderedProminent).tint(KitTheme.brand).controlSize(.large)
            }
        }
        .frame(maxWidth: 380).padding(KitTheme.Space.xl)
        .frame(maxWidth: .infinity).padding(.top, 30)
        .accessibilityElement(children: .contain)
    }
}

/// An inline line for a failed or finished action (the screen stays as it was).
struct APBanner: View {
    let message: String
    var tone: Color = KitTheme.danger
    var symbol = "exclamationmark.circle.fill"
    var dismiss: (() -> Void)?
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(message).font(.footnote).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let dismiss { Button { dismiss() } label: { Image(systemName: "xmark").font(.caption.weight(.bold)) }.buttonStyle(.plain).accessibilityLabel("×") }
        }
        .foregroundStyle(tone)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tone.opacity(0.11), in: RoundedRectangle(cornerRadius: KitTheme.Radius.s + 2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.s + 2, style: .continuous).strokeBorder(tone.opacity(0.22), lineWidth: 0.6))
        .accessibilityElement(children: .combine)
    }
}

/// Loading, failure and the stale line, around whatever the screen shows for real data.
struct APLoadable<T: Codable, Content: View>: View {
    @ObservedObject var resource: KitResource<T>
    var skeletonRows = 4
    var retry: () -> Void
    @ViewBuilder var content: (T) -> Content
    var body: some View {
        switch resource.state {
        case .idle, .loading:
            ScrollView { KitSkeletonList(rows: skeletonRows).apReadable() }.scrollDisabled(true)
        case .failed(let error):
            ScrollView { APErrorState(error: error, retry: retry) }
        case .loaded(let value, let stale, let savedAt):
            VStack(spacing: 0) {
                if stale { KitStaleBanner(savedAt: savedAt, reason: resource.staleReason, retry: retry) }
                content(value)
            }
        }
    }
}

// MARK: - Small shared pieces

struct APSectionHeader: View {
    let title: String
    var detail: String?
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(KitTheme.headline()).foregroundStyle(KitTheme.textPrimary)
            Spacer(minLength: 8)
            if let detail { Text(verbatim: detail).font(.footnote.monospacedDigit()).foregroundStyle(KitTheme.textSecondary) }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Text typed by people, isolated so mixed Arabic and English never reorder the words around it.
func apIso(_ s: String) -> String { APText.isolate(s) }

/// A tinted square glyph (the kit's rows use the same).
struct APGlyph: View {
    let symbol: String
    var tint: Color = KitTheme.accent
    var size: CGFloat = 40
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // At night the tints are the light ones (periwinkle, gold, rose): a white glyph on them is about 2:1, so it goes dark.
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(scheme == .dark ? Color(kitHex: "#0F1220") : Color.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(LinearGradient(colors: [tint, tint.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: tint.opacity(0.28), radius: 5, y: 2)
            .accessibilityHidden(true)
    }
}
