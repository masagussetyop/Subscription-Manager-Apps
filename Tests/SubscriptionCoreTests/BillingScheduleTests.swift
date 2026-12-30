import Foundation
import Testing
@testable import SubscriptionCore

private func next(_ anchor: String, _ cycle: BillingCycle, from: String,
                  status: SubStatus = .active, trialEnd: String? = nil) -> Date? {
    let sub = SubscriptionInfo(name: "x", price: 1, cycle: cycle, anchor: day(anchor),
                               status: status, trialEnd: trialEnd.map { day($0) })
    return nextChargeDate(for: sub, onOrAfter: day(from), calendar: cal)
}

@Test func monthEndClampsWithoutDrifting() {
    #expect(next("2027-01-31", .months(1), from: "2027-02-01") == day("2027-02-28"))
    #expect(next("2027-01-31", .months(1), from: "2027-03-01") == day("2027-03-31"))
}

@Test func leapDayYearly() {
    #expect(next("2028-02-29", .yearly, from: "2028-03-01") == day("2029-02-28"))
    #expect(next("2028-02-29", .yearly, from: "2031-03-01") == day("2032-02-29"))
}

@Test func weeklyAndBoundaries() {
    #expect(next("2027-01-01", .weekly, from: "2027-01-02") == day("2027-01-08"))
    #expect(next("2027-01-01", .weekly, from: "2027-01-08") == day("2027-01-08"))
    #expect(next("2027-01-01", .weekly, from: "2026-12-01") == day("2027-01-01"))
}

@Test func pausedAndCancelledHaveNoCharge() {
    #expect(next("2027-01-01", .months(1), from: "2027-01-02", status: .paused) == nil)
    #expect(next("2027-01-01", .months(1), from: "2027-01-02", status: .cancelled) == nil)
}

@Test func trialChargesFromTrialEnd() {
    #expect(next("2027-01-01", .months(1), from: "2027-03-01", status: .trial, trialEnd: "2027-03-10") == day("2027-03-10"))
    #expect(next("2027-01-01", .months(1), from: "2027-03-11", status: .trial, trialEnd: "2027-03-10") == day("2027-04-10"))
    #expect(next("2027-01-05", .months(1), from: "2027-01-01", status: .trial) == day("2027-01-05"))
}
