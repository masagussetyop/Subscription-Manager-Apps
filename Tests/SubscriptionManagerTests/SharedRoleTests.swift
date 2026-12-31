import Foundation
import SwiftData
import SubscriptionCore
import Testing
@testable import SubscriptionManager

private func contributorDraft() -> SubscriptionDraft {
    var draft = SubscriptionDraft()
    draft.name = "Netflix"
    draft.priceText = "50.000"
    draft.shared = true
    draft.members = [MemberDraft(name: "Ani")]
    draft.role = .contributor
    draft.ownerName = " Budi "
    return draft
}

@Test func asAContributorThePriceIsMyShareAndNobodyOwesMe() throws {
    let info = try #require(contributorDraft().build())
    #expect(info.owner == "Budi")
    #expect(info.members.isEmpty)
    #expect(myShare(info).amount == 50000)
    #expect(SubscriptionDraft(info).role == .contributor && SubscriptionDraft(info).shared)
}

@Test func aContributorNamesWhoTheyPayAndAnOwnerHasNoOne() {
    var draft = contributorDraft()
    draft.ownerName = "  "
    #expect(draft.build() == nil)
    draft.role = .owner
    draft.ownerName = "Budi"
    #expect(draft.build()?.owner == "")
    draft.shared = false
    draft.role = .contributor
    #expect(draft.build()?.owner == "")
}

@MainActor @Test func whoIPaySurvivesSavingAndABackup() throws {
    let source = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    source.mainContext.insert(record)
    record.apply(try #require(contributorDraft().build()), method: nil)
    let data = try Backup.make(source.mainContext, trackingSince: Date())

    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext)
    #expect(try target.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first?.info.owner == "Budi")
}
