import Foundation

/// One ticked charge.
public struct Payment: Hashable, Sendable {
    public var sub: SubscriptionInfo
    /// The billing day it was for, as `dayKey` writes it.
    public var day: String
    public var money: Money
}

/// Newest first. Ticks made before amounts were kept are shown at the current price.
public func payments(for subs: [SubscriptionInfo]) -> [Payment] {
    subs.flatMap { sub in
        sub.paidDays.map { Payment(sub: sub, day: $0, money: sub.paidAmounts[$0] ?? effectiveMoney(sub)) }
    }
    .sorted { ($1.day, $0.sub.name.lowercased()) < ($0.day, $1.sub.name.lowercased()) }
}

/// "2027-01" to the total for that billing month. Amounts without a rate are left out, not guessed.
public func monthlySpending(_ payments: [Payment], in currency: String, rates: ExchangeRates?) -> [String: Decimal] {
    var totals: [String: Decimal] = [:]
    for payment in payments {
        guard let value = convert(payment.money, to: currency, rates: rates) else { continue }
        totals[String(payment.day.prefix(7)), default: 0] += value.amount
    }
    return totals
}

public struct CategoryCost: Hashable, Sendable {
    /// Empty when the subscriptions have no category.
    public var name: String
    public var amount: Decimal
}

/// What each category costs per month, largest first. Names differing only in case or spaces are one category.
public func categoryCosts(_ subs: [SubscriptionInfo], in currency: String, rates: ExchangeRates?) -> [CategoryCost] {
    let groups = Dictionary(grouping: subs) { $0.category.trimmingCharacters(in: .whitespaces).lowercased() }
    return groups.compactMap { _, members in
        let amount = monthlyTotals(members).reduce(Decimal()) {
            $0 + (convert(Money(amount: $1.value, currency: $1.key), to: currency, rates: rates)?.amount ?? 0)
        }
        guard amount > 0 else { return nil }
        let name = members.map { $0.category.trimmingCharacters(in: .whitespaces) }.sorted().first ?? ""
        return CategoryCost(name: name, amount: amount)
    }
    .sorted { ($1.amount, $0.name) < ($0.amount, $1.name) }
}
