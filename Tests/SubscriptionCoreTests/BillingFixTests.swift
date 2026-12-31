import Foundation
import Testing
@testable import SubscriptionCore

private func date(_ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: 2027, month: m, day: d))! }
private func keys(_ charges: [Charge]) -> [String] { charges.map { dayKey($0.date, calendar: cal) } }
private func netflix() -> SubscriptionInfo { SubscriptionInfo(name: "Netflix", price: 100, anchor: date(1, 5)) }

@Test func pausedDaysAreNotOwed() {
    var sub = netflix()
    sub.paidDays = ["2027-03-05"]
    sub.pauses = [Pause(from: "2027-02-20", to: "2027-05-05")]
    #expect(keys(overdueCharges(for: [sub], since: date(1, 1), today: date(6, 1), calendar: cal))
            == ["2027-01-05", "2027-02-05", "2027-05-05"])
    // A tick made for a paused day is still shown.
    #expect(keys(charges(for: [sub], from: date(3, 1), through: date(3, 31), calendar: cal)) == ["2027-03-05"])
}

@Test func pausedDaysAreNotOwedByMembers() {
    var sub = netflix()
    sub.members = [Member(name: "Budi", since: date(1, 1))]
    sub.pauses = [Pause(from: "2027-02-01", to: "2027-04-01")]
    let debt = debts(for: [sub], today: date(4, 10), calendar: cal).first
    #expect(debt?.days == ["2027-01-05", "2027-04-05"])
    #expect(debt?.amount.amount == 100)
}

@Test func earlierChargesKeepTheOldPrice() {
    var sub = netflix()
    sub.price = 200
    sub.oldPrices = [OldPrice(until: "2027-03-01", money: Money(amount: 100, currency: "IDR"))]
    let all = charges(for: [sub], from: date(1, 1), through: date(4, 30), calendar: cal)
    #expect(all.map(\.money.amount) == [100, 100, 200, 200])
    sub.members = [Member(name: "Budi", since: date(1, 1))]
    #expect(debts(for: [sub], today: date(3, 10), calendar: cal).first?.amount.amount == 200)
    sub.paidDays = ["2027-01-05"]
    #expect(payments(for: [sub]).first?.money.amount == 100)
}

@Test func ticksFollowAMovedBillingDay() {
    var sub = netflix()
    sub.anchor = date(1, 10)
    #expect(movedDays(["2027-01-05", "2027-02-05"], to: sub, calendar: cal)
            == ["2027-01-05": "2027-01-10", "2027-02-05": "2027-02-10"])
    // Nothing is billed before the new date, so an older tick stays where it was.
    sub.anchor = date(3, 10)
    #expect(movedDays(["2027-01-05", "2027-03-05"], to: sub, calendar: cal) == ["2027-03-05": "2027-03-10"])
}

@Test func weeklyTicksMoveToTheNearestDay() {
    var sub = netflix()
    sub.cycle = .weekly
    sub.anchor = date(1, 7)
    #expect(movedDays(["2027-01-12"], to: sub, calendar: cal) == ["2027-01-12": "2027-01-14"])
}

@Test func eventsNameTheirCharge() {
    let sub = netflix()
    let event = calendarEvents([sub], today: date(1, 20), language: .id, calendar: cal)[0]
    #expect(event.key == "\(sub.id.uuidString)|2027-01-05")
    #expect(ownsEvent(notes: event.notes, keys: [event.key]))
    // Written by another device: left alone.
    #expect(!ownsEvent(notes: event.notes, keys: []))
    // Written before events had keys.
    #expect(ownsEvent(notes: "x\n" + calendarEventMark, keys: []))
    #expect(!ownsEvent(notes: "my own event", keys: []))
}

@Test func debtsInDifferentCurrenciesStayApart() {
    var sub = netflix()
    sub.price = 160000
    sub.oldPrices = [OldPrice(until: "2027-03-01", money: Money(amount: 10, currency: "USD"))]
    // The fixed part is in today's currency, so older days are split evenly.
    sub.members = [Member(name: "Budi", amount: 80000, since: date(1, 1))]
    let owed = debts(for: [sub], today: date(3, 10), calendar: cal)
    #expect(owed.map(\.amount) == [Money(amount: 10, currency: "USD"), Money(amount: 80000, currency: "IDR")])
    #expect(owed.map(\.days) == [["2027-01-05", "2027-02-05"], ["2027-03-05"]])
}

@Test func theWidgetCountsChargesItCannotConvert() {
    let sub = SubscriptionInfo(name: "Claude", price: 20, currency: "USD", anchor: date(1, 5))
    let snapshot = widgetSnapshot([netflix(), sub], today: date(1, 1), currency: "IDR", language: .id, rates: nil, calendar: cal)
    #expect(snapshot.due(within: 7, of: date(1, 1), calendar: cal).amount == 100)
    #expect(snapshot.unconverted(within: 7, of: date(1, 1), calendar: cal) == 1)
}
