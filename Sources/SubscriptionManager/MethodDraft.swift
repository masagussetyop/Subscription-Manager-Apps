import Foundation
import SubscriptionCore

/// What the payment method form holds before it is saved.
struct MethodDraft {
    var name = ""
    var kind = MethodKind.debit
    var network: CardNetwork?
    var balanceText = ""
    let currency: String
    private var storedBalance = ""

    init(currency: String) {
        self.currency = currency
    }

    /// A tracked balance keeps its own currency; an untracked one uses the app's.
    init(_ method: PaymentMethodRecord, currency: String) {
        self.currency = method.balance == nil ? currency : method.balanceCurrency
        name = method.name
        kind = method.kind
        network = method.network
        if let balance = method.balance {
            storedBalance = (balance < 0 ? "-" : "") + priceInput(abs(balance), currency: self.currency)
        }
        balanceText = storedBalance
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    var isValid: Bool { !trimmedName.isEmpty }

    func apply(to method: PaymentMethodRecord) {
        method.name = trimmedName
        method.kind = kind
        if kind.isCard { method.network = network }
        // Setting a balance forgets what ticks took from it, so only a changed one is written.
        guard balanceText != storedBalance else { return }
        let neutral = currency == "IDR" || currency == "EUR"
            ? balanceText.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            : balanceText.replacingOccurrences(of: ",", with: "")
        method.setBalance(Decimal(string: neutral, locale: Locale(identifier: "en_US_POSIX")), currency: currency)
    }
}
