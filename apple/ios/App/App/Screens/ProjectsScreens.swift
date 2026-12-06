import SwiftUI

// MARK: - المشاريع (the student's projects)

struct ProjectsScreen: View {
    @ObservedObject private var data = ProjectsData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var filter: APProjectFilter = .all
    @State private var query = ""

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        APStack {
            APLoadable(resource: data.list, retry: { Task { await data.load(force: true) } }) { value in
                content(value.projects)
            }
            .navigationTitle(t("المشاريع", "Projects"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { native.openInPage("/app/upload") } label: { Image(systemName: "plus.circle.fill") }
                        .keyboardShortcut("n", modifiers: .command)
                        .accessibilityLabel(t("تكليف جديد", "New assignment"))
                }
                APMenu(screen: .projects) { Task { await data.load(force: true) } }
            }
            .searchable(text: $query, prompt: t("ابحث في مشاريعك", "Search your projects"))
        }
        .task { await data.load() }
    }

    @ViewBuilder
    private func content(_ all: [APProject]) -> some View {
        let shown = APProjects.visible(all, filter: filter, query: query)
        let summary = APProjects.summary(all)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: KitTheme.Space.l) {
                if !all.isEmpty { hero(summary, total: all.count).kitReveal() }
                if !all.isEmpty { filterBar(all) }
                if shown.isEmpty {
                    APEmptyState(symbol: all.isEmpty ? "folder.badge.plus" : "magnifyingglass",
                                 title: all.isEmpty ? t("لا توجد مشاريع هنا", "No projects here") : t("لا نتائج", "No results"),
                                 message: all.isEmpty ? t("غيّر الفلتر أو ابدأ بتحليل تكليف جديد.", "Change the filter or start by analyzing a new assignment.")
                                                      : t("جرّب فلتراً آخر أو كلمة أخرى.", "Try another filter or another word."),
                                 actionTitle: all.isEmpty ? t("تكليف جديد", "New assignment") : nil,
                                 action: all.isEmpty ? { native.openInPage("/app/upload") } : nil)
                } else {
                    let columns = sizeClass == .regular ? [GridItem(.adaptive(minimum: 340), spacing: KitTheme.Space.m, alignment: .top)] : [GridItem(.flexible())]
                    LazyVGrid(columns: columns, spacing: KitTheme.Space.m) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, p in
                            ProjectCard(project: p)
                                .kitReveal(delay: min(Double(i), 8) * 0.04)
                                .apScrollFade()
                        }
                    }
                }
            }
            .padding(KitTheme.Space.l)
            .apReadable(1100)
        }
        .refreshable { await data.load(force: true) }
        .scrollDismissesKeyboard(.interactively)
    }

    private func hero(_ s: APProjects.Summary, total: Int) -> some View {
        APHero {
            VStack(alignment: .leading, spacing: KitTheme.Space.m) {
                HStack(alignment: .center, spacing: KitTheme.Space.m) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t("العمل الأكاديمي", "Academic work")).font(.caption.weight(.semibold)).foregroundStyle(Color.white.opacity(0.72))
                        Text(s.active == 0 ? t("كل مشاريعك مكتملة", "All your projects are done") : t("متوسط تقدّم مشاريعك النشطة", "Average progress of your active projects"))
                            .font(.headline).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    APRing(value: s.active == 0 ? 1 : Double(s.average) / 100, tint: .white, track: .white.opacity(0.22), lineWidth: 7, size: 68,
                           label: s.active == 0 ? "✓" : APText.percent(s.average, english: en))
                }
                APAdaptiveRow {
                    APStatTile(symbol: "bolt.fill", value: APText.number(s.active), caption: t("نشطة", "Active"), onHero: true)
                    APStatTile(symbol: "clock.badge.exclamationmark", value: APText.number(s.dueSoon), caption: t("موعدها خلال أسبوع", "Due within a week"), onHero: true)
                    APStatTile(symbol: "checkmark.seal.fill", value: APText.number(s.completed), caption: t("مكتملة", "Completed"), onHero: true)
                }
            }
        }
    }

    private func filterBar(_ all: [APProject]) -> some View {
        Picker(t("الفلتر", "Filter"), selection: $filter.animation(KitMotion.quick)) {
            ForEach(APProjectFilter.allCases) { f in
                Text(verbatim: "\(f.title(english: en)) \(APText.number(all.filter(f.matches).count))").tag(f)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: filter) { _ in KitHaptics.select() }
    }
}

struct ProjectCard: View {
    let project: APProject
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: Double = 0

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        let status = project.statusKind
        let tone = status.tone.color
        Button {
            if let path = AcademicIDs.projectPath(project.id) { native.openInPage(path) }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if !project.course.isEmpty {
                        Text(apIso(project.course)).font(.caption).foregroundStyle(KitTheme.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    KitChip(text: status.label(english: en), tint: tone)
                }
                Text(apIso(project.title)).font(.system(.headline, design: .rounded)).foregroundStyle(KitTheme.textPrimary)
                    .multilineTextAlignment(.leading).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if !project.nextAction.isEmpty {
                    Label { Text(apIso(project.nextAction)).font(.footnote).foregroundStyle(KitTheme.textSecondary).lineLimit(2).multilineTextAlignment(.leading) }
                        icon: { Image(systemName: "arrow.turn.down.right").font(.caption.weight(.bold)).foregroundStyle(KitTheme.accent) }
                }
                progressRow(tone: tone)
                footer
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kitCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(KitPress())
        .onAppear { animateProgress() }
        .onChange(of: project.progress) { _ in animateProgress() }
        .accessibilityElement(children: .combine)
        .accessibilityHint(t("يفتح مساحة المشروع", "Opens the project workspace"))
    }

    private func animateProgress() {
        let v = Double(project.progress) / 100
        if reduceMotion { progress = v } else { withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.1)) { progress = v } }
    }

    private func progressRow(tone: Color) -> some View {
        HStack(spacing: 10) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(KitTheme.separator.opacity(0.7))
                    Capsule().fill(LinearGradient(colors: [tone.opacity(0.75), tone], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(6, g.size.width * progress))
                }
            }
            .frame(height: 8)
            Text(verbatim: APText.percent(project.progress, english: en)).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(KitTheme.textSecondary)
        }
    }

    @ViewBuilder
    private var footer: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            if let d = project.finalDate { DeadlineChip(date: d) }
            if project.group { Label(t("جماعي", "Group"), systemImage: "person.2.fill").font(.caption).foregroundStyle(KitTheme.textSecondary) }
            if type.isAccessibilitySize == false { Spacer(minLength: 0) }
            Image(systemName: "chevron.forward").font(.caption.weight(.bold)).foregroundStyle(KitTheme.textSecondary.opacity(0.7)).accessibilityHidden(true)
        }
    }
}

/// «3 days» in the colour of how close it is: calm far away, warm near, red when late.
struct DeadlineChip: View {
    let date: Date
    var completed = false
    @Environment(\.apEnglish) private var en

    var body: some View {
        let u = APProjects.urgency(for: date)
        let tone: Color = {
            switch u {
            case .overdue: return KitTheme.danger
            case .today, .soon: return KitTheme.warning
            case .week: return KitTheme.info
            case .later: return KitTheme.textSecondary
            }
        }()
        HStack(spacing: 5) {
            Image(systemName: u == .overdue ? "exclamationmark.circle.fill" : "clock").font(.caption2.weight(.bold))
            Text(verbatim: APProjects.urgencyText(u, english: en) + " · " + AcademicLocale.format(date, english: en, "d MMM"))
                .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 9).padding(.vertical, 4)
        .foregroundStyle(tone)
        .background(Capsule().fill(tone.opacity(0.13)))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - التقويم (derived from the projects)

struct CalendarScreen: View {
    @ObservedObject private var data = ProjectsData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en
    @State private var open: Set<String> = []
    @State private var seeded = false

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        APStack {
            APLoadable(resource: data.list, retry: { Task { await data.load(force: true) } }) { value in
                content(value.projects)
            }
            .navigationTitle(t("التقويم", "Calendar"))
            .toolbar { APMenu(screen: .calendar) { Task { await data.load(force: true) } } }
        }
        .task { await data.load() }
    }

    @ViewBuilder
    private func content(_ projects: [APProject]) -> some View {
        let events = APCalendar.events(from: projects, finalLabel: t("التسليم النهائي", "Final submission"))
        let months = APCalendar.months(events)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: KitTheme.Space.m) {
                if events.isEmpty {
                    APEmptyState(symbol: "calendar.badge.clock", title: t("لا توجد مواعيد بعد", "No dates yet"),
                                 message: t("عندما يتعرف محلّل التكليفات على المواعيد النهائية أو المراحل ستظهر هنا تلقائيًا.",
                                            "When the Assignment Compiler detects deadlines or milestones, they will appear here automatically."))
                } else {
                    if let next = APCalendar.next(events) { nextUp(next).kitReveal() }
                    MonthHeat(heat: APCalendar.heat(events)).kitReveal(delay: 0.03)
                    ForEach(Array(months.enumerated()), id: \.element.id) { i, m in
                        MonthCard(month: m, open: open.contains(m.key)) { toggle(m.key) }
                            .kitReveal(delay: min(Double(i), 6) * 0.05)
                    }
                }
            }
            .padding(KitTheme.Space.l)
            .apReadable(900)
        }
        .refreshable { await data.load(force: true) }
        .onAppear { seed(months) }
        .onChange(of: months.count) { _ in seed(months) }
    }

    private func seed(_ months: [APMonth]) {
        guard !seeded, let k = APCalendar.openMonth(months) else { return }
        seeded = true; open = [k]
    }

    private func toggle(_ key: String) {
        KitHaptics.select()
        withAnimation(KitMotion.spring) { if open.contains(key) { open.remove(key) } else { open.insert(key) } }
    }

    private func nextUp(_ e: APEvent) -> some View {
        APHero {
            HStack(alignment: .center, spacing: KitTheme.Space.m) {
                if let d = e.parsed { DateBadge(date: d, onHero: true) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("الموعد القادم", "Next up")).font(.caption.weight(.semibold)).foregroundStyle(Color.white.opacity(0.72))
                    Text(apIso(e.title)).font(.headline).lineLimit(2)
                    Text(apIso(e.subtitle)).font(.footnote).foregroundStyle(Color.white.opacity(0.78)).lineLimit(1)
                }
                Spacer(minLength: 6)
                if let d = e.parsed {
                    Text(verbatim: APProjects.urgencyText(APProjects.urgency(for: d), english: en)).font(.footnote.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Color.white.opacity(0.18)))
                }
            }
        }
        .onTapGesture { if let p = AcademicIDs.projectPath(e.projectId) { native.openInPage(p) } }
        .accessibilityAddTraits(.isButton)
    }
}

/// The page's day-density strip: one row per month, one cell per day, darker where more things fall due.
struct MonthHeat: View {
    let heat: APCalendar.Heat
    @Environment(\.apEnglish) private var en

    var body: some View {
        VStack(alignment: .leading, spacing: KitTheme.Space.m) {
            ForEach(heat.months) { m in
                let label = AcademicLocale.monthTitle(key: m.key, english: en)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(verbatim: label).font(.footnote.weight(.semibold)).foregroundStyle(KitTheme.textPrimary)
                        Text(verbatim: APText.number(m.total)).font(.footnote.monospacedDigit()).foregroundStyle(KitTheme.textSecondary)
                    }
                    HStack(spacing: 2) {
                        ForEach(Array(m.days.enumerated()), id: \.offset) { _, n in cell(n) }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(label): \(m.total)")
            }
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Text(en ? "Less" : "أقل").font(.caption2).foregroundStyle(KitTheme.textSecondary)
                HStack(spacing: 3) { ForEach([0, 30, 55, 80, 100], id: \.self) { v in legendCell(v) } }.environment(\.layoutDirection, .leftToRight)
                Text(en ? "More" : "أكثر").font(.caption2).foregroundStyle(KitTheme.textSecondary)
            }
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard()
    }

    private func cell(_ n: Int) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(APCalendar.heatStrength(n, busiest: heat.busiest).map { KitTheme.accent.opacity($0) } ?? KitTheme.separator.opacity(0.45))
            .frame(maxWidth: .infinity).frame(height: 24)
    }

    private func legendCell(_ v: Int) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(v == 0 ? KitTheme.separator.opacity(0.45) : KitTheme.accent.opacity(Double(25 + Int((Double(v) * 0.65).rounded())) / 100))
            .frame(width: 18, height: 12)
    }
}

struct DateBadge: View {
    let date: Date
    var onHero = false
    @Environment(\.apEnglish) private var en
    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: AcademicLocale.format(date, english: en, "MMM")).font(.caption2.weight(.semibold)).lineLimit(1)
            Text(verbatim: AcademicLocale.format(date, english: en, "d")).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
        }
        .foregroundStyle(onHero ? Color.white : KitTheme.accent)
        .frame(minWidth: 50, minHeight: 52).padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(onHero ? Color.white.opacity(0.16) : KitTheme.accentSoft))
        .accessibilityHidden(true)
    }
}

struct MonthCard: View {
    let month: APMonth
    let open: Bool
    var toggle: () -> Void
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    Image(systemName: "calendar").foregroundStyle(KitTheme.accent).accessibilityHidden(true)
                    Text(verbatim: AcademicLocale.monthTitle(key: month.key, english: en)).font(KitTheme.headline()).foregroundStyle(KitTheme.textPrimary)
                    Spacer(minLength: 6)
                    Text(verbatim: APText.number(month.events.count)).font(.footnote.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 9).padding(.vertical, 3).background(Capsule().fill(KitTheme.accentSoft)).foregroundStyle(KitTheme.accent)
                    Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(KitTheme.textSecondary).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? (en ? "Expanded" : "مفتوح") : (en ? "Collapsed" : "مطوي"))
            if open {
                VStack(spacing: 0) {
                    ForEach(month.events) { e in
                        Divider().overlay(KitTheme.separator.opacity(0.6))
                        EventRow(event: e)
                    }
                }
                .padding(.top, 6)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .kitCard(padding: KitTheme.Space.m)
        .clipped()
    }
}

struct EventRow: View {
    let event: APEvent
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en

    var body: some View {
        Button { if let p = AcademicIDs.projectPath(event.projectId) { native.openInPage(p) } } label: {
            HStack(spacing: 12) {
                if let d = event.parsed { DateBadge(date: d) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(apIso(event.title)).font(.subheadline.weight(.semibold)).foregroundStyle(KitTheme.textPrimary).lineLimit(2).multilineTextAlignment(.leading)
                    Text(apIso(event.subtitle)).font(.footnote).foregroundStyle(KitTheme.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 6)
                if let d = event.parsed {
                    Text(verbatim: AcademicLocale.format(d, english: en, "HH:mm")).font(.caption.monospacedDigit()).foregroundStyle(KitTheme.textSecondary)
                }
                Image(systemName: "chevron.forward").font(.caption.weight(.bold)).foregroundStyle(KitTheme.textSecondary.opacity(0.6)).accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(KitPress())
    }
}
