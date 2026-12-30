import Foundation
import SubscriptionCore

/// Form state; `build` returns nil while something required is missing.
struct SubscriptionDraft {
    var name = ""
    var priceText = ""
    var currency = "IDR"
    var estimateText = ""
    var cycle: BillingCycle = .months(1)
    var anchor = Date()
    var category = ""
    var status: SubStatus = .active
    var trialEnd = Date()
    var notes = ""
    var cancelURL = ""

    init() {}

    init(_ info: SubscriptionInfo) {
        name = info.name
        priceText = amountText(info.price).replacingOccurrences(of: ".", with: ",")
        currency = info.currency
        estimateText = info.idrEstimate.map { amountText($0).replacingOccurrences(of: ".", with: ",") } ?? ""
        cycle = info.cycle
        anchor = info.anchor
        category = info.category
        status = info.status
        trialEnd = info.trialEnd ?? info.anchor
        notes = info.notes
        cancelURL = info.cancelURL
    }

    func build() -> SubscriptionInfo? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let price = parseAmount(priceText), price > 0,
              currency != "IDR" || isWholeRupiah(price) else { return nil }
        var estimate: Decimal?
        if currency != "IDR", !estimateText.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let value = parseAmount(estimateText) else { return nil }
            estimate = value
        }
        let isTrial = status == .trial
        return SubscriptionInfo(
            name: name, price: price, currency: currency, idrEstimate: estimate, cycle: cycle,
            anchor: isTrial ? trialEnd : anchor, category: category, status: status,
            trialEnd: isTrial ? trialEnd : nil, notes: notes, cancelURL: cancelURL)
    }
}
