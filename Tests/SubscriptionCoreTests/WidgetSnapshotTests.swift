import Foundation
import Testing
@testable import SubscriptionCore

private let rates = ExchangeRates(base: "USD", date: "2026-12-30", rates: ["IDR": 16000])

private func sub(_ name: String, _ price: Decimal, _ currency: String = "IDR", on date: String,
                 paid: Set<String> = []) -> SubscriptionInfo {
    var info = SubscriptionInfo(name: name, price: price, currency: currency, anchor: day(date))
    info.paidDays = paid
    return info
}

@Test func widgetListsUnpaidChargesNearestFirst() {
    let subs = [sub("Netflix", 186000, on: "2027-01-09"), sub("Claude", 20, "USD", on: "2027-01-03"),
                sub("Sudah", 1, on: "2027-01-02", paid: ["2027-01-02"])]
    let snapshot = widgetSnapshot(subs, today: day("2027-01-01"), currency: "IDR", language: .id, rates: rates, calendar: cal)

    #expect(snapshot.items.prefix(2).map(\.title) == ["Claude", "Netflix"])
    #expect(snapshot.items[0].price == "USD 20.00")
    #expect(!snapshot.items.contains { $0.title == "Sudah" && $0.date == day("2027-01-02") })
}

@Test func widgetAddsUpWhatIsDueInTheComingDays() throws {
    let subs = [sub("Netflix", 186000, on: "2027-01-09"), sub("Claude", 20, "USD", on: "2027-01-03")]
    let snapshot = widgetSnapshot(subs, today: day("2027-01-01"), currency: "IDR", language: .id, rates: rates, calendar: cal)

    #expect(snapshot.due(within: 7, of: day("2027-01-01"), calendar: cal) == Money(amount: 320000, currency: "IDR"))
    #expect(snapshot.due(within: 7, of: day("2027-01-04"), calendar: cal) == Money(amount: 186000, currency: "IDR"))
    // It is read by another process, so it has to survive the round trip.
    let read = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
    #expect(read == snapshot)
}
