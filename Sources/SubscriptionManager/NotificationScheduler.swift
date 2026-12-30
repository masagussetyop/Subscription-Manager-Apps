import Foundation
import UserNotifications
import SubscriptionCore

@MainActor @Observable final class NotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
    private(set) var denied = false
    private var running: Task<Void, Never>?

    // UNUserNotificationCenter crashes in an unbundled binary (swift run, tests).
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil || Bundle.main.bundleURL.pathExtension != "app" ? nil : .current()
    }

    override init() {
        super.init()
        center?.delegate = self
    }

    func reschedule(_ subs: [SubscriptionInfo], arrears: [Charge], rates: ExchangeRates?, offsets: [Int], hour: Int, language: Language) {
        guard let center else { return }
        let previous = running
        running = Task {
            await previous?.value
            guard await authorize(center) else { return }
            let pending = await center.pendingNotificationRequests()
            center.removePendingNotificationRequests(withIdentifiers: replaceableIDs(pending))
            for reminder in planReminders(subs, now: Date(), offsets: offsets, hour: hour, language: language,
                                          arrears: arrears, rates: rates, calendar: appCalendar) {
                let parts = appCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
                await add(reminder.id, reminder.title, reminder.body,
                          UNCalendarNotificationTrigger(dateMatching: parts, repeats: false), to: center)
            }
        }
    }

    func sendTest(language: Language) {
        guard let center else { return }
        Task {
            guard await authorize(center) else { return }
            await add("test", language.pick("Notifikasi uji", "Test notification"),
                      language.pick("Pengingat tagihan akan muncul seperti ini.", "Payment reminders will look like this."),
                      UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false), to: center)
        }
    }

    private func authorize(_ center: UNUserNotificationCenter) async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        denied = !granted
        return granted
    }

    private func add(_ id: String, _ title: String, _ body: String,
                     _ trigger: UNNotificationTrigger, to center: UNUserNotificationCenter) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        } catch {
            NSLog("Gagal menjadwalkan notifikasi: \(error.localizedDescription)")
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// Pending requests that have not fallen due yet. One due during sleep but not delivered stays queued.
func replaceableIDs(_ pending: [UNNotificationRequest]) -> [String] {
    // nextTriggerDate is nil once a one-off trigger has passed.
    pending.filter { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() != nil }.map(\.identifier)
}
