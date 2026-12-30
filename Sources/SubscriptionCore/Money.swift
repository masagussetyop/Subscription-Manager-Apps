import Foundation

public struct Money: Hashable, Sendable {
    public var amount: Decimal
    public var currency: String

    public init(amount: Decimal, currency: String) {
        self.amount = amount
        self.currency = currency
    }
}

/// What the card is actually billed: the manual rupiah estimate wins for foreign currencies.
public func effectiveMoney(_ sub: SubscriptionInfo) -> Money {
    if sub.currency != "IDR", let estimate = sub.idrEstimate {
        return Money(amount: estimate, currency: "IDR")
    }
    return Money(amount: sub.price, currency: sub.currency)
}

public func formatMoney(_ money: Money) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "id_ID")
    formatter.numberStyle = .decimal
    let isRupiah = money.currency == "IDR"
    formatter.minimumFractionDigits = isRupiah ? 0 : 2
    formatter.maximumFractionDigits = isRupiah ? 0 : 2
    let number = formatter.string(from: money.amount as NSDecimalNumber) ?? "\(money.amount)"
    return isRupiah ? "Rp\(number)" : "\(money.currency) \(number)"
}

/// Totals per currency as one line, rupiah first.
public func formatTotals(_ totals: [String: Decimal]) -> String {
    totals.keys
        .sorted { ($0 == "IDR" ? 0 : 1, $0) < ($1 == "IDR" ? 0 : 1, $1) }
        .map { formatMoney(Money(amount: totals[$0]!, currency: $0)) }
        .joined(separator: " + ")
}
