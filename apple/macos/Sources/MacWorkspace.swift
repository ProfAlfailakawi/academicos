import SwiftUI
import AppKit
import WebKit
import UniformTypeIdentifiers
import QuickLook

// MARK: - The window
//
// A sidebar with the signed-in account's real destinations (exactly what the page publishes), and a detail column
// that shows the native screen of a destination when it has one (Projects, Calendar, Notifications, Courses) and the
// site's own page for everything else, in the same window. A student (and anyone signed out) gets the page bare and
// full width, as on iPhone: no chrome around an exam.

private func say(_ ar: String, _ en: String) -> String { ShellText.say(ar, en) }

extension ShellModel {
    /// A sidebar row, a menu command, a ⌘ shortcut.
    func choose(_ id: String?) {
        guard let id else { return }
        if id == ShellScript.assistantID { AcademicAssistant.shared.present(); return }
        if id != ShellScript.accountID, id == active, AcademicNative.shared.showsNative(for: id) != nil { return }
        openDestination(id)
    }

    var direction: LayoutDirection { english ? .leftToRight : .rightToLeft }
}

struct MacRoot: View {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost
    @ObservedObject private var native = AcademicNative.shared
    @ObservedObject private var assistant = AcademicAssistant.shared
    @State private var visibility: NavigationSplitViewVisibility = .detailOnly
    @AppStorage("mac.sidebar.hidden") private var sidebarHidden = false
    @State private var curtain = true
    @State private var dropTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            MacSidebar(model: model, bridge: bridge)
                .navigationSplitViewColumnWidth(min: 228, ideal: 262, max: 340)
                .toolbar(removing: model.signedIn ? nil : .sidebarToggle)
        } detail: {
            MacDetail(model: model, bridge: bridge)
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(model.signedIn ? model.label(for: model.active) : (model.english ? "AcademicOS" : ShellBrand.name))
        .toolbar { MacToolbar(model: model, bridge: bridge) }
        .overlay { if curtain { MacCurtain(english: model.english).transition(.opacity) } }
        .overlay(alignment: .bottom) {
            if let toast = bridge.toast {
                MacToastView(toast: toast, bridge: bridge).padding(.bottom, 18).id(toast.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .overlay { if dropTargeted { MacDropHalo(english: model.english).allowsHitTesting(false) } }
        // Files dropped anywhere the page itself does not take them (a native screen, the sidebar): handed to the
        // page's own file field. Dropped on the page, the page's own drop zones take them (WebKit does that).
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            Task { await deliver(providers) }
            return true
        }
        .quickLookPreview($bridge.preview)
        .animation(KitMotion.animation(KitMotion.spring, reduce: reduceMotion), value: bridge.toast)
        .tint(KitTheme.accent)
        .environment(\.layoutDirection, model.direction)
        .environment(\.locale, AcademicLocale.locale(english: model.english))
        .onAppear {
            model.start()
            AcademicCompanion.shared.start()
            lift(after: 12)   // never hold the window hostage
        }
        // Signed in (a role with destinations): the sidebar. A student or a visitor: the page alone.
        .onChange(of: model.signedIn) { _, signedIn in
            withAnimation(KitMotion.animation(KitMotion.spring, reduce: reduceMotion)) {
                visibility = signedIn && !sidebarHidden ? .all : .detailOnly
            }
        }
        .onChange(of: visibility) { _, v in if model.signedIn { sidebarHidden = v == .detailOnly } }
        .onChange(of: model.pageReady) { _, ready in if ready { lift(after: 0.25) } }
        .onChange(of: bridge.failure) { _, f in if f != nil { lift(after: 0) } }
        .onReceive(model.$request) { r in if let r { model.choose(r.id) } }
        // «المساعد» (⌘K): text and cards; nothing changes before «تأكيد».
        .sheet(isPresented: $assistant.shown) {
            AssistantSheet(host: assistant, briefFooter: AnyView(AcademicBriefFooter(english: model.english)))
                .frame(minWidth: 520, idealWidth: 580, minHeight: 560, idealHeight: 700)
                .environment(\.locale, AcademicLocale.locale(english: model.english))
        }
        .onChange(of: model.signedIn) { _, signedIn in if !signedIn { assistant.shown = false } }
    }

    private func lift(after delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard curtain else { return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.55, dampingFraction: 0.9)) { curtain = false }
        }
    }

    private func deliver(_ providers: [NSItemProvider]) async {
        var urls: [URL] = []
        for p in providers {
            if let url = await MacDrop.url(from: p) { urls.append(url) }
        }
        await MainActor.run { bridge.deliverDroppedFiles(urls) }
    }
}

enum MacDrop {
    static func url(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { c in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in c.resume(returning: url?.isFileURL == true ? url : nil) }
        }
    }
}

// MARK: - Toolbar

struct MacToolbar: ToolbarContent {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost
    @ObservedObject private var native = AcademicNative.shared

    private var showsPage: Bool { native.showsNative(for: model.active) == nil }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            if showsPage {
                Button { bridge.goBack() } label: { Label(say("السابق", "Back"), systemImage: "chevron.backward") }
                    .disabled(!bridge.canGoBack).help(say("الصفحة السابقة (⌘[)", "Previous page (⌘[)"))
                Button { bridge.goForward() } label: { Label(say("التالي", "Forward"), systemImage: "chevron.forward") }
                    .disabled(!bridge.canGoForward).help(say("الصفحة التالية (⌘])", "Next page (⌘])"))
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if model.canSearch, bridge.failure == nil {
                Button { model.openSearch() } label: { Label(ShellText.search, systemImage: "magnifyingglass") }
                    .help(say("بحث سريع (⌘F)", "Quick search (⌘F)"))
            }
            if showsPage {
                Button { bridge.findBarVisible.toggle() } label: { Label(say("البحث في الصفحة", "Find in page"), systemImage: "text.magnifyingglass") }
                    .help(say("البحث في الصفحة (⌥⌘F)", "Find in page (⌥⌘F)"))
                Button { bridge.reload() } label: { Label(say("إعادة التحميل", "Reload"), systemImage: "arrow.clockwise") }
                    .help(say("إعادة تحميل الصفحة (⌘R)", "Reload the page (⌘R)"))
                Menu {
                    Button { bridge.printPage() } label: { Label(say("طباعة…", "Print…"), systemImage: "printer") }
                    Button { bridge.openInBrowser() } label: { Label(say("فتح في المتصفح", "Open in browser"), systemImage: "safari") }
                    Divider()
                    Button { bridge.zoom(0.1) } label: { Label(say("تكبير", "Zoom in"), systemImage: "plus.magnifyingglass") }
                    Button { bridge.zoom(-0.1) } label: { Label(say("تصغير", "Zoom out"), systemImage: "minus.magnifyingglass") }
                    Button { bridge.zoom(nil) } label: { Label(say("الحجم الفعلي", "Actual size"), systemImage: "1.magnifyingglass") }
                } label: { Label(say("خيارات الصفحة", "Page options"), systemImage: "ellipsis.circle") }
                    .help(say("خيارات الصفحة", "Page options"))
            }
        }
    }
}

// MARK: - Sidebar

struct MacSidebar: View {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost
    @ObservedObject private var native = AcademicNative.shared

    var body: some View {
        VStack(spacing: 0) {
            header
            List(selection: Binding(get: { model.active }, set: { model.choose($0) })) {
                ForEach(Array(model.grouped(model.destinations).enumerated()), id: \.offset) { _, g in
                    Section {
                        ForEach(g.items) { item in
                            MacSidebarRow(item: item,
                                          shortcut: model.destinations.firstIndex(of: item).flatMap(MacShortcuts.digit(forIndex:)),
                                          native: APScreen.screen(for: item.id, role: native.role) != nil && native.supported)
                                .tag(Optional(item.id))
                        }
                    } header: {
                        if !g.title.isEmpty { Text(g.title) }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            footer
        }
        .background(MacSidebarBackdrop().ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().interpolation(.high).scaledToFit().frame(width: 38, height: 38)
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.english ? "AcademicOS" : ShellBrand.name)
                        .font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(KitTheme.textPrimary)
                    Text(say("مساحتك الأكاديمية", "Your academic workspace"))
                        .font(.system(size: 11)).foregroundStyle(KitTheme.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            MacInkRule()
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            MacInkRule()
            Button { model.choose(ShellScript.accountID) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.fill").symbolRenderingMode(.hierarchical)
                        .font(.system(size: 22)).foregroundStyle(KitTheme.accent).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ShellText.account).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(KitTheme.textPrimary)
                        Text(roleLine).font(.system(size: 10.5)).foregroundStyle(KitTheme.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(KitTheme.surface.opacity(0.7)))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(KitTheme.accent.opacity(0.18), lineWidth: 0.6))
                .contentShape(Rectangle())
            }
            .buttonStyle(KitPress())
            .help(say("الحساب والإعدادات كما في الموقع", "Account and settings, as on the site"))
            HStack(spacing: 8) {
                Circle().fill(statusTint).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(statusText).font(.system(size: 11, weight: .medium)).foregroundStyle(KitTheme.textSecondary).lineLimit(1)
                Spacer(minLength: 4)
                MacThemeSwitch(model: model)
            }
        }
        .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 12)
    }

    private var roleLine: String {
        guard native.settled else { return say("جارٍ التحقق من الجلسة…", "Checking your session…") }
        switch (native.role ?? "").lowercased() {
        case "admin", "super_admin", "superadmin": return say("حساب إدارة", "Administrator")
        case "instructor", "teacher", "faculty": return say("حساب أستاذ", "Instructor")
        case "": return say("حساب مسجَّل", "Signed in")
        default: return say("حساب مسجَّل", "Signed in")
        }
    }

    private var statusTint: Color {
        if !bridge.online || bridge.failure != nil { return KitTheme.warning }
        return bridge.loading ? KitTheme.info : KitTheme.success
    }

    private var statusText: String {
        if !bridge.online { return say("غير متصل بالإنترنت", "Offline") }
        if bridge.failure != nil { return say("تعذّر الوصول", "Unreachable") }
        return bridge.loading ? say("جارٍ التحميل…", "Loading…") : say("متصل", "Connected")
    }
}

struct MacSidebarRow: View {
    let item: ShellNavItem
    let shortcut: Character?
    let native: Bool
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: item.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(KitTheme.accent)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6.5, style: .continuous).fill(KitTheme.accent.opacity(hovering ? 0.18 : 0.11)))
                .accessibilityHidden(true)
            Text(item.label).lineLimit(1)
            Spacer(minLength: 4)
            if item.badge > 0 {
                Text(item.badge > 99 ? "99+" : "\(item.badge)")
                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                    .padding(.horizontal, 6).padding(.vertical, 1.5)
                    .foregroundStyle(.white)
                    .background(Capsule().fill(KitTheme.brand))
            } else if hovering, let shortcut {
                Text("⌘\(String(shortcut))")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(KitTheme.textSecondary)
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .onHover { hovering = $0 }
        .help(native ? "\(item.label) — \(say("شاشة أصلية", "native screen"))" : item.label)
        .accessibilityLabel(item.badge > 0 ? "\(item.label), \(item.badge)" : item.label)
    }
}

/// A hairline of the brand's ink that fades at both ends.
struct MacInkRule: View {
    var body: some View {
        LinearGradient(colors: [KitTheme.accent.opacity(0), KitTheme.accent.opacity(0.45), KitTheme.accent.opacity(0)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(height: 1).accessibilityHidden(true)
    }
}

/// The sidebar's ground: the page's own paper (or night) colour, a wash of the brand's indigo from the top, and the
/// faint ruled lines and margin of a notebook page.
struct MacSidebarBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            KitTheme.background
            LinearGradient(colors: [KitTheme.accent.opacity(scheme == .dark ? 0.16 : 0.10), .clear], startPoint: .top, endPoint: .center)
            Canvas { context, size in
                let line = KitTheme.accent.opacity(scheme == .dark ? 0.06 : 0.07)
                var y: CGFloat = 26
                while y < size.height {
                    context.stroke(Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(line), lineWidth: 0.5)
                    y += 26
                }
                let margin = Color(kitHex: "#C0475C").opacity(scheme == .dark ? 0.10 : 0.14)
                context.stroke(Path { p in p.move(to: CGPoint(x: size.width - 22, y: 0)); p.addLine(to: CGPoint(x: size.width - 22, y: size.height)) }, with: .color(margin), lineWidth: 0.8)
            }
            .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }
}

/// تلقائي / نهاري / ليلي, one click away; the page is told and keeps the same choice.
struct MacThemeSwitch: View {
    @ObservedObject var model: ShellModel
    var body: some View {
        HStack(spacing: 1) {
            ForEach([("auto", "circle.lefthalf.filled", say("تلقائي", "Auto")), ("light", "sun.max.fill", say("نهاري", "Light")), ("dark", "moon.fill", say("ليلي", "Dark"))], id: \.0) { o in
                Button { model.chooseTheme(o.0) } label: {
                    Image(systemName: o.1).font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(model.themePref == o.0 ? KitTheme.accent : KitTheme.textSecondary.opacity(0.75))
                        .frame(width: 24, height: 20)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(model.themePref == o.0 ? KitTheme.accent.opacity(0.16) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(say("المظهر: ", "Appearance: ") + o.2)
                .accessibilityLabel(say("المظهر: ", "Appearance: ") + o.2)
                .accessibilityAddTraits(model.themePref == o.0 ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(KitTheme.textPrimary.opacity(0.05)))
    }
}

// MARK: - Detail

struct MacDetail: View {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let screen = native.showsNative(for: model.active)
        VStack(spacing: 0) {
            if bridge.findBarVisible, screen == nil { MacFindBar(bridge: bridge).transition(.move(edge: .top).combined(with: .opacity)) }
            ZStack {
                if let web = bridge.webView {
                    MacWebSurface(webView: web)
                        .accessibilityHidden(screen != nil)
                        .allowsHitTesting(screen == nil)
                }
                if let screen, bridge.failure == nil {
                    APScreens.view(screen)
                        .environment(\.apEnglish, native.english)
                        .environment(\.layoutDirection, native.english ? .leftToRight : .rightToLeft)
                        .environment(\.locale, AcademicLocale.locale(english: native.english))
                        .id(native.english)
                        .background(KitBackdrop().ignoresSafeArea())
                        .kitPageEnter()
                        .transition(.opacity)
                }
                if let failure = bridge.failure {
                    MacUnreachable(failure: failure, online: bridge.online, retry: { bridge.retry() }, openBrowser: { bridge.openInBrowser() })
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottomLeading) {
                if screen == nil, bridge.failure == nil, native.offersReturn(to: model.active), let id = model.active {
                    APReturnButton(id: id).padding(16).transition(.scale.combined(with: .opacity))
                }
            }
        }
        .background(KitTheme.background)
        .overlay(alignment: .top) { MacProgressLine(progress: bridge.progress, loading: bridge.loading && bridge.failure == nil) }
        .animation(KitMotion.animation(KitMotion.quick, reduce: reduceMotion), value: screen)
        .animation(KitMotion.animation(KitMotion.quick, reduce: reduceMotion), value: bridge.findBarVisible)
        .animation(KitMotion.animation(KitMotion.appear, reduce: reduceMotion), value: bridge.failure)
    }
}

/// Find in the page (⌥⌘F): Return for the next match, ⇧Return for the previous one, Esc to close.
struct MacFindBar: View {
    @ObservedObject var bridge: MacWebHost
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "text.magnifyingglass").foregroundStyle(KitTheme.textSecondary).accessibilityHidden(true)
            TextField(say("البحث في الصفحة", "Find in page"), text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit { bridge.find(text, backwards: NSEvent.modifierFlags.contains(.shift)) }
                .onChange(of: text) { _, t in bridge.find(t) }
            if bridge.findMisses, !text.isEmpty {
                Text(say("لا نتائج", "No matches")).font(.system(size: 11)).foregroundStyle(KitTheme.warning)
            }
            Button { bridge.find(text, backwards: true) } label: { Image(systemName: "chevron.up") }
                .buttonStyle(.borderless).help(say("السابق (⇧⌘G)", "Previous (⇧⌘G)")).disabled(text.isEmpty)
            Button { bridge.find(text) } label: { Image(systemName: "chevron.down") }
                .buttonStyle(.borderless).help(say("التالي (⌘G)", "Next (⌘G)")).disabled(text.isEmpty)
            Button(say("تم", "Done")) { bridge.findBarVisible = false; bridge.clearFind() }
                .keyboardShortcut(.cancelAction).controlSize(.small)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(.bar)
        .overlay(alignment: .bottom) { MacInkRule() }
        .onAppear { focused = true; text = bridge.findText }
        .onChange(of: text) { _, t in bridge.findText = t }
    }
}

/// A thin line of the brand's colour across the top while the page loads.
struct MacProgressLine: View {
    let progress: Double
    let loading: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        GeometryReader { g in
            Capsule()
                .fill(LinearGradient(colors: [KitTheme.accent.opacity(0.55), KitTheme.accent], startPoint: .leading, endPoint: .trailing))
                .frame(width: max(0, g.size.width * min(1, max(0.06, progress))), height: 2)
                .opacity(loading ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: progress)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: loading)
        }
        .frame(height: 2).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The page could not be reached: why, and the way back (it retries on its own when the connection returns).
struct MacUnreachable: View {
    let failure: MacWebFailure
    let online: Bool
    let retry: () -> Void
    let openBrowser: () -> Void

    var body: some View {
        ZStack {
            KitBackdrop()
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(KitTheme.accent.opacity(0.12)).frame(width: 84, height: 84)
                    Image(systemName: failure == .offline ? "wifi.slash" : "exclamationmark.icloud")
                        .font(.system(size: 32, weight: .light)).foregroundStyle(KitTheme.accent)
                }
                .accessibilityHidden(true)
                Text(say("تعذّر الوصول إلى أكاديمك", "Can't reach AcademicOS"))
                    .font(.system(size: 21, weight: .bold, design: .serif)).foregroundStyle(KitTheme.textPrimary)
                Text(failure == .offline
                     ? say("لا يوجد اتصال بالإنترنت. سنعيد المحاولة تلقائياً فور عودته.", "You're offline. We'll try again as soon as the connection is back.")
                     : say("حدث خطأ أثناء تحميل الصفحة. أعد المحاولة بعد قليل.", "Something went wrong loading the page. Try again in a moment."))
                    .font(.system(size: 13)).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button(say("إعادة المحاولة", "Try again"), action: retry)
                        .buttonStyle(.borderedProminent).tint(KitTheme.brand).keyboardShortcut(.defaultAction)
                    Button(say("فتح في المتصفح", "Open in browser"), action: openBrowser).buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .padding(34)
            .frame(maxWidth: 460)
            .kitCard(padding: 0)
            .padding(24)
        }
    }
}

/// A short line at the bottom of the window: a download under way, saved (Quick Look / Finder), or failed.
struct MacToastView: View {
    let toast: MacToast
    @ObservedObject var bridge: MacWebHost

    var body: some View {
        HStack(spacing: 10) {
            switch toast.kind {
            case .downloading(let name):
                ProgressView().controlSize(.small)
                Text(say("جارٍ تنزيل «\(name)»…", "Downloading “\(name)”…")).lineLimit(1)
            case .downloaded(let url):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(KitTheme.success).accessibilityHidden(true)
                Text(say("حُفظ «\(url.lastPathComponent)»", "Saved “\(url.lastPathComponent)”")).lineLimit(1)
                Button(say("معاينة", "Quick Look")) { bridge.preview = url; bridge.toast = nil }
                    .buttonStyle(.link).keyboardShortcut(" ", modifiers: [])
                Button(say("إظهار في Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]); bridge.toast = nil }
                    .buttonStyle(.link)
            case .failed(let text):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(KitTheme.warning).accessibilityHidden(true)
                Text(text).lineLimit(2)
            case .info(let text):
                Image(systemName: "info.circle.fill").foregroundStyle(KitTheme.info).accessibilityHidden(true)
                Text(text).lineLimit(2)
            }
            Button { bridge.toast = nil } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                .buttonStyle(.plain).foregroundStyle(KitTheme.textSecondary).accessibilityLabel(say("إغلاق", "Close"))
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(KitTheme.textPrimary)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(KitTheme.separator, lineWidth: 0.6))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .task(id: toast.id) {
            if case .downloading = toast.kind { return }
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if !Task.isCancelled, bridge.toast?.id == toast.id { bridge.toast = nil }
        }
        .accessibilityElement(children: .contain)
    }
}

/// While files are dragged over the window.
struct MacDropHalo: View {
    let english: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(KitTheme.accent, style: StrokeStyle(lineWidth: 2.5, dash: [9, 6]))
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(KitTheme.accent.opacity(0.06)))
                .padding(10)
            Label(english ? "Drop to upload" : "أفلت الملفات لرفعها", systemImage: "arrow.down.doc.fill")
                .font(.system(size: 15, weight: .semibold))
                .padding(.horizontal, 18).padding(.vertical, 11)
                .background(.regularMaterial, in: Capsule())
                .foregroundStyle(KitTheme.accent)
        }
        .accessibilityHidden(true)
    }
}

/// Holds the window until the page has drawn (one calm frame, no second logo animation).
struct MacCurtain: View {
    let english: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turn = false
    var body: some View {
        ZStack {
            KitTheme.background
            RadialGradient(colors: [KitTheme.accent.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 420)
            VStack(spacing: 20) {
                ZStack {
                    Circle().stroke(KitTheme.accent.opacity(0.15), lineWidth: 2).frame(width: 124, height: 124)
                    Circle().trim(from: 0, to: reduceMotion ? 0.3 : 0.22)
                        .stroke(KitTheme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .frame(width: 124, height: 124)
                        .rotationEffect(.degrees(turn ? 360 : 0))
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable().interpolation(.high).scaledToFit().frame(width: 86, height: 86)
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 7)
                }
                VStack(spacing: 4) {
                    Text(english ? "AcademicOS" : ShellBrand.name).font(.system(size: 23, weight: .bold, design: .serif)).foregroundStyle(KitTheme.textPrimary)
                    Text(english ? "Preparing your workspace…" : "جارٍ تجهيز مساحتك…").font(.system(size: 12.5)).foregroundStyle(KitTheme.textSecondary)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { turn = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(english ? "Loading AcademicOS" : "جارٍ تجهيز أكاديمك")
    }
}
