import SwiftUI

// MARK: - الإشعارات (the decision center)

struct NotificationsScreen: View {
    @ObservedObject private var data = NoticesData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en
    @State private var view: APNotices.View = .attention
    @State private var showPrefs = false

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        APStack {
            APLoadable(resource: data.feed, retry: { Task { await data.load(force: true) } }) { feed in
                content(APNotices.merge(feed, english: en))
            }
            .navigationTitle(t("ما يحتاج انتباهك", "Needs attention"))
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { Task { await data.readAll() } } label: { Image(systemName: "checkmark.circle") }
                        .disabled(unreadStored == 0 || data.busy.contains("all"))
                        .accessibilityLabel(t("قراءة الكل", "Mark all read"))
                    Button { showPrefs = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel(t("إيقاعك", "Your rhythm"))
                }
                APMenu(screen: .notifications) { Task { await data.load(force: true) } }
            }
        }
        .task { await data.load() }
        .sheet(isPresented: $showPrefs) { PreferencesSheet().environment(\.apEnglish, en).environment(\.layoutDirection, en ? .leftToRight : .rightToLeft) }
    }

    private var unreadStored: Int { data.feed.value?.records.filter { ($0.readAt ?? "").isEmpty }.count ?? 0 }

    @ViewBuilder
    private func content(_ all: [APNotice]) -> some View {
        let counts = APNotices.counts(all)
        let shown = APNotices.filter(all, view: view)
        List {
            Group {
                summary(counts).kitReveal()
                filterBar(counts)
                if let e = data.actionError { APBanner(message: e) { data.actionError = nil } }
            }
            .listRowInsets(EdgeInsets(top: 6, leading: KitTheme.Space.l, bottom: 6, trailing: KitTheme.Space.l))
            .listRowBackground(Color.clear).listRowSeparator(.hidden)

            if shown.isEmpty {
                APEmptyState(symbol: view == .unread ? "tray" : "checkmark.seal", title: t("كل شيء تحت السيطرة", "Everything is under control"),
                             message: t("لا يوجد ما يحتاج انتباهك في هذا العرض.", "Nothing needs your attention in this view."), tint: KitTheme.success)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, n in
                    NoticeCard(notice: n)
                        .kitReveal(delay: min(Double(i), 6) * 0.04)
                        .listRowInsets(EdgeInsets(top: 6, leading: KitTheme.Space.l, bottom: 6, trailing: KitTheme.Space.l))
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            if n.persisted && !n.read {
                                Button { Task { await data.perform(.read, on: n) } } label: { Label(t("تمت القراءة", "Mark read"), systemImage: "checkmark") }.tint(KitTheme.success)
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if n.persisted {
                                Button(role: .destructive) { Task { await data.perform(.archive, on: n) } } label: { Label(t("أرشفة", "Archive"), systemImage: "archivebox") }
                                Button { Task { await data.perform(.snooze, on: n) } } label: { Label(t("غدًا", "Tomorrow"), systemImage: "clock") }.tint(KitTheme.info)
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable { await data.load(force: true) }
        .apReadable(900)
    }

    // The three rings of the page: what needs a decision, what is unread, what is calm.
    private func summary(_ c: APNotices.Counts) -> some View {
        let total = Double(max(1, c.total))
        return APHero {
            VStack(alignment: .leading, spacing: KitTheme.Space.m) {
                Text(t("مركز القرار", "Decision center")).font(.caption.weight(.semibold)).foregroundStyle(Color.white.opacity(0.72))
                Text(t("الأهم أولًا، مع إجراء مباشر وتأجيل هادئ.", "Most important first, with direct action and quiet snoozing."))
                    .font(.subheadline).foregroundStyle(Color.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                APAdaptiveRow(spacing: 14) {
                    ringTile(value: c.attention, of: total, tint: Color(kitHex: "#F0829A"), symbol: "exclamationmark.shield.fill", caption: t("يحتاج قرارًا", "Needs a decision"))
                    ringTile(value: c.unread, of: total, tint: Color(kitHex: "#A6B6F7"), symbol: "bell.fill", caption: t("غير مقروء", "Unread"))
                    ringTile(value: c.calm, of: total, tint: Color(kitHex: "#8FCCA0"), symbol: "checkmark.circle.fill", caption: t("هادئ الآن", "Calm now"))
                }
            }
        }
    }

    private func ringTile(value: Int, of total: Double, tint: Color, symbol: String, caption: String) -> some View {
        VStack(spacing: 6) {
            APRing(value: Double(value) / total, tint: tint, track: .white.opacity(0.2), lineWidth: 5, size: 54, label: APText.number(value))
            Label(caption, systemImage: symbol).labelStyle(.titleOnly).font(.caption).foregroundStyle(Color.white.opacity(0.85)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(caption): \(value)")
    }

    private func filterBar(_ c: APNotices.Counts) -> some View {
        Picker(t("تصفية التنبيهات", "Filter notifications"), selection: $view.animation(KitMotion.quick)) {
            ForEach(APNotices.View.allCases) { v in
                let n = v == .attention ? c.attention : v == .unread ? c.unread : c.total
                Text(verbatim: "\(v.title(english: en)) \(APText.number(n))").tag(v)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: view) { _ in KitHaptics.select() }
    }
}

struct NoticeCard: View {
    let notice: APNotice
    @ObservedObject private var data = NoticesData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        let tone = notice.priority.color
        let busy = data.busy.contains(notice.id)
        HStack(alignment: .top, spacing: 12) {
            ZStack(alignment: .topTrailing) {
                APGlyph(symbol: notice.priority == .critical ? "exclamationmark.shield.fill" : notice.date != nil ? "calendar.badge.clock" : "bell.fill", tint: tone, size: 42)
                if !notice.read {
                    Circle().fill(KitTheme.danger).frame(width: 10, height: 10).overlay(Circle().strokeBorder(KitTheme.surface, lineWidth: 2)).offset(x: 3, y: -3)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(apIso(notice.title)).font(.subheadline.weight(.semibold)).foregroundStyle(KitTheme.textPrimary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    KitChip(text: notice.priority.label(english: en), tint: tone)
                    // The page's quiet «مقروء» tag on a card already read.
                    if notice.read { Text(t("مقروء", "Read")).font(.caption).foregroundStyle(KitTheme.textSecondary) }
                }
                if !notice.detail.isEmpty {
                    Text(apIso(APText.clean(notice.detail))).font(.footnote).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                if let d = notice.date, let date = APDate.parse(d) {
                    Text(verbatim: AcademicLocale.format(date, english: en, "d MMM yyyy HH:mm")).font(.caption.monospacedDigit()).foregroundStyle(KitTheme.textSecondary)
                }
                actions(busy: busy)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard()
        .opacity(notice.read ? 0.72 : 1)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func actions(busy: Bool) -> some View {
        HStack(spacing: 8) {
            if let target = APNotices.safeTarget(notice.targetPath) {
                Button { native.openInPage(target) } label: {
                    Label(t("افتح الإجراء", "Open action"), systemImage: "arrow.forward").font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderedProminent).tint(KitTheme.brand).controlSize(.small)
            }
            if notice.persisted {
                Menu {
                    if !notice.read { Button { Task { await data.perform(.read, on: notice) } } label: { Label(t("تمت القراءة", "Mark read"), systemImage: "checkmark") } }
                    Button { Task { await data.perform(.snooze, on: notice) } } label: { Label(t("غدًا", "Tomorrow"), systemImage: "clock") }
                    Button(role: .destructive) { Task { await data.perform(.archive, on: notice) } } label: { Label(t("أرشفة", "Archive"), systemImage: "archivebox") }
                } label: {
                    Image(systemName: "ellipsis").font(.footnote.weight(.bold)).frame(width: 30, height: 26)
                }
                .menuStyle(.borderlessButton)
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(busy)
                .accessibilityLabel(t("إجراءات", "Actions"))
            }
            if busy { ProgressView().controlSize(.small) }
        }
        .padding(.top, 2)
    }
}

// MARK: - Your rhythm (preferences)

struct PreferencesSheet: View {
    @ObservedObject private var data = NoticesData.shared
    @Environment(\.apEnglish) private var en
    @Environment(\.dismiss) private var dismiss

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(t("قلّل المقاطعات من دون أن يفوتك الحرج.", "Reduce interruptions without missing the critical ones.")).font(.footnote).foregroundStyle(KitTheme.textSecondary)
                    if let e = data.prefsError { APBanner(message: e) { data.prefsError = nil }.listRowInsets(EdgeInsets()) }
                }
                Section(t("القنوات", "Channels")) {
                    toggle(t("البريد", "Email"), on: data.prefs.email) { v in await data.savePrefs(APPrefsPatch.body(email: v)) { $0.email = v } }
                    toggle(t("إشعارات فورية", "Push"), on: data.prefs.push) { v in await data.savePrefs(APPrefsPatch.body(push: v)) { $0.push = v } }
                    toggle(t("رسالة نصية للحرج فقط", "SMS for critical only"), on: data.prefs.smsCriticalOnly) { v in await data.savePrefs(APPrefsPatch.body(smsCriticalOnly: v)) { $0.smsCriticalOnly = v } }
                }
                Section(t("التجميع", "Digest")) {
                    Picker(t("التجميع", "Digest"), selection: Binding(get: { data.prefs.digest }, set: { v in Task { await data.savePrefs(APPrefsPatch.body(digest: v)) { $0.digest = v } } })) {
                        Text(t("فوري", "Real-time")).tag("realtime")
                        Text(t("ملخص يومي", "Daily summary")).tag("daily")
                        Text(t("ملخص أسبوعي", "Weekly summary")).tag("weekly")
                    }
                    .pickerStyle(.inline).labelsHidden()
                }
                Section {
                    toggle("\(t("وقت هدوء", "Quiet hours")) \(data.prefs.quietHours.start)–\(data.prefs.quietHours.end)", on: data.prefs.quietHours.enabled) { v in
                        var q = data.prefs.quietHours; q.enabled = v
                        await data.savePrefs(APPrefsPatch.body(quiet: q)) { $0.quietHours.enabled = v }
                    }
                }
                Section {
                    Button { dismiss(); AcademicNative.shared.forceWeb("/app/notifications") } label: {
                        Label(t("تفعيل التنبيهات على هذا الجهاز (في الصفحة)", "Turn on notifications for this device (on the page)"), systemImage: "bell.badge")
                    }
                } footer: { Text(t("إذن النظام للتنبيهات يُطلب من الصفحة نفسها.", "The system permission for notifications is asked by the page itself.")) }
            }
            .navigationTitle(t("إيقاعك، لا إيقاع النظام", "Your rhythm, not the system's"))
            .apInlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("تم", "Done")) { dismiss() } } }
            .task { await data.loadPrefs() }
        }
        .presentationDetents([.large])
        .apSheetSize()
    }

    private func toggle(_ title: String, on: Bool, _ set: @escaping (Bool) async -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { on }, set: { v in Task { await set(v) } }))
            .tint(KitTheme.accent)
    }
}
