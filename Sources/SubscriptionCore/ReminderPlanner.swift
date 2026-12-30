import Foundation

public struct Reminder: Hashable, Sendable {
    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String
    /// "subscription id|day" for each charge it covers, so it can be ticked from the notification.
    public var charges: [String] = []
}

/// One reminder per payment method, charge date and offset; only the nearest `limit` are returned.
public func planReminders(_ subs: [SubscriptionInfo], now: Date, offsets: [Int] = [7, 3, 1, 0],
                          hour: Int = 9, limit: Int = 64,
                          language: Language = .id, arrears: [Charge] = [], rates: ExchangeRates? = nil,
                          calendar: Calendar) -> [Reminder] {
    guard let horizon = calendar.date(byAdding: .day, value: 400, to: now) else { return [] }
    let order = Dictionary(subs.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })

    struct Key: Hashable { var method: UUID?; var date: Date }
    var groups: [Key: [Charge]] = [:]
    let coming = charges(for: subs, from: now, through: horizon, calendar: calendar).filter { !$0.isPaid(calendar: calendar) }
    for charge in coming {
        groups[Key(method: charge.sub.method?.id, date: charge.date), default: []].append(charge)
    }

    let dayFormat = DateFormatter()
    dayFormat.locale = language.locale
    dayFormat.calendar = calendar
    dayFormat.timeZone = calendar.timeZone
    dayFormat.dateFormat = language.pick("d MMM", "MMM d")

    var reminders: [Reminder] = []
    for (key, group) in groups {
        let sorted = group.sorted { order[$0.sub.id, default: 0] < order[$1.sub.id, default: 0] }
        var totals: [String: Decimal] = [:]
        for charge in sorted { totals[charge.money.currency, default: 0] += charge.money.amount }
        let endsTrial = sorted.contains {
            $0.sub.status == .trial && $0.sub.trialEnd.map { calendar.isDate($0, inSameDayAs: key.date) } == true
        }
        let method = sorted[0].sub.method?.name ?? language.pick("Tanpa metode", "No method")
        let names = sorted.map(\.sub.title).joined(separator: ", ")
        let amount = formatTotals(totals), due = dayFormat.string(from: key.date)
        // Everything the card still owes up to this date, so the warning comes with the charge that tips it over.
        let owed = (arrears + coming).filter { $0.sub.method?.id == key.method && $0.date <= key.date }
        let warning = key.method == nil ? "" : shortfalls(owed, rates: rates).first
            .map { ". " + language.pick("Saldo kurang", "Balance short by") + " " + formatMoney($0.missing) } ?? ""
        let parts = calendar.dateComponents([.year, .month, .day], from: key.date)
        let stamp = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)

        for offset in offsets {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: key.date),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fire > now else { continue }
            reminders.append(Reminder(
                id: "\(key.method?.uuidString ?? "none")|\(stamp)|\(offset)",
                fireDate: fire,
                title: offset == 0
                    ? (endsTrial ? language.pick("Trial berakhir hari ini", "Trial ends today")
                                 : language.pick("Tagihan hari ini", "Due today"))
                    : (endsTrial
                        ? language.pick("Trial berakhir H-\(offset)", "Trial ends in \(offset) day\(offset == 1 ? "" : "s")")
                        : language.pick("Tagihan H-\(offset)", "Due in \(offset) day\(offset == 1 ? "" : "s")")),
                body: "\(method): " + (offset == 0
                    ? language.pick("bayar \(amount) hari ini", "pay \(amount) today")
                    : language.pick("siapkan \(amount) sebelum \(due)", "set aside \(amount) before \(due)")) + " (\(names))" + warning,
                charges: sorted.map { "\($0.sub.id.uuidString)|\(stamp)" }))
        }
    }
    return Array(reminders.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(limit))
}
