import Foundation

extension GlanceSource where Reading == AcademicGlance {
    /// The app and its widgets open the same drawer of the shared keychain group.
    static var academic: GlanceSource<AcademicGlance> {
        GlanceSource(vault: GlanceVault(service: AcademicShared.service, accessGroup: AcademicShared.accessGroup),
                     baseURL: URL(string: "https://academicos-edu.web.app")!, path: "/api/widget")
    }

    /// `refresh`, and a refused key also drops the app's briefing: otherwise the last person's counts would come back.
    func renew() async -> GlanceAnswer<AcademicGlance>? {
        let answer = await refresh()
        if answer == .refused { AcademicShared.clear() }
        return answer
    }
}
