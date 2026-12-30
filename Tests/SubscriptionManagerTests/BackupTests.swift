import Foundation
import Testing
import SwiftData
import SubscriptionCore
@testable import SubscriptionManager

@MainActor private func filled() throws -> ModelContainer {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    container.mainContext.insert(method)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    record.apply(SubscriptionInfo(name: "Netflix", price: Decimal(string: "9.99")!, currency: "USD",
                                  cycle: .yearly, anchor: Date(timeIntervalSince1970: 1_800_000_000),
                                  category: "Hiburan", notes: "n"), method: method)
    record.paidDays = ["2027-01-15"]
    try container.mainContext.save()
    return container
}

@MainActor private func subscriptions(_ container: ModelContainer) throws -> [SubscriptionRecord] {
    try container.mainContext.fetch(FetchDescriptor<SubscriptionRecord>())
}

@MainActor private func methods(_ container: ModelContainer) throws -> [PaymentMethodRecord] {
    try container.mainContext.fetch(FetchDescriptor<PaymentMethodRecord>())
}

@MainActor @Test func backupRestoresEverythingIntoAnEmptyStore() throws {
    let source = try filled()
    let since = Date(timeIntervalSince1970: 1_796_000_000)
    let backup = try Backup.read(Backup.make(source.mainContext, trackingSince: since))
    let target = try makeContainer(inMemory: true)
    try backup.restore(into: target.mainContext)

    let restored = try #require(try subscriptions(target).first)
    let original = try #require(try subscriptions(source).first)
    #expect(restored.info == original.info)
    #expect(try methods(target).map(\.kind) == [.debit])
    #expect(backup.trackingSince == since)
}

@MainActor @Test func restoringTwiceAddsNothingAndKeepsNewerEntries() throws {
    let container = try filled()
    let backup = try Backup.read(Backup.make(container.mainContext, trackingSince: Date()))
    let extra = SubscriptionRecord()
    extra.name = "Spotify"
    container.mainContext.insert(extra)
    try subscriptions(container).first { $0.name == "Netflix" }?.name = "Changed"

    try backup.restore(into: container.mainContext)
    try backup.restore(into: container.mainContext)

    #expect(try subscriptions(container).map(\.name).sorted() == ["Netflix", "Spotify"])
    #expect(try methods(container).count == 1)
}

@MainActor @Test func aMethodWithTheSameNameIsReused() throws {
    let source = try filled()
    let backup = try Backup.read(Backup.make(source.mainContext, trackingSince: Date()))
    let target = try makeContainer(inMemory: true)
    target.mainContext.insert(PaymentMethodRecord(name: "bca debit", kind: .debit))
    try backup.restore(into: target.mainContext)
    #expect(try methods(target).count == 1)
    #expect(try subscriptions(target).first?.method != nil)
}

@MainActor @Test func otherFilesAreRefused() throws {
    #expect(throws: (any Error).self) { try Backup.read(Data("name,price".utf8)) }
    #expect(throws: (any Error).self) {
        try Backup.read(Data(#"{"version":99,"methods":[],"subscriptions":[]}"#.utf8))
    }
}
