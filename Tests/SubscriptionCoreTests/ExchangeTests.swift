import Foundation
import Testing
@testable import SubscriptionCore

private let rates = ExchangeRates(base: "USD", date: "2026-12-30", rates: ["IDR": 16000, "EUR": Decimal(string: "0.8")!])

@Test func convertsThroughTheBaseCurrency() {
    #expect(convert(Money(amount: 20, currency: "USD"), to: "IDR", rates: rates)?.amount == 320000)
    #expect(convert(Money(amount: 16000, currency: "IDR"), to: "USD", rates: rates)?.amount == 1)
    #expect(convert(Money(amount: 8, currency: "EUR"), to: "IDR", rates: rates)?.amount == 160000)
}

@Test func rupiahIsWholeAndDollarsKeepCents() {
    #expect(convert(Money(amount: Decimal(string: "0.0001")!, currency: "USD"), to: "IDR", rates: rates)?.amount == 2)
    #expect(convert(Money(amount: 10000, currency: "IDR"), to: "USD", rates: rates)?.amount == Decimal(string: "0.63"))
}

@Test func sameCurrencyNeedsNoRates() {
    #expect(convert(Money(amount: 5, currency: "IDR"), to: "IDR", rates: nil)?.amount == 5)
}

@Test func unknownRateIsNotGuessed() {
    #expect(convert(Money(amount: 5, currency: "VND"), to: "IDR", rates: rates) == nil)
    #expect(convert(Money(amount: 5, currency: "USD"), to: "IDR", rates: nil) == nil)
}

@Test func totalsMergeIntoOneAndKeepWhatCannotBeConverted() {
    #expect(convertedTotals(["IDR": 2010000, "USD": 20], to: "IDR", rates: rates) == ["IDR": 2330000])
    #expect(convertedTotals(["IDR": 1000, "VND": 5, "USD": 1], to: "IDR", rates: rates) == ["IDR": 17000, "VND": 5])
}
