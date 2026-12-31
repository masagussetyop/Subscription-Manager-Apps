import Foundation

/// Active subscriptions nobody has confirmed for `everyDays`; 0 turns the question off.
public func dueForCheck(_ subs: [SubscriptionInfo], today: Date, everyDays: Int, since: Date,
                        calendar: Calendar) -> [SubscriptionInfo] {
    guard everyDays > 0 else { return [] }
    return subs.filter { sub in
        guard sub.status == .active, sub.type == .recurring else { return false }
        let last = sub.checkedAt ?? sub.trackedFrom ?? since
        return (calendar.dateComponents([.day], from: last, to: today).day ?? 0) >= everyDays
    }
    .sorted { $0.name.lowercased() < $1.name.lowercased() }
}

/// Currencies the budget check cannot count for want of a rate.
public func budgetLeftOut(_ subs: [SubscriptionInfo], budget: Money?, rates: ExchangeRates?) -> [String] {
    guard let budget else { return [] }
    return monthlyTotals(subs).keys
        .filter { convert(Money(amount: 1, currency: $0), to: budget.currency, rates: rates) == nil }
        .sorted()
}

/// How far the monthly cost is past the budget, in the budget's currency.
public func overBudget(_ subs: [SubscriptionInfo], budget: Money?, rates: ExchangeRates?) -> Money? {
    guard let budget else { return nil }
    let total = monthlyTotals(subs).reduce(Decimal()) {
        $0 + (convert(Money(amount: $1.value, currency: $1.key), to: budget.currency, rates: rates)?.amount ?? 0)
    }
    return total > budget.amount ? Money(amount: total - budget.amount, currency: budget.currency) : nil
}
