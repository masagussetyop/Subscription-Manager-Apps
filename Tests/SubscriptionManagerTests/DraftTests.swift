import Foundation
import Testing
import SubscriptionCore
@testable import SubscriptionManager

private var valid: SubscriptionDraft {
    var d = SubscriptionDraft()
    d.name = " Netflix "
    d.priceText = "186.000"
    return d
}

@Test func validDraftBuilds() {
    #expect(valid.build()?.name == "Netflix")
    #expect(valid.build()?.price == 186000)
}

@Test func nameAndPositivePriceRequired() {
    var d = valid
    d.name = "  "
    #expect(d.build() == nil)
    d = valid
    d.priceText = "0"
    #expect(d.build() == nil)
}

@Test func trialChargesStartAtTrialEnd() {
    var d = valid
    d.status = .trial
    d.trialEnd = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(d.build()?.trialEnd == d.trialEnd)
    #expect(d.build()?.anchor == d.trialEnd)
}

@Test func estimateOnlyForForeignCurrency() {
    var d = valid
    d.estimateText = "165000"
    #expect(d.build()?.idrEstimate == nil)
    d.currency = "USD"
    #expect(d.build()?.idrEstimate == 165000)
    d.estimateText = "abc"
    #expect(d.build() == nil)
}

@Test(arguments: ["12.345", "1234.567", "0.125", "9.99", "186000"])
func resavingUnchangedKeepsAmounts(text: String) {
    let amount = Decimal(string: text)!
    let info = SubscriptionInfo(name: "x", price: amount, currency: "USD", idrEstimate: amount, anchor: Date())
    let rebuilt = SubscriptionDraft(info).build()
    #expect(rebuilt?.price == amount)
    #expect(rebuilt?.idrEstimate == amount)
}

@Test func rupiahWithFractionRejected() {
    var d = valid
    d.priceText = "54.99"
    #expect(d.build() == nil)
}

@Test func sharedDraftKeepsNamedPeopleAndRejectsAnOverspentSplit() {
    var d = valid
    d.shared = true
    d.members = [MemberDraft(name: "Budi"), MemberDraft(name: "  ")]
    #expect(d.build()?.members.map(\.name) == ["Budi"])

    d.members = [MemberDraft(name: "Budi", amountText: "200.000")]
    #expect(d.build() == nil)
    d.shared = false
    #expect(d.build()?.members.isEmpty == true)
}
