import Foundation

public struct Reminder: Hashable, Sendable {
    public var id: String
    public var fireDate: Date
    public var title: String
    public var body: String
}

/// One reminder per payment method, charge date and offset; only the nearest `limit` are returned.
public func planReminders(_ subs: [SubscriptionInfo], now: Date, offsets: [Int] = [7, 3, 1],
                          hour: Int = 9, limit: Int = 64, calendar: Calendar) -> [Reminder] {
    guard let horizon = calendar.date(byAdding: .day, value: 400, to: now) else { return [] }
    let order = Dictionary(subs.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })

    struct Key: Hashable { var method: UUID?; var date: Date }
    var groups: [Key: [Charge]] = [:]
    for charge in charges(for: subs, from: now, through: horizon, calendar: calendar) {
        groups[Key(method: charge.sub.method?.id, date: charge.date), default: []].append(charge)
    }

    let dayFormat = DateFormatter()
    dayFormat.locale = Locale(identifier: "id_ID")
    dayFormat.calendar = calendar
    dayFormat.timeZone = calendar.timeZone
    dayFormat.dateFormat = "d MMM"

    var reminders: [Reminder] = []
    for (key, group) in groups {
        let sorted = group.sorted { order[$0.sub.id, default: 0] < order[$1.sub.id, default: 0] }
        var totals: [String: Decimal] = [:]
        for charge in sorted { totals[charge.money.currency, default: 0] += charge.money.amount }
        let endsTrial = sorted.contains {
            $0.sub.status == .trial && $0.sub.trialEnd.map { calendar.isDate($0, inSameDayAs: key.date) } == true
        }
        let method = sorted[0].sub.method?.name ?? "Tanpa metode"
        let names = sorted.map(\.sub.name).joined(separator: ", ")
        let body = "\(method): siapkan \(formatTotals(totals)) sebelum \(dayFormat.string(from: key.date)) (\(names))"
        let parts = calendar.dateComponents([.year, .month, .day], from: key.date)
        let stamp = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)

        for offset in offsets {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: key.date),
                  let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                  fire > now else { continue }
            reminders.append(Reminder(
                id: "\(key.method?.uuidString ?? "none")|\(stamp)|\(offset)",
                fireDate: fire,
                title: "\(endsTrial ? "Trial berakhir" : "Tagihan") H-\(offset)",
                body: body))
        }
    }
    return Array(reminders.sorted { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }.prefix(limit))
}
