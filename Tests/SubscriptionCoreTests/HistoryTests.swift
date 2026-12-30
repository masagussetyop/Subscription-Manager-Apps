import Foundation
import Testing
@testable import SubscriptionCore

private let rates = ExchangeRates(base: "USD", date: "2026-12-30", rates: ["IDR": 16000])

private func sub(_ name: String, _ price: Decimal, _ currency: String = "IDR", category: String = "",
                 status: SubStatus = .active, paid: Set<String> = []) -> SubscriptionInfo {
    var info = SubscriptionInfo(name: name, price: price, currency: currency, anchor: day("2027-01-05"),
                                category: category, status: status)
    info.paidDays = paid
    return info
}

@Test func historyListsTicksNewestFirstAtTheAmountPaidThen() {
    var netflix = sub("Netflix", 200000, paid: ["2027-01-05", "2027-02-05"])
    netflix.paidAmounts = ["2027-01-05": Money(amount: 186000, currency: "IDR")]
    let history = payments(for: [netflix, sub("Claude", 20, "USD", status: .cancelled, paid: ["2027-01-06"])])

    #expect(history.map(\.day) == ["2027-02-05", "2027-01-06", "2027-01-05"])
    // A tick from before amounts were kept shows today's price.
    #expect(history.map(\.money.amount) == [200000, 20, 186000])
}

@Test func spendingAddsEachMonthInOneCurrency() {
    let history = payments(for: [sub("A", 100000, paid: ["2027-01-05", "2027-02-05"]),
                                 sub("B", 1, "USD", paid: ["2027-01-09"]),
                                 sub("C", 5, "XXX", paid: ["2027-01-09"])])
    #expect(monthlySpending(history, in: "IDR", rates: rates) == ["2027-01": 116000, "2027-02": 100000])
}

@Test func categoryCostIsPerMonthAndLargestFirst() {
    let subs = [sub("Netflix", 100000, category: "Hiburan"), sub("Bioskop", 50000, category: " hiburan "),
                sub("Claude", 20, "USD"), sub("Lama", 999999, category: "Hiburan", status: .cancelled)]
    let costs = categoryCosts(subs, in: "IDR", rates: rates)

    #expect(costs.map(\.name) == ["ai", "entertainment"])
    #expect(costs.map(\.amount) == [320000, 150000])
}
