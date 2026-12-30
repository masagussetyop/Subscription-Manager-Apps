import Foundation
import Testing
@testable import SubscriptionCore

private let rates = ExchangeRates(base: "USD", date: "2026-12-30", rates: ["IDR": 16000])

private func sub(_ name: String, _ price: Decimal = 100000, category: String = "", status: SubStatus = .active,
                 added: String? = nil, checked: String? = nil) -> SubscriptionInfo {
    var info = SubscriptionInfo(name: name, price: price, anchor: day("2027-01-05"), category: category, status: status)
    info.trackedFrom = added.map { day($0) }
    info.checkedAt = checked.map { day($0) }
    return info
}

@Test func categoryComesFromTheNameUnlessOneWasChosen() {
    #expect(effectiveCategory(sub("Netflix")) == "entertainment")
    #expect(effectiveCategory(sub("chatgpt")) == "ai")
    #expect(effectiveCategory(sub("Netflix", category: "Kantor")) == "Kantor")
    #expect(effectiveCategory(sub("Sewa kebun")) == "")
}

@Test func typedNamesOfKnownCategoriesAreTheSameCategory() {
    #expect(categoryKey(" hiburan ") == "entertainment")
    #expect(categoryKey("Entertainment") == "entertainment")
    #expect(categoryLabel("entertainment", .id) == "Hiburan")
    #expect(categoryLabel("Kantor", .en) == "Kantor")
}

@Test func checkAsksAboutSubscriptionsNotLookedAtForAWhile() {
    let subs = [sub("Lama", added: "2026-09-01"),
                sub("Baru", added: "2027-01-01"),
                sub("Sudah dicek", added: "2026-09-01", checked: "2027-01-01"),
                sub("Berhenti", status: .cancelled, added: "2026-09-01"),
                sub("Tanpa tanggal")]
    let due = dueForCheck(subs, today: day("2027-01-10"), everyDays: 90, since: day("2026-12-01"), calendar: cal)

    #expect(due.map(\.name) == ["Lama"])
    #expect(dueForCheck(subs, today: day("2027-01-10"), everyDays: 0, since: day("2026-12-01"), calendar: cal).isEmpty)
}

@Test func budgetReportsOnlyWhatIsOverIt() {
    let subs = [sub("A"), sub("B")]
    #expect(overBudget(subs, budget: Money(amount: 150000, currency: "IDR"), rates: rates)
            == Money(amount: 50000, currency: "IDR"))
    #expect(overBudget(subs, budget: Money(amount: 10, currency: "USD"), rates: rates)
            == Money(amount: Decimal(string: "2.5")!, currency: "USD"))
    #expect(overBudget(subs, budget: Money(amount: 200000, currency: "IDR"), rates: rates) == nil)
    #expect(overBudget(subs, budget: nil, rates: rates) == nil)
}
