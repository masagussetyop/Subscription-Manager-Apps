import Foundation
import Testing
@testable import SubscriptionCore

private func sub(_ type: PaymentType, count: Int = 0, on date: String = "2027-01-15") -> SubscriptionInfo {
    var info = SubscriptionInfo(name: "Laptop", price: 120, currency: "USD", anchor: day(date))
    info.type = type
    info.paymentCount = count
    return info
}

private func dates(_ info: SubscriptionInfo) -> [Date] {
    charges(for: [info], from: day("2027-01-01"), through: day("2027-12-31"), calendar: cal).map(\.date)
}

@Test func aFixedSubscriptionStopsAfterItsLastPayment() {
    #expect(dates(sub(.fixed, count: 3)) == [day("2027-01-15"), day("2027-02-15"), day("2027-03-15")])
    #expect(nextChargeDate(for: sub(.fixed, count: 3), onOrAfter: day("2027-03-16"), calendar: cal) == nil)
    #expect(paymentNumber(sub(.fixed, count: 3), today: day("2027-02-20"), calendar: cal) == 2)
    #expect(paymentNumber(sub(.fixed, count: 3), today: day("2028-01-01"), calendar: cal) == 3)
}

@Test func aOneTimePaymentIsChargedOnce() {
    #expect(dates(sub(.oneTime)) == [day("2027-01-15")])
    #expect(nextChargeDate(for: sub(.oneTime), onOrAfter: day("2027-01-16"), calendar: cal) == nil)
}

@Test func totalsCountOnlyWhatStillRepeats() {
    let subs = [sub(.recurring), sub(.fixed, count: 3), sub(.oneTime)]
    #expect(monthlyTotals(subs, today: day("2027-02-01"), calendar: cal) == ["USD": 240])
    // The installment is over, so only the recurring one is left.
    #expect(monthlyTotals(subs, today: day("2027-06-01"), calendar: cal) == ["USD": 120])
}

@Test func onlyRecurringOnesAreAskedAbout() {
    let asked = dueForCheck([sub(.recurring), sub(.fixed, count: 3), sub(.oneTime)], today: day("2027-12-01"),
                            everyDays: 30, since: day("2027-01-01"), calendar: cal)
    #expect(asked.map(\.type) == [.recurring])
}
