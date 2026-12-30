import Foundation
import Testing
@testable import SubscriptionCore

private let rates = ExchangeRates(base: "USD", date: "2026-12-30", rates: ["IDR": 16000])

private func card(_ balance: Decimal?) -> PaymentMethodInfo {
    PaymentMethodInfo(name: "BCA Debit", kind: .debit, balance: balance.map { Money(amount: $0, currency: "IDR") })
}

private func subs(_ method: PaymentMethodInfo) -> [SubscriptionInfo] {
    [SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2027-01-05"), method: method),
     SubscriptionInfo(name: "Claude", price: 20, currency: "USD", anchor: day("2027-01-06"), method: method)]
}

private func due(_ method: PaymentMethodInfo) -> [Charge] {
    charges(for: subs(method), from: day("2027-01-01"), through: day("2027-01-31"), calendar: cal)
}

@Test func shortfallAddsUpACardInItsBalanceCurrency() {
    let short = shortfalls(due(card(400000)), rates: rates)
    #expect(short.map(\.missing) == [Money(amount: 106000, currency: "IDR")])
}

@Test func enoughOrUnknownBalanceIsNotFlagged() {
    #expect(shortfalls(due(card(506000)), rates: rates).isEmpty)
    #expect(shortfalls(due(card(nil)), rates: rates).isEmpty)
}

@Test func theReminderSaysWhenTheBalanceRunsOut() {
    let reminders = planReminders(subs(card(200000)), now: day("2026-12-20"), offsets: [1], rates: rates, calendar: cal)
    #expect(reminders[0].body == "BCA Debit: siapkan Rp186.000 sebelum 5 Jan (Netflix)")
    #expect(reminders[1].body == "BCA Debit: siapkan USD 20.00 sebelum 6 Jan (Claude). Saldo kurang Rp306.000")
}
