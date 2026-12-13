import SwiftUI
import WatchKit

// MARK: - The one thing that taps: a student's deadline reminders
//
// Every tap goes through the kit's single function `WatchKitHaptic.fire`. The rules are `AcademicCues` (a day before, and an hour
// before when the iPhone's own alert will not sound); an instructor's wrist never taps. Cues are consumed from a small ledger so
// one never repeats. They are played when the app is on screen, when the iPhone sends a reading, and when the system grants the
// background refresh this asks for at the next cue (the system decides the exact moment and may be late: a cue past its grace
// is consumed, never played).

@MainActor
final class AcademicReminders {
    static let shared = AcademicReminders()
    private static let takenKey = "academic.wrist.taken"
    private var loop: Task<Void, Never>?

    private var taken: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.takenKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue.sorted().suffix(200)), forKey: Self.takenKey) }
    }

    private func cues(_ s: WatchSnapshot) -> [AcademicCue] {
        AcademicCues.cues(AcademicWrist.moments(of: s), facts: AcademicWrist.facts(of: s), zone: s.timeZone)
    }

    /// Plays what is due now (once each), then asks for the next wake-up. Nothing from an old or signed-out reading.
    func runDue(now: Date = Date()) async {
        guard let s = WatchVault.read(), s.status == .signedIn, AcademicWrist.isTrusted(s, at: now) else { return }
        let list = cues(s)
        let r = AcademicCues.resume(list, at: now, taken: taken)
        if !r.consume.isEmpty { taken.formUnion(r.consume.map(\.id)) }
        if let play = r.play {
            WatchKitHaptic.fire(play.kind, eventID: play.id, at: now, zone: s.timeZone, quiet: AcademicWristFlags.quietHours)
        }
        if let wake = AcademicCues.nextWake(list, after: now, taken: taken) {
            WKApplication.shared().scheduleBackgroundRefresh(withPreferredDate: wake, userInfo: nil) { _ in }
        }
    }

    /// While the app is on screen: wait for the next cue and run again.
    func watchWhileVisible() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.runDue()
                let list = WatchVault.read().map { self.cues($0) } ?? []
                let wait = AcademicCues.nextWake(list, after: Date(), taken: self.taken)?.timeIntervalSinceNow ?? 300
                try? await Task.sleep(nanoseconds: UInt64(min(max(wait, 1), 300) * 1_000_000_000))
            }
        }
    }

    func stopWatching() { loop?.cancel(); loop = nil }
}
