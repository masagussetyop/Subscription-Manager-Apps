import Foundation
import SubscriptionCore
import Testing
@testable import SubscriptionManager

private let today = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 10))!

private func sub(_ name: String, _ price: Decimal, day: Int, currency: String = "IDR") -> SubscriptionInfo {
    SubscriptionInfo(name: name, price: price, currency: currency,
                     anchor: appCalendar.date(from: DateComponents(year: 2027, month: 1, day: day))!)
}

private func due(_ subs: [SubscriptionInfo], _ language: Language = .en) -> String {
    spokenDue(subs, today: today, currency: "IDR", language: language, rates: nil)
}

@Test func nothingDueIsSaidPlainly() {
    #expect(due([sub("Netflix", 100, day: 30)]) == "Nothing is due in the next 7 days.")
}

@Test func dueNamesTheTotalAndTheCharges() {
    let subs = [sub("Netflix", 186_000, day: 12), sub("Spotify", 55_000, day: 15)]
    #expect(due(subs) == "Rp241.000 is due in the next 7 days: Netflix, Spotify.")
    #expect(due(subs, .id) == "Disiapkan 7 hari: Rp241.000 untuk Netflix, Spotify.")
}

@Test func aTickedChargeIsNotSpoken() {
    var paid = sub("Netflix", 186_000, day: 12)
    paid.paidDays = [dayKey(paid.anchor, calendar: appCalendar)]
    #expect(due([paid]) == "Nothing is due in the next 7 days.")
}

@Test func aLongListIsCutShort() {
    let subs = ["A", "B", "C", "D", "E"].map { sub($0, 1000, day: 12) }
    #expect(due(subs) == "Rp5.000 is due in the next 7 days: A, B, C and 2 more.")
}

@Test func aChargeWithoutARateKeepsItsOwnCurrency() {
    let subs = [sub("Netflix", 1000, day: 12), sub("Claude", 20, day: 12, currency: "USD")]
    #expect(due(subs).hasPrefix("Rp1.000 + USD 20.00 is due"))
}

@Test func monthlyCostIsSpoken() {
    let subs = [sub("Netflix", 186_000, day: 30), sub("Spotify", 55_000, day: 30)]
    #expect(spokenMonthly(subs, today: today, currency: "IDR", language: .en, rates: nil)
            == "Your subscriptions cost Rp241.000 a month.")
    #expect(spokenMonthly([], today: today, currency: "IDR", language: .id, rates: nil)
            == "Langganan kamu Rp0 per bulan.")
}

@MainActor @Test func spokenSettingsAreReadFromWhatIsSaved() throws {
    let name = "spoken-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }

    #expect(spokenSettings(defaults).currency == "IDR")
    #expect(spokenSettings(defaults).language == .id)
    #expect(spokenSettings(defaults).rates == nil)

    defaults.set("USD", forKey: "currency")
    defaults.set("en", forKey: "language")
    defaults.set(try JSONEncoder().encode(ExchangeRates(base: "USD", date: "2027-01-08", rates: ["IDR": 16000])),
                 forKey: "rates")
    #expect(spokenSettings(defaults).currency == "USD")
    #expect(spokenSettings(defaults).language == .en)
    #expect(spokenSettings(defaults).rates?.rates["IDR"] == 16000)
}
