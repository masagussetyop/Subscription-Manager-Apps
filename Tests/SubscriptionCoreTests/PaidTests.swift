import Foundation
import Testing
@testable import SubscriptionCore

private func netflix(paid: Set<String> = []) -> SubscriptionInfo {
    var sub = SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2027-01-05"))
    sub.paidDays = paid
    return sub
}

@Test func paidIsPerChargeDate() {
    let due = charges(for: [netflix(paid: ["2027-01-05"])], from: day("2027-01-01"), through: day("2027-02-28"), calendar: cal)
    #expect(due.map { $0.isPaid(calendar: cal) } == [true, false])
}

@Test func noReminderForAPaidCharge() {
    let reminders = planReminders([netflix(paid: ["2027-01-05"])], now: day("2026-12-20"), calendar: cal)
    #expect(!reminders.contains { $0.id.contains("2027-01-05") })
    #expect(reminders.contains { $0.id.contains("2027-02-05") })
}
