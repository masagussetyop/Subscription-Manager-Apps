import Foundation
import Testing
import SwiftData
import SubscriptionCore
@testable import SubscriptionManager

@MainActor @Test func tickingSticksThroughAnEdit() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    let day = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
    record.setPaid(true, on: day)
    record.setPaid(true, on: day)
    #expect(record.paidDays == ["2027-01-05"])
    record.apply(SubscriptionInfo(name: "Netflix", price: 1, anchor: day), method: nil)
    #expect(record.info.paidDays == ["2027-01-05"])
    record.setPaid(false, on: day)
    #expect(record.paidDays.isEmpty)
}
