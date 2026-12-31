import SwiftUI
import SwiftData
import WidgetKit
import SubscriptionCore

let appCalendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .autoupdatingCurrent
    return calendar
}()

enum AppSection: String, CaseIterable, Identifiable {
    case summary, calendar, history, subscriptions, methods, settings
    var id: String { rawValue }
    func title(_ language: Language) -> String {
        switch self {
        case .summary: language.pick("Ringkasan", "Summary")
        case .calendar: language.pick("Kalender", "Calendar")
        case .history: language.pick("Riwayat", "History")
        case .subscriptions: language.pick("Langganan", "Subscriptions")
        case .methods: language.pick("Metode Bayar", "Payment Methods")
        case .settings: language.pick("Pengaturan", "Settings")
        }
    }
    var icon: String {
        switch self {
        case .summary: "square.grid.2x2"
        case .calendar: "calendar"
        case .history: "chart.bar"
        case .subscriptions: "list.bullet"
        case .methods: "creditcard"
        case .settings: "gearshape"
        }
    }
}

@MainActor @Observable final class AppState {
    var section: AppSection = .summary
    var addingNew = false
    /// Billing date a new subscription starts with, when added from the calendar.
    var newDate: Date?
    var today = Date()
    var errorMessage: String?
    var language = Language(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .id {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    let scheduler = NotificationScheduler()
    let logos = LogoStore()
    let rates = RateStore()
    let calendarSync = CalendarSync()
    let trash = Trash(folder: dataFolder.appending(path: "trash"))
    /// The deletion that can still be undone from the bar.
    var lastDeleted: Trash.Entry?
    /// The skip that can still be undone from the same bar.
    var lastSkipped: SkippedCharge?
    /// Totals are shown in this currency, and new subscriptions start with it.
    var currency = UserDefaults.standard.string(forKey: "currency") ?? "IDR" {
        didSet { UserDefaults.standard.set(currency, forKey: "currency") }
    }

    /// Monthly limit, kept with the currency it was typed in.
    var budget: Money? = {
        guard let text = UserDefaults.standard.string(forKey: "budget"),
              let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return Money(amount: amount, currency: UserDefaults.standard.string(forKey: "budgetCurrency") ?? "IDR")
    }() {
        didSet {
            UserDefaults.standard.set(budget.map { "\($0.amount)" }, forKey: "budget")
            UserDefaults.standard.set(budget?.currency, forKey: "budgetCurrency")
        }
    }

    /// Unpaid charges count as missed only from the month this was first used.
    private(set) var trackingSince: Date = {
        if let saved = UserDefaults.standard.object(forKey: "trackingSince") as? Date {
            UserDefaults.standard.set(storedDay(saved, calendar: appCalendar), forKey: "trackingSince")
            return localDay(saved, calendar: appCalendar)
        }
        let start = appCalendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        UserDefaults.standard.set(storedDay(start, calendar: appCalendar), forKey: "trackingSince")
        return start
    }()

    /// A restored backup brings its own history, so the earlier of the two starts wins.
    func extendTracking(to date: Date) {
        guard date < trackingSince else { return }
        trackingSince = date
        UserDefaults.standard.set(storedDay(date, calendar: appCalendar), forKey: "trackingSince")
    }

    func overdue(_ subs: [SubscriptionInfo]) -> [Charge] {
        overdueCharges(for: subs, since: trackingSince, today: today, calendar: appCalendar)
    }

    /// Everything unticked: missed earlier, this month so far, and the next 30 days.
    func owed(_ subs: [SubscriptionInfo]) -> [Charge] {
        let month = appCalendar.dateInterval(of: .month, for: today)?.start ?? today
        let end = appCalendar.date(byAdding: .day, value: 30, to: today) ?? today
        return overdue(subs) + charges(for: subs, from: month, through: end, calendar: appCalendar)
            .filter { !$0.isPaid(calendar: appCalendar) }
    }

    func converted(_ totals: [String: Decimal]) -> [String: Decimal] {
        convertedTotals(totals, to: currency, rates: rates.rates)
    }

    /// One line for a total in the default currency.
    func total(_ totals: [String: Decimal]) -> String {
        totals.isEmpty ? formatMoney(Money(amount: 0, currency: currency)) : formatTotals(converted(totals))
    }

    /// "≈ Rp320.000" under a price in another currency; nil when none is needed or no rate is known.
    func approximately(_ money: Money) -> String? {
        guard money.currency != currency, let value = convert(money, to: currency, rates: rates.rates) else { return nil }
        return "≈ " + formatMoney(value)
    }

    func t(_ indonesian: String, _ english: String) -> String { language.pick(indonesian, english) }

    /// Settings from a restored backup, applied to what is on screen.
    func adopt(_ settings: BackupSettings?) {
        guard let settings else { return }
        let defaults = UserDefaults.standard
        settings.write(to: defaults)
        language = Language(rawValue: settings.language ?? "") ?? language
        currency = settings.currency ?? currency
        if let text = settings.budget, let amount = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) {
            budget = Money(amount: amount, currency: settings.budgetCurrency ?? "IDR")
        }
    }

    /// Every write goes through here so reminders never drift from the data.
    /// False when nothing was written; `errorMessage` then says why.
    @discardableResult
    func save(_ context: ModelContext) -> Bool {
        var saved = true
        do {
            try context.save()
        } catch {
            errorMessage = t("Gagal menyimpan", "Could not save") + ": \(error.localizedDescription)"
            saved = false
        }
        // A failed write leaves the changes pending; a form rolls them back before anything reads them.
        if saved { reschedule(context) }
        return saved
    }

    /// Nothing is deleted unless a copy was kept first.
    func delete(subscriptions: [SubscriptionRecord] = [], methods: [PaymentMethodRecord] = [], _ context: ModelContext) {
        guard !subscriptions.isEmpty || !methods.isEmpty else { return }
        let entry: Trash.Entry
        do {
            entry = try trash.add(subscriptions: subscriptions, methods: methods, logos: logos)
        } catch {
            errorMessage = t("Tidak jadi dihapus, salinannya gagal disimpan", "Not deleted: a copy could not be kept")
                + ": \(error.localizedDescription)"
            return
        }
        let keys = methods.map { methodLogoKey($0.id) }
        subscriptions.forEach(context.delete)
        methods.forEach(context.delete)
        if save(context) {
            keys.forEach(logos.forget)
            lastDeleted = entry
            lastSkipped = nil
        } else {
            context.rollback()
            trash.remove(entry)
        }
    }

    func restoreDeleted(_ entry: Trash.Entry, _ context: ModelContext) {
        do {
            try trash.restore(entry, into: context, logos: logos)
            if lastDeleted?.id == entry.id { lastDeleted = nil }
            save(context)
        } catch {
            context.rollback()
            errorMessage = t("Gagal memulihkan", "Could not restore") + ": \(error.localizedDescription)"
        }
    }

    func skip(_ date: Date, of record: SubscriptionRecord, _ context: ModelContext) {
        guard let day = record.skip(date), save(context) else { return }
        lastSkipped = SkippedCharge(recordID: record.id, day: day, title: record.info.title)
        lastDeleted = nil
    }

    func undoSkip(_ skipped: SkippedCharge, _ context: ModelContext) {
        lastSkipped = nil
        let records = (try? context.fetch(FetchDescriptor<SubscriptionRecord>())) ?? []
        guard let record = records.first(where: { $0.id == skipped.recordID }) else { return }
        record.unskip(skipped.day)
        save(context)
    }

    func autoBackup(_ context: ModelContext) {
        do {
            try AutoBackup(folder: dataFolder.appending(path: "backups"))
                .run(context, trackingSince: trackingSince, logos: logos)
        } catch {
            errorMessage = t("Backup otomatis gagal", "Automatic backup failed") + ": \(error.localizedDescription)"
        }
    }

    func markPaid(_ references: [String], _ context: ModelContext) {
        do {
            let records = try context.fetch(FetchDescriptor<SubscriptionRecord>())
            SubscriptionManager.markPaid(references, in: records, rates: rates.rates)
            save(context)
        } catch {
            errorMessage = t("Gagal membaca data", "Could not read data") + ": \(error.localizedDescription)"
        }
    }

    private func writeWidgetSnapshot(_ subs: [SubscriptionInfo]) {
        let snapshot = widgetSnapshot(subs, today: Date(), currency: currency, language: language,
                                      rates: rates.rates, calendar: appCalendar)
        #if os(macOS)
        let folder = dataFolder
        #else
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String,
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return }
        #endif
        // Only the widget reads this, so a failure leaves it showing older data and nothing else.
        try? JSONEncoder().encode(snapshot).write(to: folder.appending(path: "widget.json"), options: .atomic)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func reschedule(_ context: ModelContext) {
        do {
            let records = try context.fetch(FetchDescriptor<SubscriptionRecord>())
            // Runs on launch, a new day and waking, which is when a trial can have run out.
            let pinned = records.filter { $0.pinDates() }
            let expired = records.filter { $0.expireTrial(today: Date()) }
            if !pinned.isEmpty || !expired.isEmpty { try context.save() }
            let subs = records.map(\.info)
            let hour = UserDefaults.standard.object(forKey: "reminderHour") as? Int ?? 9
            let start = appCalendar.startOfDay(for: Date())
            writeWidgetSnapshot(subs)
            calendarSync.sync(calendarEvents(subs, today: Date(), language: language, calendar: appCalendar), language: language)
            scheduler.reschedule(subs, arrears: owed(subs).filter { $0.date < start }, rates: rates.rates,
                                 offsets: reminderOffsets(), hour: hour, language: language)
        } catch {
            errorMessage = t("Gagal membaca data", "Could not read data") + ": \(error.localizedDescription)"
        }
    }
}

/// A tick box for one charge of one subscription.
struct PaidToggle: View {
    let charge: Charge
    let records: [SubscriptionRecord]
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context

    var body: some View {
        let paid = charge.isPaid(calendar: appCalendar)
        Button {
            guard let record = records.first(where: { $0.id == charge.sub.id }) else { return }
            record.setPaid(!paid, on: charge.date, rates: state.rates.rates)
            state.save(context)
        } label: {
            Image(systemName: paid ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(paid ? Color.green : Color.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.t("Sudah dibayar", "Paid") + ": " + charge.sub.title)
        .accessibilityAddTraits(paid ? .isSelected : [])
    }
}

/// For an unpaid charge that was never billed. It can be brought back from the subscription's form.
struct SkippedCharge: Identifiable {
    let id = UUID()
    var recordID: UUID
    var day: String
    var title: String
}

struct SkipButton: View {
    let charge: Charge
    let records: [SubscriptionRecord]
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context

    var body: some View {
        Button(state.t("Lewati", "Skip")) {
            guard let record = records.first(where: { $0.id == charge.sub.id }) else { return }
            state.skip(charge.date, of: record, context)
        }
        .buttonStyle(.borderless)
        .font(.subheadline)
        .help(state.t("Tidak ditagih. Saldo tidak berubah.", "Never charged. The balance stays."))
        .accessibilityLabel(state.t("Lewati", "Skip") + ": " + charge.sub.title)
    }
}

/// Days before a charge to send a reminder; 0 is the day itself.
let reminderChoices = [7, 3, 1, 0]

func reminderOffsets() -> [Int] {
    UserDefaults.standard.array(forKey: "reminderOffsets") as? [Int] ?? reminderChoices
}

func upcomingCharges(_ subs: [SubscriptionInfo], today: Date, days: Int) -> [Charge] {
    let end = appCalendar.date(byAdding: .day, value: days, to: today) ?? today
    return charges(for: subs, from: today, through: end, calendar: appCalendar)
}

/// What a spoken answer needs, read straight from what is saved. A shortcut must not build an `AppState`:
/// its scheduler would take over the notification buttons from the running app.
@MainActor func spokenSettings(_ defaults: UserDefaults = .standard)
    -> (currency: String, language: Language, rates: ExchangeRates?) {
    (defaults.string(forKey: "currency") ?? "IDR",
     Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .id,
     RateStore(defaults: defaults).rates)
}

/// What Siri and Shortcuts say for "what is due": the same charges as the 7-day total on Summary.
func spokenDue(_ subs: [SubscriptionInfo], today: Date, currency: String, language: Language,
               rates: ExchangeRates?) -> String {
    let week = upcomingCharges(subs, today: today, days: 7).filter { !$0.isPaid(calendar: appCalendar) }
    if week.isEmpty {
        return language.pick("Tidak ada tagihan dalam 7 hari ke depan.", "Nothing is due in the next 7 days.")
    }
    let total = formatTotals(convertedTotals(week.reduce(into: [:]) { $0[$1.money.currency, default: 0] += $1.money.amount },
                                             to: currency, rates: rates))
    var names = week.prefix(3).map(\.sub.title).joined(separator: ", ")
    if week.count > 3 { names += language.pick(" dan \(week.count - 3) lagi", " and \(week.count - 3) more") }
    return language.pick("Disiapkan 7 hari: \(total) untuk \(names).",
                         "\(total) is due in the next 7 days: \(names).")
}

func spokenMonthly(_ subs: [SubscriptionInfo], today: Date, currency: String, language: Language,
                   rates: ExchangeRates?) -> String {
    let totals = convertedTotals(monthlyTotals(subs, today: today, calendar: appCalendar), to: currency, rates: rates)
    let total = totals.isEmpty ? formatMoney(Money(amount: 0, currency: currency)) : formatTotals(totals)
    return language.pick("Langganan kamu \(total) per bulan.", "Your subscriptions cost \(total) a month.")
}

/// The year is added when it is not the current one.
func shortDate(_ date: Date, _ language: Language, today: Date = Date()) -> String {
    let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(language.locale)
    let thisYear = appCalendar.isDate(date, equalTo: today, toGranularity: .year)
    return date.formatted(thisYear ? style : style.year())
}
