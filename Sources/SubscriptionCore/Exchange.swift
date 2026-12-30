import Foundation

/// Currencies offered in the pickers.
public let commonCurrencies = ["IDR", "USD", "EUR", "SGD", "GBP", "JPY", "AUD", "MYR"]

/// How much of each currency one unit of `base` buys.
public struct ExchangeRates: Codable, Sendable {
    public var base: String
    public var date: String
    public var rates: [String: Decimal]

    public init(base: String, date: String, rates: [String: Decimal]) {
        self.base = base
        self.date = date
        self.rates = rates
    }
}

/// nil when a rate is missing, rather than a guess.
public func convert(_ money: Money, to currency: String, rates: ExchangeRates?) -> Money? {
    if money.currency == currency { return money }
    func rate(_ code: String) -> Decimal? {
        guard let rates else { return nil }
        return code == rates.base ? 1 : rates.rates[code]
    }
    guard let from = rate(money.currency), let to = rate(currency), from > 0 else { return nil }
    var exact = money.amount * to / from, rounded = Decimal()
    NSDecimalRound(&rounded, &exact, ["IDR", "JPY"].contains(currency) ? 0 : 2, .plain)
    return Money(amount: rounded, currency: currency)
}

/// One total in `currency`; anything without a rate stays listed under its own code.
public func convertedTotals(_ totals: [String: Decimal], to currency: String, rates: ExchangeRates?) -> [String: Decimal] {
    var result: [String: Decimal] = [:]
    for (code, amount) in totals {
        let money = Money(amount: amount, currency: code)
        let value = convert(money, to: currency, rates: rates) ?? money
        result[value.currency, default: 0] += value.amount
    }
    return result
}
