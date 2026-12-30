import SwiftUI
import SwiftData
import SubscriptionCore

let appCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    return calendar
}()

enum AppSection: String, CaseIterable, Identifiable {
    case summary, subscriptions, methods, settings
    var id: String { rawValue }
    func title(_ language: Language) -> String {
        switch self {
        case .summary: language.pick("Ringkasan", "Summary")
        case .subscriptions: language.pick("Langganan", "Subscriptions")
        case .methods: language.pick("Metode Bayar", "Payment Methods")
        case .settings: language.pick("Pengaturan", "Settings")
        }
    }
    var icon: String {
        switch self {
        case .summary: "square.grid.2x2"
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
    var language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .id {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    let scheduler = NotificationScheduler()
    let logos = LogoStore()

    func t(_ indonesian: String, _ english: String) -> String { language.pick(indonesian, english) }

    /// Every write goes through here so reminders never drift from the data.
    func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            errorMessage = t("Gagal menyimpan", "Could not save") + ": \(error.localizedDescription)"
        }
        reschedule(context)
    }

    func reschedule(_ context: ModelContext) {
        do {
            let subs = try context.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
            let hour = UserDefaults.standard.object(forKey: "reminderHour") as? Int ?? 9
            scheduler.reschedule(subs, hour: hour, language: language)
        } catch {
            errorMessage = t("Gagal membaca data", "Could not read data") + ": \(error.localizedDescription)"
        }
    }
}

func upcomingCharges(_ subs: [SubscriptionInfo], today: Date, days: Int) -> [Charge] {
    let end = appCalendar.date(byAdding: .day, value: days, to: today) ?? today
    return charges(for: subs, from: today, through: end, calendar: appCalendar)
}

func shortDate(_ date: Date, _ language: Language) -> String {
    date.formatted(.dateTime.day().month(.abbreviated).locale(language.locale))
}
