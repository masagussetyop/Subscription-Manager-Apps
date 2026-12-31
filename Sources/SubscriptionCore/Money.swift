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

/// What the card is billed for one billing day.
public func billed(_ sub: SubscriptionInfo, on day: String) -> Money {
    sub.oldPrices.filter { day < $0.until }.min { $0.until < $1.until }?.money ?? effectiveMoney(sub)
}

/// Rupiah and euro group with dots; the other currencies offered group with commas.
private func separators(for currency: String) -> (grouping: Character, decimal: Character) {
    ["IDR", "EUR"].contains(currency) ? (".", ",") : (",", ".")
}

public func formatMoney(_ money: Money) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.numberStyle = .decimal
    formatter.usesGroupingSeparator = true
    formatter.groupingSize = 3
    formatter.groupingSeparator = String(separators(for: money.currency).grouping)
    formatter.decimalSeparator = String(separators(for: money.currency).decimal)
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

private func grouped(_ digits: String, by separator: Character) -> String {
    var result = ""
    for (index, digit) in digits.enumerated() {
        if index > 0, (digits.count - index) % 3 == 0 { result.append(separator) }
        result.append(digit)
    }
    return result
}

/// A stored amount as field text. Unlike typing, no decimals are cut, so saving again changes nothing.
public func priceInput(_ amount: Decimal, currency: String) -> String {
    let (grouping, decimal) = separators(for: currency)
    let parts = amountText(amount).split(separator: ".").map(String.init)
    let whole = grouped(parts[0], by: grouping)
    return parts.count == 2 ? whole + String(decimal) + parts[1] : whole
}

/// Tidies a price field while it is typed: thousands separators, at most two decimals.
public func formatPriceInput(_ text: String, currency: String) -> String {
    let (grouping, decimal) = separators(for: currency)
    let wholeOnly = ["IDR", "JPY"].contains(currency)
    var value = text
    // Grouping is never left at the end, so one there was just typed to mean the decimal point.
    if value.last == grouping { value.removeLast(); value.append(decimal) }
    let parts = value.split(separator: decimal, maxSplits: 1, omittingEmptySubsequences: false)
    var digits = String((parts.first ?? "").filter { $0.isASCII && $0.isNumber }.drop { $0 == "0" })
    let hasFraction = !wholeOnly && parts.count == 2
    if digits.isEmpty {
        guard hasFraction || value.contains("0") else { return "" }
        digits = "0"
    }
    let grouped = grouped(digits, by: grouping)
    guard hasFraction else { return grouped }
    return grouped + String(decimal) + String(parts[1].filter { $0.isASCII && $0.isNumber }.prefix(2))
}

/// Re-writes a formatted price when the currency changes, keeping the number.
public func convertPriceInput(_ text: String, from old: String, to new: String) -> String {
    let source = separators(for: old), target = separators(for: new)
    let neutral = text.filter { $0 != source.grouping }
        .map { $0 == source.decimal ? target.decimal : $0 }
    return formatPriceInput(String(neutral), currency: new)
}
