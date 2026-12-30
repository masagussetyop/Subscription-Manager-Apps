import Foundation
import Testing
@testable import SubscriptionCore

private func netflix(paid: Set<String> = [], trackedFrom: String? = nil) -> SubscriptionInfo {
    var sub = SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2026-10-05"))
    sub.paidDays = paid
    sub.trackedFrom = trackedFrom.map { day($0) }
    return sub
}

private func overdue(_ sub: SubscriptionInfo, today: String) -> [String] {
    overdueCharges(for: [sub], since: day("2026-12-01"), today: day(today), calendar: cal)
        .map { dayKey($0.date, calendar: cal) }
}

@Test func unpaidChargesOfEarlierMonthsStayUntilTicked() {
    #expect(overdue(netflix(), today: "2027-02-10") == ["2026-12-05", "2027-01-05"])
    #expect(overdue(netflix(paid: ["2026-12-05"]), today: "2027-02-10") == ["2027-01-05"])
}

@Test func thisMonthIsNotOverdueAndNothingBeforeTrackingStarted() {
    #expect(overdue(netflix(), today: "2026-12-31") == [])
}

@Test func aSubscriptionAddedLaterHasNoOlderDebts() {
    #expect(overdue(netflix(trackedFrom: "2027-01-20"), today: "2027-02-10") == ["2027-01-05"])
}
