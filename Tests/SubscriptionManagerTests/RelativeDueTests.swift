import Foundation
import Testing
@testable import SubscriptionManager

@Test func relativeDueWording() {
    let today = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 15))!
    func due(_ days: Int) -> Date { appCalendar.date(byAdding: .day, value: days, to: appCalendar.startOfDay(for: today))! }
    #expect(relativeDue(due(0), today: today, .id) == "Hari ini")
    #expect(relativeDue(due(1), today: today, .id) == "Besok")
    #expect(relativeDue(due(5), today: today, .id) == "5 hari lagi")
    #expect(relativeDue(due(5), today: today, .en) == "in 5 days")
    #expect(relativeDue(due(40), today: today, .id) == shortDate(due(40), .id))
}
