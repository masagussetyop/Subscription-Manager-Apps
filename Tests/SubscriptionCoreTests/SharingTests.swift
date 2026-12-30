import Foundation
import Testing
@testable import SubscriptionCore

private func member(_ name: String, _ amount: Decimal? = nil, since: String = "2026-12-01") -> Member {
    Member(name: name, amount: amount, since: day(since))
}

private func netflix(_ members: [Member], price: Decimal = 186000, status: SubStatus = .active) -> SubscriptionInfo {
    var info = SubscriptionInfo(name: "Netflix", price: price, anchor: day("2026-12-05"), status: status)
    info.members = members
    return info
}

@Test func theBillIsSplitEvenlyIncludingMe() {
    let sub = netflix([member("Budi"), member("Sari")])
    #expect(shares(of: sub).map(\.amount) == [62000, 62000])
    #expect(myShare(sub) == Money(amount: 62000, currency: "IDR"))
}

@Test func fixedAmountsComeOffFirstAndITakeTheRounding() {
    let sub = netflix([member("Budi", 100000), member("Sari")], price: 186001)
    #expect(shares(of: sub).map(\.amount) == [100000, 43000])
    #expect(myShare(sub).amount == 43001)
}

@Test func totalsCountOnlyMyShare() {
    let sub = netflix([member("Budi"), member("Sari")])
    #expect(monthlyTotals([sub]) == ["IDR": 62000])
    // The card is still charged in full.
    #expect(effectiveMoney(sub).amount == 186000)
}

@Test func debtsListUnpaidPeriodsSinceEachPersonJoined() {
    let budi = member("Budi"), sari = member("Sari", since: "2027-01-01")
    var sub = netflix([budi, sari])
    sub.memberPaid = [paymentKey(budi.id, "2026-12-05"): "2026-12-06"]
    let owed = debts(for: [sub], today: day("2027-01-10"), calendar: cal)

    #expect(owed.map(\.member.name) == ["Budi", "Sari"])
    #expect(owed.map(\.days) == [["2027-01-05"], ["2027-01-05"]])
    #expect(owed.map(\.amount.amount) == [62000, 62000])
}

@Test func periodsIncludeWhatCanBePaidInAdvance() {
    let budi = member("Budi")
    let days = periods(for: netflix([budi]), member: budi, today: day("2026-12-31"), ahead: 3, calendar: cal)
    #expect(days == ["2026-12-05", "2027-01-05", "2027-02-05", "2027-03-05"])
}

@Test func aStoppedSubscriptionStillOwesWhatIPaidFor() {
    let budi = member("Budi")
    var sub = netflix([budi], status: .cancelled)
    sub.paidDays = ["2026-12-05"]
    #expect(debts(for: [sub], today: day("2027-02-10"), calendar: cal).map(\.days) == [["2026-12-05"]])
}
