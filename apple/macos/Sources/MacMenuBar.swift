import AppKit
import SwiftUI

// MARK: - Menu bar: what needs the person now
//
// The same reading the iPhone widget shows (AcademicBriefing, built from the notices the person's own screen merged): how
// many items need them, the unread count and the next deadline's distance. Counts and days only: no project title, grade or
// message. It follows every new reading while the app runs, polls nothing and is held in memory only; signing out empties it.
// Turned off in Settings.

@MainActor
final class MacMenuStatus: ObservableObject {
    static let shared = MacMenuStatus()
    static let key = "mac.menuBarStatus"
    @Published private(set) var briefing: AcademicBriefing?

    func set(_ b: AcademicBriefing?) { if briefing != b { briefing = b } }
}

struct MacMenuBarLabel: View {
    @ObservedObject var status: MacMenuStatus
    var body: some View {
        if let n = AcademicQuickOpen.badge(status.briefing) {
            Label("\(n)", systemImage: "graduationcap").labelStyle(.titleAndIcon).monospacedDigit()
                .accessibilityLabel("AcademicOS: \(n)")
        } else {
            Image(systemName: "graduationcap").accessibilityLabel("AcademicOS")
        }
    }
}

struct MacMenuBarPanel: View {
    @ObservedObject var status: MacMenuStatus
    @ObservedObject var model: ShellModel
    @Environment(\.openWindow) private var openWindow

    private var arabic: Bool { !model.english }
    private func t(_ ar: String, _ en: String) -> String { model.english ? en : ar }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "graduationcap").foregroundStyle(KitTheme.accent)
                Text(t("أكاديمك", "AcademicOS")).font(.headline)
                Spacer()
                if let at = status.briefing?.updatedAt {
                    Text(at.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Locale(identifier: model.english ? "en_US" : "ar_KW@numbers=latn"))))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .help(t("آخر قراءة", "Last reading"))
                }
            }
            if let b = status.briefing, !b.account.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(b.headline).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    if !b.detail.isEmpty { Text(b.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                HStack(spacing: 18) {
                    stat(b.primary, b.primaryLabel)
                    if !b.secondaryLabel.isEmpty { stat(b.secondary, b.secondaryLabel) }
                }
            } else {
                Text(t("افتح التنبيهات في نافذة أكاديمك لتظهر حالتك هنا.", "Open your notifications in the AcademicOS window to see your status here."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack(spacing: 8) {
                Button { show(AcademicQuickOpen.destination(status.briefing)) } label: {
                    Label(AcademicQuickOpen.label(AcademicQuickOpen.notifications, arabic: arabic), systemImage: "bell.badge")
                }
                .buttonStyle(.borderedProminent).tint(KitTheme.accent)
                Button { show(AcademicQuickOpen.calendar) } label: {
                    Label(AcademicQuickOpen.label(AcademicQuickOpen.calendar, arabic: arabic), systemImage: "calendar")
                }
                Spacer()
            }
        }
        .padding(16)
        .frame(width: 320)
        .environment(\.layoutDirection, model.english ? .leftToRight : .rightToLeft)
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: String(n)).font(.title2.weight(.bold).monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    /// Brings the one window forward and opens the section there (ShellModel.open waits for sign-in; the page checks the role).
    private func show(_ id: String) {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        model.open(id)
    }
}
