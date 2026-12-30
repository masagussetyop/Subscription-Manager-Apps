import Foundation
import Testing
@testable import SubscriptionCore

@Test func groupsWhileTypingPerCurrency() {
    #expect(formatPriceInput("186000", currency: "IDR") == "186.000")
    #expect(formatPriceInput("186.0000", currency: "IDR") == "1.860.000")
    #expect(formatPriceInput("1234.5", currency: "USD") == "1,234.5")
    #expect(formatPriceInput("1234,5", currency: "EUR") == "1.234,5")
    #expect(formatPriceInput("9.999", currency: "USD") == "9.99")
    #expect(formatPriceInput("007", currency: "IDR") == "7")
    #expect(formatPriceInput("", currency: "IDR") == "")
    #expect(formatPriceInput(".5", currency: "USD") == "0.5")
}

@Test func theOtherSeparatorJustTypedMeansDecimal() {
    #expect(formatPriceInput("9,", currency: "USD") == "9.")
    #expect(formatPriceInput("9.", currency: "EUR") == "9,")
    #expect(formatPriceInput("186.", currency: "IDR") == "186")
}

@Test func pastedRupiahWithCentsIsNotMultiplied() {
    #expect(formatPriceInput("Rp186.000,00", currency: "IDR") == "186.000")
}

@Test func changingCurrencyKeepsTheNumber() {
    #expect(convertPriceInput("1,234.5", from: "USD", to: "EUR") == "1.234,5")
    #expect(convertPriceInput("186.000", from: "IDR", to: "USD") == "186,000")
    #expect(convertPriceInput("9.99", from: "USD", to: "IDR") == "9")
}

@Test func formattedInputReadsBackAsTheSameNumber() {
    for (typed, currency) in [("186000", "IDR"), ("1234.50", "USD"), ("1234,5", "EUR"), ("1000", "USD")] {
        let text = formatPriceInput(typed, currency: currency)
        #expect(parseAmount(text) == parseAmount(typed.replacingOccurrences(of: ",", with: ".")))
    }
}

@Test func displayedMoneyUsesTheCurrencySeparators() {
    #expect(formatMoney(Money(amount: Decimal(string: "1234.5")!, currency: "USD")) == "USD 1,234.50")
    #expect(formatMoney(Money(amount: Decimal(string: "1234.5")!, currency: "EUR")) == "EUR 1.234,50")
}
