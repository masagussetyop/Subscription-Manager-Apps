import Foundation

public struct Charge: Hashable, Sendable {
    public var sub: SubscriptionInfo
    public var date: Date
    public var money: Money
}

/// Calendar day as text, so a tick survives time zone changes.
public func dayKey(_ date: Date, calendar: Calendar) -> String {
    let parts = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
}

extension Charge {
    public func isPaid(calendar: Calendar) -> Bool { sub.paidDays.contains(dayKey(date, calendar: calendar)) }
}

public struct MethodNeed: Hashable, Sendable {
    public var method: PaymentMethodInfo?
    public var totals: [String: Decimal]
    public var firstDate: Date
    public var names: [String]
}

extension SubscriptionInfo {
    /// False for an unticked day that was skipped or fell inside a pause.
    func owes(_ day: String) -> Bool {
        paidDays.contains(day) || !skippedDays.contains(day) && !pauses.contains { day >= $0.from && day < $0.to }
    }
}

/// What to read billing days from, and the last one that can be asked for. A stopped subscription still
/// owes what fell due before it stopped; nil when nothing is known to be owed.
func asBilled(_ sub: SubscriptionInfo, calendar: Calendar) -> (sub: SubscriptionInfo, last: Date)? {
    guard sub.status == .paused || sub.status == .cancelled else { return (sub, .distantFuture) }
    let added = sub.trackedFrom.map { dayKey($0, calendar: calendar) } ?? ""
    let parts = sub.stoppedOn.split(separator: "-").compactMap { Int($0) }
    guard sub.stoppedOn > added, parts.count == 3,
          let stop = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
          let last = calendar.date(byAdding: .day, value: -1, to: stop) else { return nil }
    var running = sub
    running.status = .active
    return (running, last)
}

/// Where ticks go when the billing day changes: to the new charge in the same month, or the nearest one for weekly.
/// A tick with no such charge stays where it is.
public func movedDays(_ days: Set<String>, to sub: SubscriptionInfo, calendar: Calendar) -> [String: String] {
    var probe = sub
    probe.status = .active
    probe.pauses = []
    probe.skippedDays = []
    // An installment pushed back by pauses has charges past its count, so ticks there need a target too.
    if probe.type == .fixed { probe.type = .recurring }
    var taken = days
    var moves: [String: String] = [:]
    for day in days.sorted() {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let from = calendar.date(byAdding: .day, value: -31, to: date),
              let through = calendar.date(byAdding: .day, value: 31, to: date) else { continue }
        let nearby = charges(for: [probe], from: from, through: through, calendar: calendar).map(\.date)
        let match: Date? = if probe.cycle == .weekly {
            nearby.filter { abs(calendar.dateComponents([.day], from: date, to: $0).day ?? 99) <= 3 }
                .min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
        } else {
            nearby.first { calendar.isDate($0, equalTo: date, toGranularity: .month) }
        }
        guard let match else { continue }
        let target = dayKey(match, calendar: calendar)
        guard target != day, !taken.contains(target) else { continue }
        taken.insert(target)
        moves[day] = target
    }
    return moves
}

/// Every charge between the two days, inclusive, ordered by date then name.
public func charges(for subs: [SubscriptionInfo], from: Date, through: Date, calendar: Calendar) -> [Charge] {
    let end = calendar.startOfDay(for: through)
    var result: [Charge] = []
    for sub in subs {
        guard let source = asBilled(sub, calendar: calendar) else { continue }
        var cursor = calendar.startOfDay(for: from)
        while let date = nextChargeDate(for: source.sub, onOrAfter: cursor, calendar: calendar), date <= min(end, source.last) {
            let day = dayKey(date, calendar: calendar)
            if sub.owes(day) { result.append(Charge(sub: sub, date: date, money: billed(sub, on: day))) }
            guard let following = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            cursor = following
        }
    }
    return result.sorted {
        ($0.date, $0.sub.title.lowercased()) < ($1.date, $1.sub.title.lowercased())
    }
}

/// Unticked charges from earlier months. `since` is when tracking began, so old history is not a debt.
public func overdueCharges(for subs: [SubscriptionInfo], since: Date, today: Date, calendar: Calendar) -> [Charge] {
    guard let month = calendar.dateInterval(of: .month, for: today),
          let last = calendar.date(byAdding: .day, value: -1, to: month.start) else { return [] }
    let due = subs.flatMap { sub in
        let added = sub.trackedFrom.flatMap { calendar.dateInterval(of: .month, for: $0)?.start } ?? since
        return charges(for: [sub], from: max(since, added), through: last, calendar: calendar)
    }
    return due.filter { !$0.isPaid(calendar: calendar) }
        .sorted { ($0.date, $0.sub.title.lowercased()) < ($1.date, $1.sub.title.lowercased()) }
}

public struct Shortfall: Hashable, Sendable {
    public var method: PaymentMethodInfo
    public var missing: Money
}

/// Methods whose known balance does not cover these charges. A charge without a rate is left out, not guessed.
public func shortfalls(_ charges: [Charge], rates: ExchangeRates?) -> [Shortfall] {
    needsByMethod(charges).compactMap { need in
        guard let method = need.method, let balance = method.balance else { return nil }
        let total = need.totals.reduce(Decimal()) {
            $0 + (convert(Money(amount: $1.value, currency: $1.key), to: balance.currency, rates: rates)?.amount ?? 0)
        }
        guard total > balance.amount else { return nil }
        return Shortfall(method: method, missing: Money(amount: total - balance.amount, currency: balance.currency))
    }
}

public func needsByMethod(_ charges: [Charge]) -> [MethodNeed] {
    var needs: [UUID?: MethodNeed] = [:]
    for charge in charges {
        let key = charge.sub.method?.id
        var need = needs[key] ?? MethodNeed(method: charge.sub.method, totals: [:], firstDate: charge.date, names: [])
        need.totals[charge.money.currency, default: 0] += charge.money.amount
        need.firstDate = min(need.firstDate, charge.date)
        if !need.names.contains(charge.sub.title) { need.names.append(charge.sub.title) }
        needs[key] = need
    }
    return needs.values.sorted {
        ($0.firstDate, $0.method?.name ?? "") < ($1.firstDate, $1.method?.name ?? "")
    }
}

/// The running cost. One-time payments and finished fixed ones are not part of it.
public func yearlyTotals(_ subs: [SubscriptionInfo], today: Date = Date(), calendar: Calendar = .current) -> [String: Decimal] {
    var totals: [String: Decimal] = [:]
    for sub in subs where (sub.status == .active || sub.status == .trial) && sub.type != .oneTime {
        if sub.type == .fixed, nextChargeDate(for: sub, onOrAfter: today, calendar: calendar) == nil { continue }
        let money = myShare(sub)
        let yearly: Decimal
        switch sub.cycle {
        case .weekly: yearly = money.amount * 52
        case .months(let n): yearly = money.amount * 12 / Decimal(max(n, 1))
        case .yearly: yearly = money.amount
        }
        totals[money.currency, default: 0] += yearly
    }
    return totals
}

public func monthlyTotals(_ subs: [SubscriptionInfo], today: Date = Date(), calendar: Calendar = .current) -> [String: Decimal] {
    yearlyTotals(subs, today: today, calendar: calendar).mapValues { $0 / 12 }
}
