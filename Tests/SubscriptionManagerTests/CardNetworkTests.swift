import Foundation
import SwiftData
import SubscriptionCore
import Testing
@testable import SubscriptionManager

@MainActor @Test func theCardNetworkSurvivesABackup() throws {
    let source = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    source.mainContext.insert(method)
    method.network = .mastercard
    let data = try Backup.make(source.mainContext, trackingSince: Date())

    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext)
    let restored = try #require(try target.mainContext.fetch(FetchDescriptor<PaymentMethodRecord>()).first)
    #expect(restored.network == .mastercard)
}

@MainActor @Test func onlyCardsHaveANetwork() {
    let method = PaymentMethodRecord(name: "GoPay", kind: .debit)
    method.network = .visa
    method.kind = .ewallet
    #expect(method.network == nil)
    method.kind = .credit
    #expect(method.network == .visa)
}
