import Foundation
import Testing
@testable import SubscriptionCore

private let bca = PaymentMethodInfo(name: "BCA Debit", kind: .debit)

private func sub(_ name: String, _ price: Decimal, cycle: BillingCycle = .months(1),
                 currency: String = "IDR", estimate: Decimal? = nil, status: SubStatus = .active) -> SubscriptionInfo {
    SubscriptionInfo(name: name, price: price, currency: currency, idrEstimate: estimate, cycle: cycle,
                     anchor: day("2027-01-05"), method: bca, status: status)
}

private func week(_ subs: [SubscriptionInfo]) -> [Charge] {
    charges(for: subs, from: day("2027-01-01"), through: day("2027-01-08"), calendar: cal)
}

@Test func sameMethodIsSummed() {
    let needs = needsByMethod(week([sub("Netflix", 186000), sub("Spotify", 54990), sub("iCloud", 99010)]))
    #expect(needs.count == 1)
    #expect(needs.first?.totals == ["IDR": 340000])
    #expect(needs.first?.names == ["iCloud", "Netflix", "Spotify"])
    #expect(formatMoney(Money(amount: 340000, currency: "IDR")) == "Rp340.000")
}

@Test func foreignCurrencyStaysUnlessEstimated() {
    let usd = sub("A", Decimal(string: "9.99")!, currency: "USD")
    #expect(needsByMethod(week([usd])).first?.totals == ["USD": Decimal(string: "9.99")!])
    var estimated = usd
    estimated.idrEstimate = 165000
    #expect(needsByMethod(week([estimated])).first?.totals == ["IDR": 165000])
    #expect(formatMoney(Money(amount: Decimal(string: "9.99")!, currency: "USD")) == "USD 9.99")
}

@Test func weeklyChargesTwiceInEightDays() {
    let s = SubscriptionInfo(name: "w", price: 1, cycle: .weekly, anchor: day("2027-01-01"))
    #expect(week([s]).map(\.date) == [day("2027-01-01"), day("2027-01-08")])
}

@Test func periodTotals() {
    let subs = [sub("w", 10000, cycle: .weekly), sub("q", 300000, cycle: .months(3)), sub("y", 1200000, cycle: .yearly)]
    #expect(yearlyTotals(subs) == ["IDR": 2920000])
    #expect(monthlyTotals(subs) == ["IDR": Decimal(2920000) / 12])
}

@Test func totalsCountActiveAndTrialOnly() {
    let subs = [sub("a", 1), sub("t", 2, status: .trial), sub("p", 4, status: .paused), sub("c", 8, status: .cancelled)]
    #expect(yearlyTotals(subs) == ["IDR": 36])
}
