import SwiftUI
import WatchKit

// MARK: - أكاديمك on Apple Watch
//
// A companion of the iPhone app (level B: faces, a Smart Stack card and one simple screen). A student sees their next deadline;
// a professor, coordinator or teaching assistant sees their students' next deadline and how many handed in. No sign-in and no
// network: the iPhone hands over a ready reading (`AcademicWatchLink` there, the kit's `WatchReceiver` here). See README.md.

@main
struct AcademicWatchApp: App {
    init() {
        WatchKitConfig.relevanceKinds = [AcademicWristKinds.face, AcademicWristKinds.stack]
        #if DEBUG
        // `-AcademicWristSample student|teacher|defense|empty|waiting|stale|signedout`: a demo reading for review on a simulator.
        WatchKitConfig.debugSeed = {
            guard let name = UserDefaults.standard.string(forKey: "AcademicWristSample") else { return nil }
            return AcademicWristSample.snapshot(name, at: Date())
        }
        #endif
        WatchReceiver.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            AcademicRootView()
        }
        // The system wakes the app for data from the iPhone (a complication transfer) and for the refresh a reminder asks for.
        .backgroundTask(.watchConnectivity) {
            await WatchReceiver.shared.drain()
            await AcademicReminders.shared.runDue()
        }
        .backgroundTask(.appRefresh) { _ in
            await AcademicReminders.shared.runDue()
        }
    }
}
