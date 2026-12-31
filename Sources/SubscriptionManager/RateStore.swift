import Foundation
import SubscriptionCore

/// Daily European Central Bank rates via Frankfurter, kept for offline use. Nothing about the user is sent.
@MainActor @Observable final class RateStore {
    typealias Fetch = @Sendable () async -> Data?

    private(set) var rates: ExchangeRates?
    private(set) var failed = false
    /// Reminders and the widget hold converted amounts, so new rates redo them.
    @ObservationIgnored var onChange: (() -> Void)?
    private let defaults: UserDefaults
    private let fetch: Fetch

    init(defaults: UserDefaults = .standard, fetch: @escaping Fetch = RateStore.download) {
        self.defaults = defaults
        self.fetch = fetch
        rates = defaults.data(forKey: "rates").flatMap { try? JSONDecoder().decode(ExchangeRates.self, from: $0) }
    }

    func refresh(force: Bool = false, now: Date = Date()) async {
        guard defaults.object(forKey: "autoRates") as? Bool ?? true else { return }
        let last = defaults.object(forKey: "ratesFetched") as? Date
        if !force, rates != nil, let last, now.timeIntervalSince(last) < 12 * 3600 { return }
        guard let data = await fetch(), let fresh = try? JSONDecoder().decode(ExchangeRates.self, from: data),
              !fresh.rates.isEmpty else {
            failed = true
            return
        }
        rates = fresh
        failed = false
        defaults.set(data, forKey: "rates")
        defaults.set(now, forKey: "ratesFetched")
        onChange?()
    }

    nonisolated static let download: Fetch = {
        guard let url = URL(string: "https://api.frankfurter.dev/v1/latest?base=USD"),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
