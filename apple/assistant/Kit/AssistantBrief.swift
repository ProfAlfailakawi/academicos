import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
import BackgroundTasks
#elseif os(macOS)
import AppKit
#endif

// MARK: - The morning brief: a short written summary as a daily local notification (shared kit: copy as it is)
//
// The app supplies the words (AssistantBriefSource); this file keeps the person's choice (on/off, time), asks for
// notification permission when the brief is turned on, and keeps the next seven mornings scheduled as plain local
// notifications built from the app's latest data. Every data change replaces them; on iOS a background refresh tries
// to bring fresher data shortly before the brief and otherwise the last known data is used. Standard notification sound
// only, nothing spoken. Signing out removes every pending brief and turns the switch off.

@MainActor
protocol AssistantBriefSource: AnyObject {
    /// The notification for the brief due at `fire`, or nil when there is nothing of this person's to say (signed out).
    /// `first` is the very next brief: the app's latest counts hold for it; later mornings may use only what does not age.
    func brief(at fire: Date, first: Bool) -> (title: String, body: String)?
    /// Refresh the data the brief is made from, as far as the system allows in the background. Returns when done or given up.
    func refreshForBrief() async
}

@MainActor
final class AssistantBriefCenter: ObservableObject {
    static let shared = AssistantBriefCenter()
    enum Permission: Equatable { case unknown, allowed, denied }

    @Published private(set) var settings = AssistantBriefSettings.load()
    @Published private(set) var permission: Permission = .unknown
    weak var source: AssistantBriefSource?
    /// How many mornings are kept scheduled ahead.
    static let mornings = 7
    static let prefix = "assistant.brief."
    /// The BGTaskScheduler identifier (listed in Info.plist under BGTaskSchedulerPermittedIdentifiers).
    private(set) var refreshID: String?
    /// The background refresh is not armed for a brief closer than this (the data the app has now is used).
    static let refreshLead: TimeInterval = 90 * 60

    /// One reschedule (or forget) at a time: each new one cancels the last and waits for it to stop before touching the
    /// pending requests, and an older run stops adding as soon as a newer one has started.
    private var generation = 0
    private var running: Task<Void, Never>?

    /// One request per day: a brief re-added for the same morning replaces the earlier one, never doubles it.
    static func requestID(for fire: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: fire)
        return prefix + String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The morning the background refresh should come before: the first one at least `refreshLead` ahead.
    static func refreshTarget(_ fires: [Date], now: Date) -> Date? {
        fires.first { $0.timeIntervalSince(now) >= refreshLead }
    }

    func readPermission() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        switch s.authorizationStatus {
        case .authorized, .provisional, .ephemeral: permission = .allowed
        case .denied: permission = .denied
        default: permission = .unknown
        }
    }

    /// On asks for permission first (once, by the system's own prompt); without it the switch stays off.
    func setEnabled(_ on: Bool) async {
        if on {
            let center = UNUserNotificationCenter.current()
            let s = await center.notificationSettings()
            var allowed: Bool
            switch s.authorizationStatus {
            case .authorized, .provisional, .ephemeral: allowed = true
            case .notDetermined: allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            default: allowed = false
            }
            permission = allowed ? .allowed : .denied
            if !allowed { settings.enabled = false; settings.save(); return }
        }
        settings.enabled = on
        settings.save()
        await reschedule()
    }

    func setTime(hour: Int, minute: Int) async {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return }
        settings.hour = hour; settings.minute = minute
        settings.save()
        await reschedule()
    }

    /// Replaces the pending briefs with ones built from the app's latest data. Call after every data change.
    func reschedule() async {
        await serialized { gen in await self.apply(gen) }
    }

    /// Cancels the run in flight, waits for it to stop, then runs `work` as the newest generation.
    private func serialized(_ work: @escaping @MainActor (Int) async -> Void) async {
        generation += 1
        let gen = generation
        let previous = running
        previous?.cancel()
        let task = Task { @MainActor in
            await previous?.value
            guard gen == self.generation else { return }
            await work(gen)
        }
        running = task
        await task.value
    }

    private func current(_ gen: Int) -> Bool { gen == generation && !Task.isCancelled }

    private func apply(_ gen: Int) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        guard current(gen) else { return }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard settings.enabled, let source else { scheduleRefresh(before: nil); return }
        let fires = settings.fireDates(from: Date(), count: Self.mornings)
        for (i, fire) in fires.enumerated() {
            // Turned off, signed out or superseded while this ran: add nothing more.
            guard current(gen), settings.enabled else { return }
            guard let text = source.brief(at: fire, first: i == 0) else { continue }
            let content = UNMutableNotificationContent()
            content.title = text.title
            content.body = text.body
            content.sound = .default
            content.threadIdentifier = "assistant.brief"
            content.interruptionLevel = .active
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let id = Self.requestID(for: fire)
            try? await center.add(UNNotificationRequest(identifier: id, content: content,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
        guard current(gen), settings.enabled else { return }
        scheduleRefresh(before: Self.refreshTarget(fires, now: Date()))
    }

    /// Signed out or another account: nothing of the last person stays pending, and the switch goes off. A reschedule in
    /// flight is cancelled and waited for before the removal, so none of its requests can land afterwards.
    func forget() {
        settings.enabled = false
        settings.save()
        scheduleRefresh(before: nil)
        Task { await self.serialized { _ in await Self.removeAll() } }
    }

    private static func removeAll() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(prefix) }
        center.removeDeliveredNotifications(withIdentifiers: delivered)
    }

    /// The system's notification settings for this app (when the person said no to the prompt earlier).
    func openSystemSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
        #elseif os(macOS)
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
        #endif
    }

    // MARK: Background refresh before the brief (iOS)

    /// Once, while the app finishes launching (BGTaskScheduler requires it then).
    func registerBackgroundRefresh(id: String) {
        #if os(iOS)
        refreshID = id
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: nil) { task in
            let work = Task { @MainActor in
                await AssistantBriefCenter.shared.source?.refreshForBrief()
                await AssistantBriefCenter.shared.reschedule()
            }
            task.expirationHandler = { work.cancel() }
            Task {
                await work.value
                task.setTaskCompleted(success: !work.isCancelled)
            }
        }
        #endif
    }

    private func scheduleRefresh(before fire: Date?) {
        #if os(iOS)
        guard let id = refreshID else { return }
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: id)
        // Not re-armed for a brief less than 90 minutes away (refreshTarget already skips to the next morning).
        guard settings.enabled, let fire, fire.timeIntervalSinceNow >= Self.refreshLead else { return }
        let request = BGAppRefreshTaskRequest(identifier: id)
        request.earliestBeginDate = max(Date().addingTimeInterval(15 * 60), fire.addingTimeInterval(-90 * 60))
        try? BGTaskScheduler.shared.submit(request)
        #endif
    }

    // MARK: Bindings for the switch and the time picker

    var enabledBinding: Binding<Bool> {
        Binding(get: { self.settings.enabled }, set: { on in Task { await self.setEnabled(on) } })
    }

    var timeBinding: Binding<Date> {
        Binding(get: {
            Calendar.current.date(bySettingHour: self.settings.hour, minute: self.settings.minute, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            Task { await self.setTime(hour: c.hour ?? 7, minute: c.minute ?? 0) }
        })
    }
}

/// The switch, the time and (when notifications are off for the app) the way to the system settings, as list rows.
struct AssistantBriefControls: View {
    @ObservedObject var center = AssistantBriefCenter.shared
    let english: Bool
    var title: String?

    private func say(_ ar: String, _ en: String) -> String { english ? en : ar }

    var body: some View {
        Toggle(isOn: center.enabledBinding) {
            Text(title ?? say("ملخص الصباح", "Morning brief"))
        }
        .tint(KitTheme.accent)
        if center.settings.enabled {
            DatePicker(say("الوقت", "Time"), selection: center.timeBinding, displayedComponents: .hourAndMinute)
        }
        if center.permission == .denied {
            Button(say("التنبيهات متوقفة لهذا التطبيق — افتح الإعدادات", "Notifications are off for this app — open Settings")) {
                center.openSystemSettings()
            }
            .font(.footnote)
        }
    }
}
