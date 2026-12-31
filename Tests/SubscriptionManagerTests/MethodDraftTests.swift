import Foundation
import SwiftData
import SubscriptionCore
import Testing
@testable import SubscriptionManager

@MainActor private func tickedMethod() throws -> (ModelContainer, PaymentMethodRecord, SubscriptionRecord) {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA", kind: .debit)
    let subscription = SubscriptionRecord()
    container.mainContext.insert(method)
    container.mainContext.insert(subscription)
    subscription.method = method
    method.setBalance(100000, currency: "IDR")
    subscription.deducted = ["2026-12-01 50000 IDR"]
    return (container, method, subscription)
}

@MainActor @Test func editingTheNameLeavesTheBalanceAndItsTicksAlone() throws {
    let (container, method, subscription) = try tickedMethod()
    var draft = MethodDraft(method, currency: "USD")
    draft.name = "  BCA Debit "
    draft.network = .visa
    draft.apply(to: method)
    #expect(method.name == "BCA Debit")
    #expect(method.network == .visa)
    #expect(method.balance == 100000 && method.balanceCurrency == "IDR")
    #expect(subscription.deducted == ["2026-12-01 50000 IDR"])
    _ = container
}

@MainActor @Test func aNewBalanceReplacesTheTicksAndAnEmptyOneStopsTracking() throws {
    let (container, method, subscription) = try tickedMethod()
    var draft = MethodDraft(method, currency: "IDR")
    draft.balanceText = "250.000"
    draft.apply(to: method)
    #expect(method.balance == 250000)
    #expect(subscription.deducted.isEmpty)
    draft.balanceText = ""
    draft.apply(to: method)
    #expect(method.balance == nil)
    _ = container
}

@Test func aMethodNeedsAName() {
    var draft = MethodDraft(currency: "IDR")
    #expect(!draft.isValid)
    draft.name = "GoPay"
    #expect(draft.isValid)
}
