import SwiftUI
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

// MARK: - أكاديمك's assistant: the cards, the changes after «تأكيد», and the brief's words (iPhone, iPad and Mac)
//
// Every card is built here from the app's own data (the same merged notices the widget, Spotlight and the Live Activity
// read, the projects list, the brief's settings): never from model text. Opening a place goes through the shell's own
// validated paths (a destination the page published, or a route built from safe ids). A change runs only from
// `perform`, which the sheet calls after «تأكيد». Nothing is spoken.

@MainActor
final class AcademicAssistant: ObservableObject, AssistantHost, AssistantBriefSource {
    static let shared = AcademicAssistant()
    typealias C = AcademicAssistantCatalog

    /// The sheet is on screen.
    @Published var shown = false

    private var native: AcademicNative { AcademicNative.shared }
    private var shell: ShellModel { ShellModel.shared }
    var english: Bool { native.english }
    private func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    /// ⌘K, «المساعد» in «المزيد» or the sidebar, Siri and Shortcuts, the Control: the sheet opens once someone is signed in.
    func present() { shell.whenSignedIn { self.shown = true } }

    /// Signed out or another account: the sheet closes and the brief forgets the last person.
    func forget() {
        shown = false
        AcademicBrief.clear()
        AssistantBriefCenter.shared.forget()
    }

    // MARK: The allow-list for now

    func actions() -> [AssistantAction] {
        C.actions(C.Context(destinations: shell.destinations.map(\.id), canSearch: shell.canSearch, liveShowing: liveShowing,
                            briefOn: AssistantBriefCenter.shared.settings.enabled, unread: unread))
    }

    func destinations() -> [AssistantDestination] {
        shell.destinations.map { AssistantDestination(id: $0.id, label: $0.label) }
    }

    private func has(_ id: String) -> Bool { shell.destinations.contains { $0.id == id } }
    private var feed: APNoticeFeed? { NoticesData.shared.feed.value }
    private var unread: Int { feed?.records.filter { ($0.readAt ?? "").isEmpty }.count ?? native.unread }

    private var liveShowing: Bool {
        #if canImport(ActivityKit) && os(iOS)
        if #available(iOS 16.2, *) { return Activity<AcademicLiveAttributes>.activities.contains { $0.activityState == .active } }
        #endif
        return false
    }

    // MARK: Data the brief is built from (recorded whenever the notices load)

    /// Called by NoticesData after every reading: the brief's numbers are kept for the next mornings, which are rescheduled.
    func record(feed: APNoticeFeed) {
        guard let account = native.account else { return }
        AcademicBrief.save(AcademicBrief.facts(feed: feed, account: account, english: english))
        if AssistantBriefCenter.shared.settings.enabled { Task { await AssistantBriefCenter.shared.reschedule() } }
    }

    func brief(at fire: Date, first: Bool) -> (title: String, body: String)? {
        guard let facts = AcademicBrief.load(account: native.account) else { return nil }
        // What needs attention changes by the hour: it is said only for the next morning, and only from recent numbers.
        let fresh = first && fire.timeIntervalSince(facts.updatedAt) < 36 * 3600
        return (AcademicBrief.title(english: english), AcademicBrief.compose(facts, at: fire, english: english, withAttention: fresh))
    }

    func refreshForBrief() async {
        guard native.isSignedIn else { return }
        // The page makes the request (its session); in the background it may not answer, and the last data stays.
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in await NoticesData.shared.load(force: true) }
            group.addTask { try? await Task.sleep(nanoseconds: 20_000_000_000) }
            _ = await group.next()
            group.cancelAll()
        }
    }

    // MARK: Cards

    func briefCard() async -> AssistantCard {
        if feed == nil { await NoticesData.shared.load() }
        let now = Date()
        var card = AssistantCard(symbol: "sun.max", title: AcademicBrief.title(english: english), text: "")
        let facts = feed.flatMap { f in native.account.map { AcademicBrief.facts(feed: f, account: $0, english: english, now: now) } }
            ?? AcademicBrief.load(account: native.account)
        card.text = facts.map { AcademicBrief.compose($0, at: now, english: english, withAttention: true) }
            ?? say("لم تصل بيانات اليوم بعد. حاول بعد قليل.", "Today's data has not arrived yet. Try again in a moment.")
        card.rows = upcomingRows(limit: 3, now: now)
        if has(AcademicQuickOpen.calendar) {
            card.links = [AssistantLink(title: say("افتح التقويم", "Open calendar"), target: .destination(AcademicQuickOpen.calendar))]
        }
        return card
    }

    func card(for plan: AssistantPlan) async -> AssistantCard {
        switch plan.action {
        case C.brief: return await briefCard()
        case C.needs: return await needsCard()
        case C.deadlines: return await deadlinesCard()
        case C.projects: return await projectsCard()
        case C.upload:
            return openCard(AcademicQuickOpen.upload, title: say("حلّل واجبًا", "Analyze an assignment"), symbol: "plus.circle",
                            text: say("صفحة إضافة واجب جديد لتحليله. لا يُرفع شيء إلا باختيارك.",
                                      "The page where you add a new assignment for analysis. Nothing is uploaded unless you choose it."))
        case C.search:
            return AssistantCard(symbol: "magnifyingglass", title: say("بحث سريع", "Quick search"),
                                 text: say("ابحث في مشاريعك ومقرراتك وصفحات التطبيق.", "Search your projects, courses and the app's pages."),
                                 links: [AssistantLink(title: say("افتح البحث", "Open search"), target: .search)])
        case C.open:
            guard let id = plan.screen, let d = shell.destinations.first(where: { $0.id == id }) else { return notAllowed() }
            return openCard(id, title: d.label, symbol: d.symbol, text: say("اضغط «افتح» للانتقال إلى \(d.label).", "Tap Open to go to \(d.label)."))
        case C.markRead: return markReadCard()
        case C.hideLive:
            return AssistantCard(symbol: "eye.slash", title: say("إخفاء بطاقة الموعد", "Hide the deadline card"),
                                 text: say("ستختفي بطاقة الموعد القادم من شاشة القفل، ولن تعود لهذا الموعد نفسه.",
                                           "The upcoming deadline card leaves the Lock Screen and won't come back for this deadline."),
                                 confirm: plan)
        case C.briefOn, C.briefTime: return briefOnCard(plan)
        case C.briefOff: return briefOffCard(plan)
        case C.help: return helpCard()
        default: return notAllowed()
        }
    }

    func perform(_ plan: AssistantPlan) async -> AssistantCard {
        switch plan.action {
        case C.markRead:
            await NoticesData.shared.readAll()
            if let error = NoticesData.shared.actionError {
                return AssistantCard(symbol: "exclamationmark.triangle", title: say("لم يكتمل", "Not done"), text: error, tone: .problem)
            }
            Task { await NoticesData.shared.load(force: true) }
            return AssistantCard(symbol: "checkmark.circle", title: say("تم", "Done"),
                                 text: say("كل تنبيهاتك مقروءة الآن.", "All your notifications are read now."), tone: .done)
        case C.hideLive:
            #if canImport(ActivityKit) && os(iOS)
            if #available(iOS 17.0, *) { _ = try? await HideAcademicLiveCardIntent().perform() }
            #endif
            return AssistantCard(symbol: "checkmark.circle", title: say("تم", "Done"),
                                 text: say("أُخفيت بطاقة الموعد من شاشة القفل.", "The deadline card is hidden from the Lock Screen."), tone: .done)
        case C.briefOn, C.briefTime:
            let center = AssistantBriefCenter.shared
            if let h = plan.hour { await center.setTime(hour: h, minute: plan.minute ?? 0) }
            if !center.settings.enabled { await center.setEnabled(true) }
            guard center.settings.enabled else {
                return AssistantCard(symbol: "bell.slash", title: say("التنبيهات متوقفة", "Notifications are off"),
                                     text: say("اسمح لأكاديمك بالتنبيهات من الإعدادات، ثم شغّل ملخص الصباح من «المزيد».",
                                               "Allow notifications for AcademicOS in Settings, then turn on the morning brief."), tone: .warning)
            }
            return AssistantCard(symbol: "checkmark.circle", title: say("تم", "Done"),
                                 text: say("ملخص الصباح يصلك كل يوم الساعة \(clock(center.settings)).",
                                           "The morning brief arrives every day at \(clock(center.settings))."), tone: .done)
        case C.briefOff:
            await AssistantBriefCenter.shared.setEnabled(false)
            return AssistantCard(symbol: "checkmark.circle", title: say("تم", "Done"),
                                 text: say("أُوقف ملخص الصباح.", "The morning brief is off."), tone: .done)
        default:
            return notAllowed()
        }
    }

    func open(_ target: AssistantTarget) {
        switch target {
        case .destination(let id):
            shell.whenSignedIn {
                if let ok = AcademicLink.allowed(id, among: self.shell.destinations.map(\.id)) { self.shell.open(ok) }
            }
        case .page(let path):
            // A route built here from safe ids (a project) or the page's own target path: same-origin, checked again.
            guard let safe = APNotices.safeTarget(path) else { return }
            shell.whenSignedIn { self.shell.open(safe) }
        case .search:
            shell.whenSignedIn { self.shell.openSearch() }
        }
    }

    // MARK: Card builders

    private func clock(_ s: AssistantBriefSettings) -> String { AssistantText.clock(hour: s.hour, minute: s.minute, english: english) }

    private func when(_ moment: (due: Date, hasTime: Bool), now: Date) -> String {
        if Calendar.current.isDate(moment.due, inSameDayAs: now), moment.hasTime {
            let c = Calendar.current.dateComponents([.hour, .minute], from: moment.due)
            return say("اليوم ", "today ") + AssistantText.clock(hour: c.hour ?? 0, minute: c.minute ?? 0, english: english)
        }
        return AcademicSpot.when(moment.due, now: now, english: english) ?? ""
    }

    private func upcomingRows(limit: Int, now: Date) -> [AssistantRow] {
        guard let feed else { return [] }
        let ahead = feed.upcoming.prefix(120).compactMap { u -> (APUpcoming, (due: Date, hasTime: Bool))? in
            guard let m = AcademicLiveBuild.moment(u.date), m.due > now else { return nil }
            return (u, m)
        }.sorted { $0.1.due < $1.1.due }
        return ahead.prefix(limit).map { u, m in
            let target: AssistantTarget? = u.projectId.flatMap(AcademicIDs.projectPath).map { .page($0) }
                ?? (has(AcademicQuickOpen.calendar) ? .destination(AcademicQuickOpen.calendar) : nil)
            return AssistantRow(title: u.title.isEmpty ? say("موعد تسليم", "Deadline") : u.title, detail: when(m, now: now), target: target)
        }
    }

    private func needsCard() async -> AssistantCard {
        if feed == nil { await NoticesData.shared.load() }
        var card = AssistantCard(symbol: "bell.badge", title: say("ما يحتاجك الآن", "What needs you now"), text: "")
        let briefing = AcademicShared.readBriefing()
        if let feed {
            let merged = APNotices.merge(feed, english: english)
            card.text = AcademicBriefingBuild.attention(APNotices.counts(merged).attention, english: english) + "."
            card.rows = merged.filter(\.needsAttention).prefix(4).map { n in
                let kind: String
                switch n.kind {
                case .deadline: kind = say("موعد", "Deadline")
                case .risk: kind = say("متابعة", "Follow-up")
                case .stored: kind = n.requiresAction ? say("قرار", "Decision") : say("تنبيه", "Notice")
                }
                return AssistantRow(title: n.title, detail: kind, target: APNotices.safeTarget(n.targetPath).map { .page($0) })
            }
        } else {
            card.text = briefing.map { $0.headline + "." } ?? say("لم تصل البيانات بعد. حاول بعد قليل.", "The data has not arrived yet. Try again in a moment.")
        }
        let dest = AcademicQuickOpen.destination(briefing)
        if has(dest) { card.links = [AssistantLink(title: say("افتح ما يحتاجني", "Open what needs me"), target: .destination(dest))] }
        return card
    }

    private func deadlinesCard() async -> AssistantCard {
        if feed == nil { await NoticesData.shared.load() }
        let now = Date()
        let rows = upcomingRows(limit: 5, now: now)
        let days = feed?.upcoming.compactMap { APDate.parse($0.date) }.map { APDate.daysLeft(to: $0, now: now) }.filter { $0 >= 0 }.min()
        var card = AssistantCard(symbol: "calendar", title: say("مواعيدك القادمة", "Your upcoming deadlines"),
                                 text: AcademicBriefingBuild.nextDeadline(daysLeft: rows.isEmpty ? nil : days, english: english) + ".")
        card.rows = rows
        if has(AcademicQuickOpen.calendar) {
            card.links = [AssistantLink(title: say("افتح التقويم", "Open calendar"), target: .destination(AcademicQuickOpen.calendar))]
        }
        return card
    }

    private func projectsCard() async -> AssistantCard {
        await ProjectsData.shared.load()
        let active = ProjectsData.shared.projects.filter { !$0.isCompleted }
        let n = active.count
        let count: String = english
            ? (n == 0 ? "No active projects right now" : n == 1 ? "1 active project" : "\(n) active projects")
            : (n == 0 ? "لا مشاريع نشطة الآن" : n == 1 ? "مشروع واحد نشط" : n == 2 ? "مشروعان نشطان" : n <= 10 ? "\(n) مشاريع نشطة" : "\(n) مشروعًا نشطًا")
        var card = AssistantCard(symbol: "folder", title: say("مشاريعك", "Your projects"), text: count + ".")
        let now = Date()
        card.rows = active.prefix(4).compactMap { p in
            guard let path = AcademicIDs.projectPath(p.id) else { return nil }
            let detail = p.finalDate.flatMap { AcademicSpot.when($0, now: now, english: english) }.map { say("التسليم ", "due ") + $0 } ?? "\(p.progress)%"
            return AssistantRow(title: p.title.isEmpty ? say("مشروع", "Project") : p.title, detail: detail, target: .page(path))
        }
        if has(AcademicQuickOpen.projects) {
            card.links = [AssistantLink(title: say("افتح مشاريعي", "Open my projects"), target: .destination(AcademicQuickOpen.projects))]
        }
        return card
    }

    private func openCard(_ id: String, title: String, symbol: String, text: String) -> AssistantCard {
        guard has(id) else { return notAllowed() }
        return AssistantCard(symbol: symbol, title: title, text: text,
                             links: [AssistantLink(title: say("افتح", "Open"), target: .destination(id))])
    }

    private func markReadCard() -> AssistantCard {
        let n = unread
        guard n > 0 else {
            return AssistantCard(symbol: "checkmark.circle", title: say("لا شيء غير مقروء", "Nothing unread"),
                                 text: say("كل تنبيهاتك مقروءة.", "All your notifications are already read."), tone: .done)
        }
        let count: String = english
            ? (n == 1 ? "1 unread notification" : "\(n) unread notifications")
            : (n == 1 ? "تنبيه واحد غير مقروء" : n == 2 ? "تنبيهان غير مقروءين" : n <= 10 ? "\(n) تنبيهات غير مقروءة" : "\(n) تنبيهًا غير مقروء")
        return AssistantCard(symbol: "checkmark.circle", title: say("جعل التنبيهات مقروءة", "Mark notifications as read"),
                             text: say("عندك \(count). بعد التأكيد تصبح كلها مقروءة، ولا يُحذف شيء.",
                                       "You have \(count). After you confirm, all become read; nothing is deleted."),
                             confirm: AssistantPlan(action: C.markRead))
    }

    private func briefOnCard(_ plan: AssistantPlan) -> AssistantCard {
        let s = AssistantBriefCenter.shared.settings
        var next = s
        if let h = plan.hour { next.hour = h; next.minute = plan.minute ?? 0 }
        if s.enabled, plan.hour == nil {
            return AssistantCard(symbol: "sunrise", title: say("ملخص الصباح يعمل", "The morning brief is on"),
                                 text: say("يصلك كل يوم الساعة \(clock(s)). غيّر الوقت أو أوقفه من «المزيد».",
                                           "It arrives every day at \(clock(s)). Change the time or turn it off in More."), tone: .done)
        }
        let text: String
        if s.enabled {
            text = say("سيصلك الملخص كل يوم الساعة \(clock(next)) بدل \(clock(s)).", "The brief will arrive every day at \(clock(next)) instead of \(clock(s)).")
        } else {
            text = say("سيصلك كل يوم الساعة \(clock(next)) تنبيه مكتوب قصير: ما يستحق اليوم، وأقرب موعد، وما يحتاج انتباهك.",
                       "Every day at \(clock(next)) you get a short written notification: what is due today, the next deadline, and what needs you.")
        }
        return AssistantCard(symbol: "sunrise", title: say("ملخص الصباح", "Morning brief"), text: text,
                             confirm: AssistantPlan(action: plan.action, hour: next.hour, minute: next.minute))
    }

    private func briefOffCard(_ plan: AssistantPlan) -> AssistantCard {
        guard AssistantBriefCenter.shared.settings.enabled else {
            return AssistantCard(symbol: "moon.zzz", title: say("ملخص الصباح متوقف", "The morning brief is off"),
                                 text: say("لا يصلك ملخص الصباح الآن.", "You are not getting the morning brief now."), tone: .done)
        }
        return AssistantCard(symbol: "moon.zzz", title: say("إيقاف ملخص الصباح", "Turn off the morning brief"),
                             text: say("لن يصلك ملخص الصباح بعد الآن. يمكنك تشغيله من «المزيد» متى شئت.",
                                       "You will stop getting the morning brief. You can turn it on again in More."),
                             confirm: plan)
    }

    private func helpCard() -> AssistantCard {
        let examples = english
            ? ["What needs me?", "When is the next deadline?", "Open the calendar", "Mark all as read", "Turn on the morning brief at 6:30"]
            : ["ما الذي يحتاجني؟", "متى التسليم القادم؟", "افتح التقويم", "اجعل التنبيهات مقروءة", "شغّل ملخص الصباح الساعة 6:30"]
        return AssistantCard(symbol: "questionmark.circle", title: say("ماذا أطلب؟", "What can I ask?"),
                             text: say("اكتب طلبك بكلماتك، بالعربية أو الإنجليزية. أمثلة:", "Write your request in your own words, in Arabic or English. For example:"),
                             rows: examples.map { AssistantRow(title: $0, detail: "", target: nil) })
    }

    private func notAllowed() -> AssistantCard {
        AssistantCard(symbol: "nosign", title: say("غير متاح", "Not available"),
                      text: say("هذا غير متاح لحسابك الآن.", "This isn't available for your account right now."), tone: .warning)
    }
}
