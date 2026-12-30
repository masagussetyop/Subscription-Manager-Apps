import SwiftUI
import SwiftData
import SubscriptionCore

let appCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    return calendar
}()

enum AppSection: String, CaseIterable, Identifiable {
    case summary = "Ringkasan", subscriptions = "Langganan", methods = "Metode Bayar", settings = "Pengaturan"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .summary: "chart.bar"
        case .subscriptions: "list.bullet"
        case .methods: "creditcard"
        case .settings: "gearshape"
        }
    }
}

@MainActor @Observable final class AppState {
    var section: AppSection = .summary
    var addingNew = false
    var today = Date()
    var errorMessage: String?
    let scheduler = NotificationScheduler()

    /// Every write goes through here so reminders never drift from the data.
    func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            errorMessage = "Gagal menyimpan: \(error.localizedDescription)"
        }
        reschedule(context)
    }

    func reschedule(_ context: ModelContext) {
        do {
            let subs = try context.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
            let hour = UserDefaults.standard.object(forKey: "reminderHour") as? Int ?? 9
            scheduler.reschedule(subs, hour: hour)
        } catch {
            errorMessage = "Gagal membaca data: \(error.localizedDescription)"
        }
    }
}

func upcomingCharges(_ subs: [SubscriptionInfo], today: Date, days: Int) -> [Charge] {
    let end = appCalendar.date(byAdding: .day, value: days, to: today) ?? today
    return charges(for: subs, from: today, through: end, calendar: appCalendar)
}

func shortDate(_ date: Date) -> String {
    date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "id_ID")))
}
