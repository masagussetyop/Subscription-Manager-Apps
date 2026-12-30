import Foundation
import Testing
@testable import SubscriptionManager

private let response = Data(#"{"amount":1.0,"base":"USD","date":"2026-12-30","rates":{"IDR":16000,"EUR":0.8}}"#.utf8)
private final class Calls: @unchecked Sendable { var count = 0 }
private func defaults() -> UserDefaults { UserDefaults(suiteName: UUID().uuidString)! }

@MainActor @Test func keepsRatesAndFetchesAtMostTwiceADay() async {
    let store = defaults(), calls = Calls(), start = Date()
    let fetch: RateStore.Fetch = { calls.count += 1; return response }
    let first = RateStore(defaults: store, fetch: fetch)
    await first.refresh(now: start)
    await first.refresh(now: start.addingTimeInterval(3600))
    #expect(calls.count == 1)
    #expect(first.rates?.rates["IDR"] == 16000)
    #expect(RateStore(defaults: store, fetch: fetch).rates?.date == "2026-12-30")
    await first.refresh(now: start.addingTimeInterval(13 * 3600))
    #expect(calls.count == 2)
}

@MainActor @Test func failedOrDisabledFetchKeepsTheOldRates() async {
    let store = defaults()
    await RateStore(defaults: store, fetch: { response }).refresh()
    let offline = RateStore(defaults: store, fetch: { nil })
    await offline.refresh(force: true)
    #expect(offline.rates?.date == "2026-12-30")
    #expect(offline.failed)
    let calls = Calls()
    store.set(false, forKey: "autoRates")
    await RateStore(defaults: store, fetch: { calls.count += 1; return response }).refresh(force: true)
    #expect(calls.count == 0)
}
