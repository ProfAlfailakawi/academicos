import SwiftUI

// MARK: - المقررات (the faculty home: pulse, Copilot, courses)

struct CoursesScreen: View {
    @ObservedObject private var data = CoursesData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showCreate = false
    @State private var showAllActions = false

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        APStack {
            APLoadable(resource: data.courses, retry: { Task { await data.load(force: true) } }) { list in
                content(list.courses)
            }
            .navigationTitle(t("المقررات", "Courses"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showCreate = true } label: { Image(systemName: "plus.circle.fill") }
                        .keyboardShortcut("n", modifiers: .command)
                        .accessibilityLabel(t("مقرر جديد", "New course"))
                }
                APMenu(screen: .courses) { Task { await data.load(force: true) } }
            }
        }
        .task { await data.load() }
        .sheet(isPresented: $showCreate) {
            CreateCourseSheet()
                .environment(\.apEnglish, en)
                .environment(\.layoutDirection, en ? .leftToRight : .rightToLeft)
        }
    }

    @ViewBuilder
    private func content(_ courses: [APCourse]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: KitTheme.Space.l) {
                hero(courses).kitReveal()
                if let n = data.notice { APBanner(message: n, tone: data.noticeIsError ? KitTheme.danger : KitTheme.success,
                                                  symbol: data.noticeIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill") { data.notice = nil } }
                if let url = data.latestLink { LinkRow(url: url) }
                if let brief = data.brief.value { pulse(brief).kitReveal(delay: 0.05) }
                CopilotCard().kitReveal(delay: 0.08)
                liteCards.kitReveal(delay: 0.1)
                APSectionHeader(title: t("مقرراتك", "Your courses"), detail: courses.isEmpty ? nil : APText.number(courses.count))
                if courses.isEmpty {
                    APEmptyState(symbol: "books.vertical", title: t("أنشئ أول مقرر خلال دقيقة", "Create your first course in a minute"),
                                 message: t("اختر سياسة الذكاء الاصطناعي، وأنشئ رابط الطلبة، وانتهى الإعداد.", "Pick an AI policy, create the student link, and you are set."),
                                 actionTitle: t("مقرر جديد", "New course")) { showCreate = true }
                } else {
                    let columns = sizeClass == .regular ? [GridItem(.adaptive(minimum: 340), spacing: KitTheme.Space.m, alignment: .top)] : [GridItem(.flexible())]
                    LazyVGrid(columns: columns, spacing: KitTheme.Space.m) {
                        ForEach(Array(courses.enumerated()), id: \.element.id) { i, c in
                            CourseCard(course: c).kitReveal(delay: min(Double(i), 8) * 0.04).apScrollFade()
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

    private func hero(_ courses: [APCourse]) -> some View {
        let active = courses.filter { !$0.isArchived }.count
        return APHero {
            VStack(alignment: .leading, spacing: KitTheme.Space.m) {
                HStack(alignment: .top, spacing: KitTheme.Space.m) {
                    VStack(alignment: .leading, spacing: KitTheme.Space.s) {
                        // The page's eyebrow chip: «مساحة الأستاذ · خفيف لكن ذكي».
                        Label(t("مساحة الأستاذ · خفيف لكن ذكي", "ProfessorOS · light, focused, smart"), systemImage: "graduationcap.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(Color.white.opacity(0.85))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color.white.opacity(0.12), in: Capsule())
                        Text(t("مقرر، سياسة، تكليف، ومتابعة أكاديمية — بدون نظام إدارة تعلّم ثقيل.", "Course, policy, assignment, and academic pulse — without a heavy LMS."))
                            .font(.title3.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                        Text(t("أنشئ المقرر وحدود استخدام الذكاء الاصطناعي، أضف التكليف، ثم دع مساحة الأستاذ يلفت نظرك إلى الفجوات الحقيقية بدل إغراقك بلوحات مراقبة.",
                               "Create the course and AI boundaries, add the assignment, then let ProfessorOS surface real gaps instead of burying you in dashboards."))
                            .font(.footnote).foregroundStyle(Color.white.opacity(0.78)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    // The page's shield tile.
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8))
                        .accessibilityHidden(true)
                }
                // The page's two hero actions: create a course, and drop an assignment into the first course.
                HStack(spacing: 8) {
                    Button { showCreate = true } label: { Label(t("أنشئ مقرراً", "Create course"), systemImage: "plus") }
                        .buttonStyle(.borderedProminent).tint(.white).foregroundStyle(KitTheme.brand)
                    if let first = courses.first, let p = AcademicIDs.coursePath(first.id, newAssignment: true) {
                        Button { native.openInPage(p) } label: { Label(t("إسقاط التكليف", "Assignment Drop"), systemImage: "doc.badge.plus") }
                            .buttonStyle(.bordered).tint(.white)
                    }
                }
                .font(.footnote.weight(.semibold)).controlSize(.small)
                // The page's four figures (courses, assignments, published, confirmed policies in %), two by two.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10, alignment: .top)], alignment: .leading, spacing: 10) {
                    APStatTile(symbol: "books.vertical.fill", value: APText.number(active), caption: t("مقررات نشطة", "Active courses"), onHero: true)
                    if let b = data.brief.value {
                        APStatTile(symbol: "doc.text.fill", value: APText.number(b.assignments), caption: t("تكليفات", "Assignments"), onHero: true)
                        APStatTile(symbol: "paperplane.fill", value: APText.number(b.published), caption: t("منشورة", "Published"), onHero: true)
                        APStatTile(symbol: "checkmark.shield.fill", value: APText.percent(b.policyConfirmed, english: en), caption: t("سياسات مؤكدة", "Confirmed policies"), onHero: true)
                    }
                }
            }
        }
    }

    /// The page's three explainers under the pulse and the Copilot.
    private var liteCards: some View {
        let cards: [(String, String, String)] = [
            ("checkmark.shield.fill", t("منشئ سياسة الذكاء الاصطناعي", "AI Policy Builder"),
             t("اختيارات واضحة تتحول إلى سياسة مطبقة داخل الحلّال والمشروع والمناقشة، لا مجرد نص في صفحة.", "Clear choices become an enforced policy across Solver, projects, and viva — not just text on a page.")),
            ("doc.badge.plus", t("إسقاط التكليف", "Assignment Drop"),
             t("افتح المقرر مباشرة على منشئ التكليف، أضف المطلوب ومعايير التقييم والسياسة ثم افحص الجودة قبل النشر.", "Open the course directly in the assignment builder, add requirements, rubric, and policy, then quality-check before publishing.")),
            ("scope", t("متابعة بلا مراقبة", "Pulse without surveillance"),
             t("نظهر فجوات إعداد المقرر من البيانات الموجودة فعلاً، ولا نخترع نسب كشف الذكاء الاصطناعي أو أداء طلبة غير متاح.", "We surface course setup gaps from data that actually exists, without inventing AI-detection rates or unavailable student performance."))
        ]
        let columns = sizeClass == .regular ? [GridItem(.adaptive(minimum: 220), spacing: KitTheme.Space.m, alignment: .top)] : [GridItem(.flexible())]
        return LazyVGrid(columns: columns, spacing: KitTheme.Space.m) {
            ForEach(cards, id: \.1) { c in
                VStack(alignment: .leading, spacing: KitTheme.Space.s) {
                    APGlyph(symbol: c.0, tint: KitTheme.accent, size: 40)
                    Text(c.1).font(.headline).foregroundStyle(KitTheme.textPrimary)
                    Text(c.2).font(.footnote).foregroundStyle(KitTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .kitCard()
                .accessibilityElement(children: .combine)
            }
        }
    }

    // The pulse: four figures, the attention ring and the top actions (what the page's brief shows).
    private func pulse(_ b: APBrief) -> some View {
        let shown = showAllActions ? b.actions : Array(b.actions.prefix(3))
        return VStack(alignment: .leading, spacing: KitTheme.Space.m) {
            HStack(spacing: KitTheme.Space.m) {
                APGlyph(symbol: "waveform.path.ecg", tint: KitTheme.accent, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("متابعة الصف", "Class Pulse")).font(.caption.weight(.semibold)).foregroundStyle(KitTheme.textSecondary)
                    Text(t("ما الذي يحتاج انتباهك الآن؟", "What needs your attention now?")).font(KitTheme.headline()).foregroundStyle(KitTheme.textPrimary)
                }
                Spacer(minLength: 0)
            }
            // The page's attention ring: one segment per weight, the total inside, a labelled legend beside it.
            HStack(spacing: KitTheme.Space.m) {
                APSegmentRing(segments: b.groups.map { (value: Double($0.count), tint: priorityTint($0.key)) }, size: 58, lineWidth: 7,
                              label: APText.number(b.actions.count))
                if b.actions.isEmpty {
                    Text(t("لا توجد فجوة إعداد ظاهرة الآن.", "No setup gap is visible right now.")).font(.footnote.weight(.semibold)).foregroundStyle(KitTheme.textPrimary)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(b.groups, id: \.key) { g in
                            HStack(spacing: 6) {
                                Circle().fill(priorityTint(g.key)).frame(width: 8, height: 8)
                                Text(APBrief.priorityLabel(g.key, english: en)).font(.footnote.weight(.semibold)).foregroundStyle(KitTheme.textPrimary)
                                Text(verbatim: APText.number(g.count)).font(.footnote.monospacedDigit()).foregroundStyle(KitTheme.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(KitTheme.Space.m)
            .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.m, style: .continuous).strokeBorder(KitTheme.separator, lineWidth: 0.8))
            if !b.actions.isEmpty {
                ForEach(shown) { a in
                    Button { if let p = APNotices.safeTarget(a.path) { native.openInPage(p) } } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(apIso(a.title.isEmpty ? t("إجراء موصى به", "Recommended action") : a.title)).font(.subheadline.weight(.semibold)).foregroundStyle(KitTheme.textPrimary).multilineTextAlignment(.leading)
                                Text(apIso(a.detail.isEmpty ? t("افتح المقرر لمراجعة الفجوة من بياناته الفعلية.", "Open the course to review the gap from its actual data.") : a.detail))
                                    .font(.footnote).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                            // The page's priority word and dot («حرج / مهم / تحسين»).
                            HStack(spacing: 5) {
                                Text(APBrief.priorityLabel(a.priority, english: en)).font(.caption.weight(.semibold))
                                Circle().frame(width: 7, height: 7)
                            }
                            .foregroundStyle(priorityTint(a.priority))
                            Image(systemName: en ? "chevron.right" : "chevron.left").font(.caption.weight(.bold)).foregroundStyle(KitTheme.textSecondary)
                        }
                        .padding(10)
                        .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.s + 2, style: .continuous).strokeBorder(KitTheme.separator, lineWidth: 0.7))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if b.actions.count > 3 {
                    Button(showAllActions ? t("عرض أقل", "Show less") : t("عرض الكل (\(APText.number(b.actions.count)))", "View all (\(APText.number(b.actions.count)))")) {
                        withAnimation(KitMotion.quick) { showAllActions.toggle() }
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard()
    }

    private func priorityTint(_ priority: String) -> Color {
        switch APBrief.priorityKey(priority) {
        case "critical": return KitTheme.danger
        case "important": return KitTheme.warning
        default: return KitTheme.accent
        }
    }
}

struct CourseCard: View {
    let course: APCourse
    @ObservedObject private var data = CoursesData.shared
    @ObservedObject private var native = AcademicNative.shared
    @Environment(\.apEnglish) private var en

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        let busy = data.linkBusy == course.id
        VStack(alignment: .leading, spacing: KitTheme.Space.m) {
            HStack(alignment: .top, spacing: 12) {
                APGlyph(symbol: "graduationcap.fill", tint: KitTheme.accent, size: 42)
                VStack(alignment: .leading, spacing: 4) {
                    Text(apIso(course.display)).font(.headline).foregroundStyle(KitTheme.textPrimary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(apIso("L\(course.policyLevel)" + (course.term.isEmpty ? "" : " · \(course.term)"))).font(.footnote).foregroundStyle(KitTheme.textSecondary)
                }
                Spacer(minLength: 0)
                if course.isArchived { KitChip(text: t("مؤرشف", "Archived"), tint: KitTheme.textSecondary) }
            }
            HStack(spacing: 8) {
                Button { Task { _ = await data.createStudentLink(for: course.id) } } label: {
                    if busy { ProgressView().controlSize(.small) } else { Label(t("رابط الطلبة", "Student link"), systemImage: "link") }
                }
                .buttonStyle(.borderedProminent).tint(KitTheme.brand).controlSize(.small).disabled(busy)
                if let p = AcademicIDs.coursePath(course.id) {
                    Button { native.openInPage(p) } label: { Label(t("افتح", "Open"), systemImage: "arrow.up.forward.app") }.buttonStyle(.bordered).controlSize(.small)
                }
                if let p = AcademicIDs.coursePath(course.id, newAssignment: true) {
                    Button { native.openInPage(p) } label: { Label(t("تكليف", "Assignment"), systemImage: "plus") }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            .font(.footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard()
        .accessibilityElement(children: .contain)
    }
}

struct LinkRow: View {
    let url: URL
    @Environment(\.apEnglish) private var en
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(KitTheme.success)
            Text(en ? "Latest student link (copied)" : "آخر رابط للطلبة (منسوخ)").font(.footnote.weight(.semibold)).foregroundStyle(KitTheme.textPrimary)
            Spacer(minLength: 4)
            Button { APClipboard.copySecret(url.absoluteString); KitHaptics.success() } label: { Image(systemName: "doc.on.doc") }
                .accessibilityLabel(en ? "Copy" : "نسخ")
            ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                .accessibilityLabel(en ? "Share" : "مشاركة")
        }
        .buttonStyle(.bordered).controlSize(.small)
        .kitCard()
    }
}

// MARK: - Teacher Copilot

struct CopilotCard: View {
    @ObservedObject private var data = CoursesData.shared
    @Environment(\.apEnglish) private var en
    @State private var query = ""
    @FocusState private var focused: Bool

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }
    private var prompts: [String] { APCopilotPrompts.prompts(english: en) }

    var body: some View {
        VStack(alignment: .leading, spacing: KitTheme.Space.m) {
            HStack(spacing: KitTheme.Space.m) {
                APGlyph(symbol: "brain", tint: KitTheme.accent, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("مساعد المعلم", "Teacher Copilot")).font(.caption.weight(.semibold)).foregroundStyle(KitTheme.textSecondary)
                    Text(t("اسأله عن مقرراتك الفعلية", "Ask about your actual courses")).font(KitTheme.headline()).foregroundStyle(KitTheme.textPrimary)
                }
            }
            Text(t("يستخدم مقرراتك وتكليفاتك وسياساتك الموجودة فقط؛ إذا لم توجد بيانات طلبة فلن يخترعها.", "It uses only your existing courses, assignments, and policies; if student data is unavailable, it will not invent it."))
                .font(.footnote).foregroundStyle(KitTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            // The page's three prompts, full sentences, so they wrap instead of scrolling sideways.
            VStack(alignment: .leading, spacing: 6) {
                ForEach(prompts, id: \.self) { p in
                    Button { query = p; focused = false; Task { await data.ask(p) } } label: {
                        Text(p).font(.footnote.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(KitTheme.surfaceRaised, in: Capsule())
                    }
                    .buttonStyle(.plain).foregroundStyle(KitTheme.textPrimary)
                    .disabled(data.copilotBusy)
                }
            }
            HStack(spacing: 8) {
                // Not the system's rounded field: at night it is pure black with a placeholder at about 2:1.
                TextField("", text: $query, prompt: Text(t("مثال: أنشئ 5 أسئلة تقيس التطبيق والتحليل بدل الحفظ…", "e.g. Create 5 questions that test application and analysis rather than recall…")).foregroundColor(KitTheme.textSecondary), axis: .vertical)
                    .lineLimit(1...3).focused($focused).textFieldStyle(.plain).foregroundStyle(KitTheme.textPrimary).submitLabel(.send)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(KitTheme.surfaceRaised, in: RoundedRectangle(cornerRadius: KitTheme.Radius.s + 2, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: KitTheme.Radius.s + 2, style: .continuous).strokeBorder(KitTheme.separator, lineWidth: 0.7))
                    .accessibilityLabel(t("اسأل عن مقرراتك", "Ask about your courses"))
                    .onSubmit { Task { await data.ask(query) } }
                Button { focused = false; Task { await data.ask(query) } } label: {
                    if data.copilotBusy { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                }
                .tint(KitTheme.accent)
                .disabled(data.copilotBusy || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(t("إرسال", "Send"))
            }
            if let c = data.copilot {
                VStack(alignment: .leading, spacing: 8) {
                    Label(t("توصية مساحة الأستاذ", "ProfessorOS recommendation"), systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(KitTheme.accent)
                    Text(apIso(c.answer)).font(.subheadline).foregroundStyle(KitTheme.textPrimary).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(c.suggestions.prefix(APCopilotPrompts.maxSuggestions)), id: \.self) { s in
                        Label { Text(apIso(s)).font(.footnote).foregroundStyle(KitTheme.textSecondary) } icon: { Image(systemName: "lightbulb").foregroundStyle(KitTheme.info) }
                    }
                    if let w = c.warnings.first {
                        Label { Text(apIso(w)).font(.footnote).foregroundStyle(KitTheme.warning) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(KitTheme.warning) }
                    }
                }
                .padding(KitTheme.Space.m)
                .background(KitTheme.accent.opacity(0.07), in: RoundedRectangle(cornerRadius: KitTheme.Radius.m, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kitCard()
        .animation(KitMotion.quick, value: data.copilot)
    }
}

// MARK: - New course

struct CreateCourseSheet: View {
    @ObservedObject private var data = CoursesData.shared
    @Environment(\.apEnglish) private var en
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var title = ""
    @State private var term = ""
    @State private var level = 2

    private func t(_ ar: String, _ e: String) -> String { en ? e : ar }

    var body: some View {
        let presets = APPolicyPreset.presets(english: en)
        let preset = presets.first { $0.level == level } ?? presets[1]
        NavigationStack {
            Form {
                Section(t("المقرر", "Course")) {
                    TextField(t("الرمز (مثل CS101)", "Code (e.g. CS101)"), text: $code).apCapitalCharacters().autocorrectionDisabled()
                    TextField(t("العنوان", "Title"), text: $title)
                    TextField(t("الفصل (اختياري)", "Term (optional)"), text: $term)
                }
                Section(t("سياسة الذكاء الاصطناعي", "AI policy")) {
                    ForEach(presets) { p in
                        Button { withAnimation(KitMotion.quick) { level = p.level }; KitHaptics.select() } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: level == p.level ? "largecircle.fill.circle" : "circle").foregroundStyle(level == p.level ? KitTheme.accent : KitTheme.textSecondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(apIso(p.labeledTitle)).font(.subheadline.weight(.semibold)).foregroundStyle(KitTheme.textPrimary)
                                    Text(p.summary).font(.footnote).foregroundStyle(KitTheme.textSecondary).multilineTextAlignment(.leading)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(level == p.level ? .isSelected : [])
                    }
                }
                Section(t("معاينة", "Preview")) {
                    Text(t("المسموح: ", "Allowed: ") + preset.allowed.joined(separator: t("، ", ", "))).font(.footnote)
                    Text(t("الممنوع: ", "Prohibited: ") + preset.prohibited.joined(separator: t("، ", ", "))).font(.footnote).foregroundStyle(KitTheme.textSecondary)
                    if preset.disclosureRequired { Label(t("يلزم إفصاح الطالب", "Student disclosure required"), systemImage: "hand.raised").font(.footnote) }
                }
                if data.noticeIsError, let n = data.notice { Section { APBanner(message: n) { data.notice = nil }.listRowInsets(EdgeInsets()) } }
            }
            .navigationTitle(t("مقرر جديد", "New course"))
            .apInlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("إلغاء", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(data.creating ? t("جارٍ الإنشاء", "Creating") : t("إنشاء", "Create")) {
                        Task { if await data.create(preset: preset, code: code, title: title, term: term) { dismiss() } }
                    }
                    .disabled(!APCourses.canCreate(code: code, title: title) || data.creating)
                }
            }
        }
        .presentationDetents([.large])
        .apSheetSize()
    }
}
