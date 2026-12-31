import Foundation
import Testing
@testable import SubscriptionManager

private func date(_ d: Int, _ hour: Int) -> Date {
    appCalendar.date(from: DateComponents(year: 2027, month: 1, day: d, hour: hour, minute: 5))!
}

@Test func lastSyncSaysWhenAndHowMuch() {
    #expect(lastSyncText(nil, count: 0, today: date(9, 12), .id) == "Belum pernah")
    let today = lastSyncText(date(9, 8), count: 14, today: date(9, 12), .id)
    #expect(today.hasPrefix("Hari ini, 08.05"))
    #expect(today.hasSuffix("14 acara"))
    let earlier = lastSyncText(date(7, 8), count: 1, today: date(9, 12), .en)
    #expect(earlier.contains("Jan") && earlier.hasSuffix("1 event"))
}
