import SwiftUI
import Combine
#if canImport(AppKit) && !canImport(UIKit)
import AppKit
#endif

// MARK: - What each screen reads: one copy each, shared by every tab and every window

/// A reading may be shown only to the person it was made for, and only from the role the server answers it to.
/// Each store asks for nothing a role is refused (the courses of a student, the projects of a teacher's home).

@MainActor
final class ProjectsData: ObservableObject {
    static let shared = ProjectsData()
    @Published private(set) var list = KitResource<APProjectList>()
    private var native: AcademicNative { AcademicNative.shared }

    var projects: [APProject] { list.value?.projects ?? [] }
    /// Nil: nothing to say (a student's list not loaded at all). False: the stored copy. Teachers have no list here.
    var loadedFresh: Bool? {
        guard APRole.isStudent(native.role) else { return true }
        if case .loaded(_, let stale, _) = list.state { return !stale }
        return nil
    }

    func reset() { list = KitResource<APProjectList>() }

    func load(force: Bool = false) async {
        guard native.isSignedIn, APRole.isStudent(native.role) else { return }
        await list.load(key: "projects", store: native.store, force: force) { [native] in
            APProjectList(json: try await native.api.get("/api/projects", as: APObject.self).dict)
        }
    }
}

@MainActor
final class NoticesData: ObservableObject {
    static let shared = NoticesData()
    @Published private(set) var feed = KitResource<APNoticeFeed>()
    @Published var prefs: APPrefs = .defaults
    @Published private(set) var prefsLoaded = false
    @Published var prefsError: String?
    /// Writes in flight, by notice id: the buttons of that notice rest meanwhile.
    @Published private(set) var busy: Set<String> = []
    @Published var actionError: String?
    private var native: AcademicNative { AcademicNative.shared }

    /// The bar above the list (read all) reads `feed` through this object: it must hear when the feed changes.
    private var bag: [AnyCancellable] = []
    init() { forward() }
    private func forward() { bag = [feed.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }] }

    func reset() { feed = KitResource<APNoticeFeed>(); prefs = .defaults; prefsLoaded = false; busy = []; actionError = nil; forward() }

    func notices(english: Bool) -> [APNotice] {
        guard let v = feed.value else { return [] }
        return APNotices.merge(v, english: english)
    }

    func load(force: Bool = false) async {
        guard native.isSignedIn else { return }
        await feed.load(key: "notice-feed", store: native.store, force: force) { [native] in
            // The stored list is the one that must answer; the dashboard adds risks and deadlines, and when it
            // cannot (a role it does not serve, a hiccup) the list still shows what it has, as the page does.
            async let stored = native.api.get("/api/notifications", as: APObject.self)
            async let dash: APObject? = try? await native.api.get("/api/dashboard", query: ["live": "1"], as: APObject.self)
            let records = APNoticeFeed.records(from: try await stored.dict)
            let dashboard = await dash
            let d = dashboard.map { APNoticeFeed.dashboard(from: $0.dict) } ?? ([], [])
            return APNoticeFeed(records: records, risks: d.0, upcoming: d.1, dashboardOK: dashboard != nil,
                                teaching: dashboard.map { APNoticeFeed.teaching(from: $0.dict) },
                                handedIn: dashboard.flatMap { APNoticeFeed.handedIn(from: $0.dict) })
        }
        native.unread = feed.value?.records.filter { ($0.readAt ?? "").isEmpty }.count ?? native.unread
        // What leaves the app: the widget's reading, the Live Activity, the morning brief's numbers (kept on this device),
        // and Spotlight (the deadlines here; for a student also the projects and their open tasks).
        if case .loaded(let v, let stale, let savedAt) = feed.state {
            AcademicCompanion.shared.update(AcademicBriefingBuild.make(feed: v, account: native.account, role: native.role, english: native.english))
            AcademicCompanion.shared.updateTeaching(v.teaching ?? [])
            AcademicCompanion.shared.updateLive(upcoming: v.upcoming, english: native.english, fromCache: !v.isLiveReading(stale: stale))
            // The Apple Watch keeps the last live reading only (never the stored copy). iPhone only: the Mac builds this file too.
            #if os(iOS)
            AcademicWatchLink.shared.readingChanged(upcoming: v.upcoming, teaching: v.teaching, live: v.isLiveReading(stale: stale))
            #endif
            AcademicAssistant.shared.record(feed: v, at: savedAt ?? Date())
            // The account this reading belongs to: if someone signs out or another account signs in while the projects
            // load, nothing of this one is indexed for the next.
            guard let account = native.account else { return }
            await ProjectsData.shared.load()
            guard native.isSignedIn, native.account == account else { return }
            #if os(iOS)
            // The widgets: only lists that were really loaded (a failed projects load must not read as «no project»).
            if let loaded = ProjectsData.shared.loadedFresh {
                AcademicWidgetLink.shared.update(projects: ProjectsData.shared.projects, upcoming: v.upcoming, teaching: v.teaching,
                                                 handedIn: v.handedIn ?? [], fresh: loaded && v.isLiveReading(stale: stale))
            }
            #endif
            AcademicCompanion.shared.index(AcademicSpot.items(from: v, projects: ProjectsData.shared.projects, english: native.english))
        }
    }

    private var prefsSaving = false

    func loadPrefs() async {
        guard native.isSignedIn else { return }
        do {
            prefs = APPrefs(json: try await native.api.get("/api/notification-preferences", as: APObject.self).dict)
            prefsLoaded = true; prefsError = nil
        } catch let e as KitError { if e != .cancelled { prefsError = e.message } } catch {}
    }

    /// Optimistic, like the page: the switch moves at once, and goes back if the server says no.
    func savePrefs(_ patch: [String: Any], apply: (inout APPrefs) -> Void) async {
        // Two switches in quick succession are saved one after the other, so the second never rolls back to a stale "before".
        while prefsSaving { try? await Task.sleep(nanoseconds: 40_000_000) }
        prefsSaving = true; defer { prefsSaving = false }
        let before = prefs
        apply(&prefs)
        do {
            let answer: APObject = try await native.api.send("PATCH", "/api/notification-preferences", json: patch)
            prefs = APPrefs(json: answer.dict)
            KitHaptics.select()
        } catch {
            prefs = before
            KitHaptics.error()
            prefsError = (error as? KitError)?.message ?? KitConfig.say("تعذّر حفظ التفضيل.", "Could not save the preference.")
        }
    }

    private func mutate(_ update: (inout APNoticeFeed) -> Void) {
        guard var v = feed.value else { return }
        update(&v)
        feed.replace(v)
        native.unread = v.records.filter { ($0.readAt ?? "").isEmpty }.count
    }

    enum Action { case read, snooze, archive }

    func perform(_ action: Action, on notice: APNotice) async {
        guard notice.persisted, !busy.contains(notice.id) else { return }
        busy.insert(notice.id); actionError = nil
        defer { busy.remove(notice.id) }
        let id = notice.id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? notice.id
        do {
            switch action {
            case .read:
                try await native.api.sendIgnoringBody("PATCH", "/api/notifications/\(id)/read")
                let now = ISO8601DateFormatter().string(from: Date())
                mutate { f in if let i = f.records.firstIndex(where: { $0.id == notice.id }) { f.records[i].readAt = now } }
            case .snooze:
                let until = ISO8601DateFormatter().string(from: Date().addingTimeInterval(24 * 3600))
                try await native.api.sendIgnoringBody("PATCH", "/api/notifications/\(id)/state", json: ["snoozedUntil": until])
                mutate { f in f.records.removeAll { $0.id == notice.id } }
            case .archive:
                try await native.api.sendIgnoringBody("PATCH", "/api/notifications/\(id)/state", json: ["archive": true])
                mutate { f in f.records.removeAll { $0.id == notice.id } }
            }
            KitHaptics.success()
        } catch {
            KitHaptics.error()
            actionError = (error as? KitError)?.message ?? KitConfig.say("تعذّر إكمال الإجراء.", "Could not complete the action.")
        }
    }

    func readAll() async {
        guard !busy.contains("all") else { return }
        busy.insert("all"); actionError = nil
        defer { busy.remove("all") }
        do {
            try await native.api.sendIgnoringBody("POST", "/api/notifications/read-all")
            let now = ISO8601DateFormatter().string(from: Date())
            mutate { f in for i in f.records.indices where (f.records[i].readAt ?? "").isEmpty { f.records[i].readAt = now } }
            KitHaptics.success()
        } catch {
            KitHaptics.error()
            actionError = (error as? KitError)?.message ?? KitConfig.say("تعذّر إكمال الإجراء.", "Could not complete the action.")
        }
    }
}

@MainActor
final class CoursesData: ObservableObject {
    static let shared = CoursesData()
    @Published private(set) var courses = KitResource<APCourseList>()
    @Published private(set) var brief = KitResource<APBrief>()
    @Published var notice: String?
    @Published var noticeIsError = false
    @Published var latestLink: URL?
    @Published private(set) var linkBusy: String?
    @Published private(set) var creating = false
    @Published var copilot: APCourses.Copilot?
    @Published private(set) var copilotBusy = false
    private var native: AcademicNative { AcademicNative.shared }

    /// The screen reads `brief` and `courses` through this object, which republishes only its own properties:
    /// without this, a pulse that answers after the course list never reached the screen until something else changed it.
    private var bag: [AnyCancellable] = []
    init() { forward() }
    private func forward() {
        bag = [courses.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() },
               brief.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }]
    }

    func reset() { courses = KitResource<APCourseList>(); brief = KitResource<APBrief>(); notice = nil; latestLink = nil; copilot = nil; forward() }

    func load(force: Bool = false) async {
        guard native.isSignedIn, APRole.isFaculty(native.role) else { return }
        async let c: Void = courses.load(key: "courses", store: native.store, force: force) { [native] in
            APCourseList(json: try await native.api.get("/api/courses", as: APObject.self).dict)
        }
        async let b: Void = brief.load(key: "faculty-brief", store: native.store, force: force) { [native] in
            APBrief(json: try await native.api.get("/api/faculty/automation", as: APObject.self).dict)
        }
        _ = await (c, b)
    }

    private func say(_ text: String, error: Bool = false) { notice = text; noticeIsError = error }

    /// A one-time student join link: the server answers the secret once, so it is shown and copied right away.
    @discardableResult
    func createStudentLink(for courseId: String) async -> URL? {
        guard linkBusy == nil, AcademicIDs.isSafe(courseId) else { return nil }
        linkBusy = courseId; defer { linkBusy = nil }
        do {
            let answer: APObject = try await native.api.send("POST", "/api/courses/\(courseId)/join-codes", json: ["maxUses": 200, "expiresInDays": 120])
            guard let url = APCourses.joinLink(base: AcademicConfig.baseURL, secret: APCourses.secret(from: answer.dict)) else { throw KitError.decoding("no secret") }
            latestLink = url
            APClipboard.copySecret(url.absoluteString)
            KitHaptics.success()
            say(KitConfig.say("تم إنشاء رابط انضمام ونسخه. أرسله للطلبة.", "Join link created and copied. Send it to students."))
            return url
        } catch {
            KitHaptics.error()
            say((error as? KitError)?.message ?? KitConfig.say("تعذر إنشاء رابط الطلبة.", "Could not create the student link."), error: true)
            return nil
        }
    }

    func create(preset: APPolicyPreset, code: String, title: String, term: String) async -> Bool {
        guard APCourses.canCreate(code: code, title: title), !creating else { return false }
        creating = true; notice = nil; defer { creating = false }
        do {
            let made: APObject = try await native.api.send("POST", "/api/courses", json: preset.courseBody(code: code, title: title, term: term))
            guard let course = APCourses.createdCourse(from: made.dict) else { throw KitError.decoding("no course") }
            if var v = courses.value { v.courses.insert(course, at: 0); courses.replace(v) }
            KitHaptics.success()
            let url = await createStudentLink(for: course.id)
            say(url != nil ? KitConfig.say("تم إنشاء المقرر والسياسة ورابط الطلبة ونسخ الرابط.", "Course, policy, and student link created; link copied.")
                           : KitConfig.say("تم إنشاء المقرر والسياسة. أنشئ رابط الطلبة من بطاقة المقرر.", "Course and policy created. Create the student link from the course card."))
            Task { await self.load(force: true) }
            return true
        } catch {
            KitHaptics.error()
            say((error as? KitError)?.message ?? KitConfig.say("تعذر إنشاء المقرر.", "Could not create the course."), error: true)
            return false
        }
    }

    func ask(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !copilotBusy else { return }
        copilotBusy = true; copilot = nil; notice = nil; defer { copilotBusy = false }
        do {
            copilot = APCourses.Copilot(json: try await native.api.send("POST", "/api/faculty/copilot", json: ["query": q], as: APObject.self).dict)
            KitHaptics.success()
        } catch {
            KitHaptics.error()
            say((error as? KitError)?.message ?? KitConfig.say("تعذر تشغيل مساعد المعلم.", "Could not run Teacher Copilot."), error: true)
        }
    }
}


/// A one-time link is a secret: it stays on this device (no Universal Clipboard) and leaves the clipboard after two minutes.
enum APClipboard {
    static func copySecret(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        #elseif canImport(AppKit)
        // The Mac pasteboard has no expiry of its own: the link stays on this Mac (.currentHostOnly), is marked
        // concealed for clipboard-history tools (nspasteboard.org), and is cleared after the same two minutes if still there.
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString(text, forType: .string)
        board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        let stamp = board.changeCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) {
            if NSPasteboard.general.changeCount == stamp { NSPasteboard.general.clearContents() }
        }
        #endif
    }
}
