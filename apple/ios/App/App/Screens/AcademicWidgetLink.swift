import Foundation
import WidgetKit

/// The app's half of the widgets: a key once the signed-in page has vouched for the person, a reading while the app is open,
/// and nothing left behind after sign-out, another account or another role.
@MainActor
final class AcademicWidgetLink {
    static let shared = AcademicWidgetLink()
    private var refreshedAt = Date.distantPast
    private var owner: String?
    private let deviceKey = "academic.widget.device"

    private lazy var enrollment: GlanceEnrollment<AcademicGlance> = {
        var source = GlanceSource<AcademicGlance>.academic
        let direct = source.send
        // The session lives in the page: enrolling goes through it; reading and withdrawing use the widget's own key.
        source.send = { request in
            guard request.url?.lastPathComponent == "enroll" else { return await direct(request) }
            guard let body = request.httpBody.flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: String] else { return nil }
            return await AcademicWidgetLink.ask(body)
        }
        return GlanceEnrollment(source: source, prefix: "academic")
    }()

    private static func ask(_ body: [String: String]) async -> (Int, Data)? {
        do {
            try await AcademicNative.shared.api.sendIgnoringBody("POST", "/api/widget/enroll", json: body)
            return (200, Data())
        } catch { return nil }
    }

    private var deviceID: String {
        if let id = UserDefaults.standard.string(forKey: deviceKey) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: deviceKey)
        return id
    }

    /// Just after the app has read its lists. `fresh`: they came from the server now, not from the stored copy.
    /// A role without moments (administrators, the demo) keeps the app's own counts and gets no key.
    func update(projects: [APProject], upcoming: [APUpcoming], teaching: [APTeaching]?, handedIn: [String], fresh: Bool) {
        let native = AcademicNative.shared
        guard !native.demo, let account = native.account, let role = AcademicGlanceBuild.role(native.role) else {
            if owner != nil { signedOut() }
            return
        }
        let who = account + "|" + role
        // Another role of the same account: the old role's reading goes at once.
        if let owner, owner != who { GlanceSource<AcademicGlance>.academic.vault.set(.reading, nil) }
        owner = who
        let now = Date()
        let reading = AcademicGlance(english: native.english, role: role,
                                     projects: role == "student" ? AcademicGlanceBuild.student(projects: projects, upcoming: upcoming, handedIn: handedIn, now: now) : [],
                                     teach: role == "teacher" ? AcademicGlanceBuild.teacher(teaching ?? [], now: now) : [])
        var proof = ["deviceId": deviceID, "language": native.english ? "en" : "ar", "tzOffset": String(TimeZone.current.secondsFromGMT())]
        if let device = GlanceSilent.deviceToken { proof["device"] = device }
        Task {
            _ = await enrollment.enroll(owner: who, proof: proof)
            // Signed out or switched while enrolling: nothing of this one is written.
            guard self.owner == who, native.account == account else { return }
            // A stored copy fills an empty drawer only, and never looks new.
            if GlanceSource<AcademicGlance>.academic.store(reading, fresh: fresh) { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// The server's reading, at most once a minute unless a push asked for it.
    @discardableResult func refresh(force: Bool = false) async -> Bool {
        guard force || Date().timeIntervalSince(refreshedAt) > 60 else { return false }
        refreshedAt = Date()
        switch await GlanceSource<AcademicGlance>.academic.renew() {
        case .reading?: WidgetCenter.shared.reloadAllTimelines(); return true
        case .refused?: WidgetCenter.shared.reloadAllTimelines(); return false
        default: return false
        }
    }

    /// Nothing of the last person stays: the reading goes at once, then the key is withdrawn (told to the server until it answers).
    func signedOut() {
        refreshedAt = .distantPast
        owner = nil
        GlanceSource<AcademicGlance>.academic.vault.set(.reading, nil)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await enrollment.withdraw(); WidgetCenter.shared.reloadAllTimelines() }
    }
}
