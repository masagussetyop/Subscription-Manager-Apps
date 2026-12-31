import Foundation

public enum BillingCycle: Codable, Hashable, Sendable {
    case weekly
    case months(Int)
    case yearly
}

/// Recurring runs until stopped, fixed ends after a set number of payments, one-time is paid once.
public enum PaymentType: String, Codable, CaseIterable, Sendable {
    case recurring, fixed
    case oneTime = "one-time"
}

public enum SubStatus: String, Codable, CaseIterable, Sendable {
    case active, trial, paused, cancelled
}

public enum MethodKind: String, Codable, CaseIterable, Sendable {
    case debit, credit, ewallet, other

    public var isCard: Bool { self == .debit || self == .credit }
}

public enum CardNetwork: String, Codable, CaseIterable, Sendable {
    case visa, mastercard

    public var label: String { self == .visa ? "Visa" : "Mastercard" }
}

public struct PaymentMethodInfo: Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var kind: MethodKind
    /// What the user last said is on the card, less the charges ticked since. nil when not tracked.
    public var balance: Money?

    public init(id: UUID = UUID(), name: String, kind: MethodKind = .other, balance: Money? = nil) {
        self.balance = balance
        self.id = id
        self.name = name
        self.kind = kind
    }
}

/// Days a subscription was paused or stopped: from `from` up to, not including, `to`. Both are `dayKey` strings.
public struct Pause: Hashable, Sendable {
    public var from: String
    public var to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }
}

/// What was billed for days before `until`.
public struct OldPrice: Hashable, Sendable {
    public var until: String
    public var money: Money

    public init(until: String, money: Money) {
        self.until = until
        self.money = money
    }
}

public struct SubscriptionInfo: Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var price: Decimal
    public var currency: String
    public var idrEstimate: Decimal?
    public var cycle: BillingCycle
    public var anchor: Date
    public var method: PaymentMethodInfo?
    public var category: String
    public var status: SubStatus
    public var trialEnd: Date?
    public var notes: String
    public var cancelURL: String
    /// Charge dates ticked as paid, as `dayKey` strings.
    public var paidDays: Set<String> = []
    /// What each ticked day was billed, so a later price change does not rewrite history.
    public var paidAmounts: [String: Money] = [:]
    /// Nothing unpaid from these days is owed.
    public var pauses: [Pause] = []
    /// Earlier prices, so a price change does not rewrite what is still unpaid.
    public var oldPrices: [OldPrice] = []
    /// The day it was paused or stopped, while it still is; empty when unknown.
    public var stoppedOn = ""
    /// Billing days dismissed as never charged.
    public var skippedDays: Set<String> = []
    /// When it was added here; nil for records older than overdue tracking.
    public var trackedFrom: Date?
    /// When it was last confirmed as still in use.
    public var checkedAt: Date?
    /// Which account this is when a service is paid for more than once, e.g. "Rumah".
    public var account = ""
    public var type = PaymentType.recurring
    /// How many payments a fixed one has; 0 otherwise.
    public var paymentCount = 0
    /// Who subscribes when I only chip in; the price is then my share. Empty when I pay the bill.
    public var owner = ""
    /// People who split the bill with me; empty when it is mine alone.
    public var members: [Member] = []
    /// `paymentKey` to the day that person paid me.
    public var memberPaid: [String: String] = [:]

    public init(id: UUID = UUID(), name: String, price: Decimal, currency: String = "IDR",
                idrEstimate: Decimal? = nil, cycle: BillingCycle = .months(1), anchor: Date,
                method: PaymentMethodInfo? = nil, category: String = "", status: SubStatus = .active,
                trialEnd: Date? = nil, notes: String = "", cancelURL: String = "") {
        self.id = id
        self.name = name
        self.price = price
        self.currency = currency
        self.idrEstimate = idrEstimate
        self.cycle = cycle
        self.anchor = anchor
        self.method = method
        self.category = category
        self.status = status
        self.trialEnd = trialEnd
        self.notes = notes
        self.cancelURL = cancelURL
    }
}

extension SubscriptionInfo {
    /// The name as shown: with the account label when there is one.
    public var title: String {
        let label = account.trimmingCharacters(in: .whitespaces)
        return label.isEmpty ? name : "\(name) · \(label)"
    }
}

/// Running subscriptions to the same service, whatever their account label.
public func sameService(as name: String, in subs: [SubscriptionInfo], excluding id: UUID?) -> [SubscriptionInfo] {
    func key(_ value: String) -> String {
        let slug = logoSlug(value)
        return slug.isEmpty ? value.trimmingCharacters(in: .whitespaces).lowercased() : slug
    }
    let wanted = key(name)
    guard !wanted.isEmpty else { return [] }
    return subs.filter { $0.id != id && ($0.status == .active || $0.status == .trial) && key($0.name) == wanted }
}
