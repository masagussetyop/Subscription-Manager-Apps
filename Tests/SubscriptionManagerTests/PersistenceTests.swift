import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

@MainActor @Test func applyThenInfoRoundTrips() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    container.mainContext.insert(method)
    let info = SubscriptionInfo(
        name: "Netflix", price: Decimal(string: "9.99")!, currency: "USD", idrEstimate: 165000,
        cycle: .months(3), anchor: appCalendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)),
        method: method.info, category: "Hiburan", status: .trial,
        trialEnd: appCalendar.startOfDay(for: Date(timeIntervalSince1970: 1_801_000_000)), notes: "n", cancelURL: "u")
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    record.apply(info, method: method)
    try container.mainContext.save()
    var read = record.info
    read.id = info.id
    // Stamped by the record when it is added, not something an edit carries.
    #expect(read.trackedFrom != nil)
    read.trackedFrom = nil
    #expect(read == info)
}

@MainActor @Test func deletingMethodKeepsSubscriptions() throws {
    let container = try makeContainer(inMemory: true)
    let context = container.mainContext
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    context.insert(method)
    let record = SubscriptionRecord()
    context.insert(record)
    record.apply(SubscriptionInfo(name: "x", price: 1, anchor: Date()), method: method)
    try context.save()

    context.delete(method)
    try context.save()

    let left = try context.fetch(FetchDescriptor<SubscriptionRecord>())
    #expect(left.count == 1)
    #expect(left.first?.method == nil)
}
