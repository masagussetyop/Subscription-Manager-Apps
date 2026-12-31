import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

@MainActor @Test func theTypeSurvivesSavingAndBackup() throws {
    let source = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    source.mainContext.insert(record)
    var info = SubscriptionInfo(name: "Laptop", price: 500000, anchor: Date())
    info.type = .fixed
    info.paymentCount = 12
    record.apply(info, method: nil)
    let data = try Backup.make(source.mainContext, trackingSince: Date())

    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext)
    let restored = try #require(try target.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first)
    #expect(restored.info.type == .fixed)
    #expect(restored.info.paymentCount == 12)
}

@Test func aFixedDraftNeedsANumberAndAOneTimeHasNoTrial() {
    var draft = SubscriptionDraft()
    draft.name = "Laptop"
    draft.priceText = "500000"
    draft.type = .fixed
    draft.paymentsText = ""
    #expect(draft.build() == nil)
    draft.paymentsText = "12"
    #expect(draft.build()?.paymentCount == 12)

    draft.type = .oneTime
    draft.status = .trial
    #expect(draft.build()?.status == .active)
}
