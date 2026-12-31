import Foundation

/// Someone who splits a subscription with me. I pay the bill and collect from them.
public struct Member: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    /// What they pay each period; nil means an even share.
    public var amount: Decimal?
    /// Nothing is owed from before this day.
    public var since: Date

    public init(id: UUID = UUID(), name: String, amount: Decimal? = nil, since: Date) {
        self.id = id
        self.name = name
        self.amount = amount
        self.since = since
    }
}

public struct Share: Hashable, Sendable {
    public var member: Member
    public var amount: Decimal
}

public struct Debt: Hashable, Sendable {
    public var sub: SubscriptionInfo
    public var member: Member
    /// Unpaid billing days, oldest first.
    public var days: [String]
    public var amount: Money
}

/// Each person's part of one bill. Fixed amounts come off first; the rest is split evenly with me.
public func shares(of sub: SubscriptionInfo) -> [Share] { shares(of: sub, bill: effectiveMoney(sub)) }

private func shares(of sub: SubscriptionInfo, bill: Money) -> [Share] {
    let fixed = sub.members.compactMap(\.amount).reduce(0, +)
    let even = sub.members.filter { $0.amount == nil }.count
    var each = max(0, bill.amount - fixed) / Decimal(even + 1), rounded = Decimal()
    NSDecimalRound(&rounded, &each, ["IDR", "JPY"].contains(bill.currency) ? 0 : 2, .down)
    return sub.members.map { Share(member: $0, amount: $0.amount ?? rounded) }
}

/// The bill less everyone else's parts, so I absorb any rounding.
public func myShare(_ sub: SubscriptionInfo) -> Money {
    let bill = effectiveMoney(sub)
    return Money(amount: max(0, bill.amount - shares(of: sub).reduce(0) { $0 + $1.amount }), currency: bill.currency)
}

public func paymentKey(_ member: UUID, _ day: String) -> String { "\(member.uuidString)|\(day)" }

/// Billing days this person pays for: from when they joined through today, plus `ahead` coming ones.
public func periods(for sub: SubscriptionInfo, member: Member, today: Date, ahead: Int, calendar: Calendar) -> [String] {
    var date = calendar.startOfDay(for: member.since)
    let now = calendar.startOfDay(for: today)
    var days: Set<String> = []
    var coming = 0
    while let next = nextChargeDate(for: sub, onOrAfter: date, calendar: calendar) {
        if next > now {
            guard coming < ahead else { break }
            coming += 1
        }
        days.insert(dayKey(next, calendar: calendar))
        guard let following = calendar.date(byAdding: .day, value: 1, to: next) else { break }
        date = following
    }
    // Days I ticked as paid still count after the subscription is stopped.
    let from = dayKey(member.since, calendar: calendar), until = dayKey(today, calendar: calendar)
    days.formUnion(sub.paidDays.filter { $0 >= from && $0 <= until })
    return days.filter { sub.owes($0) }.sorted()
}

/// Who still owes me, for billing days up to today.
public func debts(for subs: [SubscriptionInfo], today: Date, calendar: Calendar) -> [Debt] {
    let until = dayKey(today, calendar: calendar)
    return subs.flatMap { sub in
        shares(of: sub).compactMap { share -> Debt? in
            let days = periods(for: sub, member: share.member, today: today, ahead: 0, calendar: calendar)
                .filter { $0 <= until && sub.memberPaid[paymentKey(share.member.id, $0)] == nil }
            guard !days.isEmpty, share.amount > 0 else { return nil }
            return Debt(sub: sub, member: share.member, days: days,
                        // Each day at the price it had then.
                        amount: Money(amount: days.reduce(Decimal()) { sum, day in
                            sum + (shares(of: sub, bill: billed(sub, on: day))
                                .first { $0.member.id == share.member.id }?.amount ?? 0)
                        }, currency: effectiveMoney(sub).currency))
        }
    }
    .sorted { ($0.member.name.lowercased(), $0.sub.title) < ($1.member.name.lowercased(), $1.sub.title) }
}
