import AppKit
import SwiftUI
import CoreSpotlight

// MARK: - أكاديمك / AcademicOS for macOS
//
// One window: the account's destinations in a sidebar, the native screens where the app has them (the same SwiftUI
// screens and logic as iPhone and iPad, compiled from apple/ios/App/App), and the site's own pages for everything else
// (sign-in, uploads, assignments, exams), in the same window. Arabic or English, as the page is.

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    /// One window, one web session: closing it ends the app (the session stays in the system WebKit store).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}

@main
struct AcademicOSMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate
    @StateObject private var model: ShellModel
    @StateObject private var menuStatus = MacMenuStatus.shared
    @State private var showsMenuBarStatus = UserDefaults.standard.object(forKey: MacMenuStatus.key) as? Bool ?? true

    init() {
        // The kit's identity (colours, address, the request bridge) before anything draws.
        _ = AcademicNative.shared
        _model = StateObject(wrappedValue: ShellModel.shared)
        // The morning brief's words come from the app's data (the last known, when the app has not run since).
        AssistantBriefCenter.shared.source = AcademicAssistant.shared
    }

    var body: some Scene {
        // `Window`, not `WindowGroup`: one web session, one window, so ⌘N can never open a blank second one.
        Window(ShellBrand.name, id: "main") {
            MacRoot(model: model, bridge: model.bridge)
                .frame(minWidth: 960, minHeight: 620)
                .onContinueUserActivity(CSSearchableItemActionType) { AcademicCompanion.shared.handle(activity: $0) }
        }
        .defaultSize(width: 1320, height: 860)
        .windowToolbarStyle(.unified)
        .commands { AcademicCommands(model: model, bridge: model.bridge) }

        Settings {
            MacSettingsView(model: model, bridge: model.bridge, showsMenuBarStatus: $showsMenuBarStatus)
        }

        // What needs the person, in the menu bar, while the app runs.
        MenuBarExtra(isInserted: $showsMenuBarStatus) {
            MacMenuBarPanel(status: menuStatus, model: model)
        } label: {
            MacMenuBarLabel(status: menuStatus)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Menu bar

struct AcademicCommands: Commands {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost

    private func t(_ ar: String, _ en: String) -> String { model.english ? en : ar }

    var body: some Commands {
        SidebarCommands()
        ToolbarCommands()

        CommandGroup(replacing: .newItem) {
            Button(t("رفع ملفات إلى الصفحة…", "Upload Files to the Page…")) { chooseFilesToUpload() }
                .keyboardShortcut("o", modifiers: .command)
                .disabled(bridge.failure != nil)
        }

        CommandGroup(replacing: .printItem) {
            Button(t("طباعة…", "Print…")) { bridge.printPage() }
                .keyboardShortcut("p", modifiers: .command)
        }

        CommandGroup(after: .textEditing) {
            Button(t("بحث سريع", "Quick Search")) { model.canSearch ? model.openSearch() : (bridge.findBarVisible = true) }
                .keyboardShortcut("f", modifiers: .command)
            Button(t("البحث في الصفحة", "Find in Page")) { bridge.findBarVisible = true }
                .keyboardShortcut("f", modifiers: [.command, .option])
            Button(t("النتيجة التالية", "Find Next")) { bridge.find(bridge.findText) }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(bridge.findText.isEmpty)
            Button(t("النتيجة السابقة", "Find Previous")) { bridge.find(bridge.findText, backwards: true) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(bridge.findText.isEmpty)
        }

        CommandGroup(before: .sidebar) {
            Button(t("تحديث", "Reload")) { bridge.reload() }
                .keyboardShortcut("r", modifiers: .command)
            Divider()
            Button(t("تكبير", "Zoom In")) { bridge.zoom(0.1) }.keyboardShortcut("+", modifiers: .command)
            Button(t("تصغير", "Zoom Out")) { bridge.zoom(-0.1) }.keyboardShortcut("-", modifiers: .command)
            Button(t("الحجم الفعلي", "Actual Size")) { bridge.zoom(nil) }.keyboardShortcut("0", modifiers: .command)
            Divider()
        }

        CommandMenu(ShellText.goMenu) {
            ForEach(Array(model.destinations.prefix(9).enumerated()), id: \.element.id) { index, item in
                if let key = MacShortcuts.digit(forIndex: index) {
                    Button(item.label) { model.choose(item.id) }
                        .keyboardShortcut(KeyEquivalent(key), modifiers: .command)
                }
            }
            if model.destinations.count > 9 {
                Menu(t("وجهات أخرى", "More")) {
                    ForEach(model.destinations.dropFirst(9)) { item in Button(item.label) { model.choose(item.id) } }
                }
            }
            if !model.destinations.isEmpty { Divider() }
            Button(t("السابق", "Back")) { bridge.goBack() }
                .keyboardShortcut("[", modifiers: .command).disabled(!bridge.canGoBack)
            Button(t("التالي", "Forward")) { bridge.goForward() }
                .keyboardShortcut("]", modifiers: .command).disabled(!bridge.canGoForward)
            Button(t("الصفحة الرئيسية", "Home")) { bridge.goHome() }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            Divider()
            Button(t("المساعد…", "Assistant…")) { model.choose(ShellScript.assistantID) }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(!model.signedIn)
            Button(ShellText.account) { model.choose(ShellScript.accountID) }
                .keyboardShortcut("a", modifiers: [.command, .shift])
                .disabled(!model.signedIn)
            Button(t("فتح الصفحة في المتصفح", "Open Page in Browser")) { bridge.openInBrowser() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .help) {
            Button(t("موقع أكاديمك", "AcademicOS Website")) { NSWorkspace.shared.open(AcademicConfig.baseURL) }
        }
    }

    /// ⌘O: the Mac open panel; the chosen files go to the page's own upload field.
    private func chooseFilesToUpload() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = t("رفع", "Upload")
        panel.message = t("اختر الملفات التي تريد رفعها إلى الصفحة المفتوحة", "Choose the files to upload to the open page")
        let done: (NSApplication.ModalResponse) -> Void = { r in if r == .OK { bridge.deliverDroppedFiles(panel.urls) } }
        if let window = bridge.webView?.window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }
}

// MARK: - Settings (⌘,)

struct MacSettingsView: View {
    @ObservedObject var model: ShellModel
    @ObservedObject var bridge: MacWebHost
    @Binding var showsMenuBarStatus: Bool

    private func t(_ ar: String, _ en: String) -> String { model.english ? en : ar }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Toggle(t("إظهار ما يحتاجك في شريط القوائم", "Show what needs you in the menu bar"), isOn: $showsMenuBarStatus)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                AssistantBriefControls(english: model.english)
                Text(AcademicBriefFooter.note(english: model.english))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .task { await AssistantBriefCenter.shared.readPermission() }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                Text(t("المظهر", "Appearance")).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 12) {
                    MacThemeCard(title: t("تلقائي", "Auto"), caption: t("يتبع النظام", "Follows macOS"), mode: "auto", model: model)
                    MacThemeCard(title: t("نهاري", "Light"), caption: t("فاتح دائماً", "Always light"), mode: "light", model: model)
                    MacThemeCard(title: t("ليلي", "Dark"), caption: t("داكن دائماً", "Always dark"), mode: "dark", model: model)
                }
                Text(t("الاختيار نفسه الذي في قائمة الحساب في الموقع، فيبقى التطبيق والموقع متطابقين.",
                       "The same choice as the account menu on the site, so the app and the site always agree."))
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text(t("اللغة", "Language")).font(.system(size: 13, weight: .semibold))
                Text(t("يتبع التطبيق لغة الموقع (العربية أو الإنجليزية). غيّرها من مفتاح اللغة في الصفحة.",
                       "The app follows the site's language (Arabic or English). Change it with the language switch on the page."))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(t("الملفات", "Files")).font(.system(size: 13, weight: .semibold))
                Text(t("التنزيلات تُحفظ حيث تختار (مجلد التنزيلات افتراضياً) وتُعاين بـ Quick Look. اسحب الملفات إلى النافذة أو اضغط ⌘O لرفعها.",
                       "Downloads are saved where you choose (Downloads by default) and open in Quick Look. Drag files onto the window or press ⌘O to upload."))
                    .font(.system(size: 11.5)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("\(model.english ? "AcademicOS" : ShellBrand.name) \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(24)
        .frame(width: 470)
        .tint(KitTheme.accent)
        .environment(\.layoutDirection, model.direction)
        .environment(\.locale, AcademicLocale.locale(english: model.english))
        .onChange(of: showsMenuBarStatus) { value in
            UserDefaults.standard.set(value, forKey: MacMenuStatus.key)
        }
    }
}

/// A small picture of the window in each appearance, in the page's own paper and night colours.
struct MacThemeCard: View {
    let title: String
    let caption: String
    let mode: String
    @ObservedObject var model: ShellModel
    @State private var hovering = false

    private var selected: Bool { model.themePref == mode }

    private func preview(dark: Bool) -> some View {
        let paper = Color(kitHex: dark ? "#0F1220" : "#EDF0F6")
        let side = Color(kitHex: dark ? "#161A2E" : "#E6EAF3")
        let ink = Color(kitHex: dark ? "#A6B6F7" : "#23346B")
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Circle().fill(ink).frame(width: 7, height: 7)
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(ink.opacity(i == 0 ? 0.55 : 0.2)).frame(width: i == 1 ? 18 : 24, height: 3)
                }
            }
            .padding(7).frame(maxHeight: .infinity, alignment: .top).background(side)
            VStack(alignment: .leading, spacing: 5) {
                Capsule().fill(ink).frame(width: 30, height: 4)
                RoundedRectangle(cornerRadius: 3).fill(ink.opacity(0.12)).frame(height: 16)
                RoundedRectangle(cornerRadius: 3).fill(ink.opacity(0.08)).frame(height: 10)
            }
            .padding(7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(paper)
    }

    var body: some View {
        Button { model.chooseTheme(mode) } label: {
            VStack(spacing: 7) {
                Group {
                    if mode == "auto" {
                        ZStack {
                            preview(dark: false)
                            preview(dark: true).mask(alignment: .trailing) {
                                GeometryReader { g in Rectangle().frame(width: g.size.width / 2).frame(maxWidth: .infinity, alignment: .trailing) }
                            }
                        }
                    } else {
                        preview(dark: mode == "dark")
                    }
                }
                .frame(width: 120, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? KitTheme.accent : Color.primary.opacity(hovering ? 0.3 : 0.14), lineWidth: selected ? 2 : 1))
                .shadow(color: .black.opacity(hovering ? 0.16 : 0.08), radius: hovering ? 8 : 4, y: 2)
                VStack(spacing: 1) {
                    Text(title).font(.system(size: 12, weight: selected ? .semibold : .regular))
                    Text(caption).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(title), \(caption)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
