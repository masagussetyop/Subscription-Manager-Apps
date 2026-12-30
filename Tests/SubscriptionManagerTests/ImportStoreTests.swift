import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

@MainActor @Test func importMatchesMethodsAndSkipsDuplicates() throws {
    let container = try makeContainer(inMemory: true)
    let context = container.mainContext
    context.insert(PaymentMethodRecord(name: "BCA Debit", kind: .debit))
    let existing = SubscriptionRecord()
    context.insert(existing)
    existing.apply(SubscriptionInfo(name: "Netflix", price: 1, anchor: Date()), method: nil)

    func info(_ name: String, _ method: String) -> SubscriptionInfo {
        SubscriptionInfo(name: name, price: 1, anchor: Date(), method: PaymentMethodInfo(name: method))
    }
    let incoming = [info("netflix", "bca debit"), info("Spotify", "bca debit"), info("iCloud", "Jago"), info("Max", "jago")]
    let added = try importSubscriptions(incoming, includeDuplicates: false, into: context)

    #expect(added == 3)
    #expect(try context.fetch(FetchDescriptor<SubscriptionRecord>()).count == 4)
    #expect(try context.fetch(FetchDescriptor<PaymentMethodRecord>()).map(\.name).sorted() == ["BCA Debit", "Jago"])
}
