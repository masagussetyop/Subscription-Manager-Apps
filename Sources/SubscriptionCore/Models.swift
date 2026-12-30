import Foundation

public enum BillingCycle: Codable, Hashable, Sendable {
    case weekly
    case months(Int)
    case yearly
}

public enum SubStatus: String, Codable, CaseIterable, Sendable {
    case active, trial, paused, cancelled
}

public enum MethodKind: String, Codable, CaseIterable, Sendable {
    case debit, credit, ewallet, other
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
    /// When it was added here; nil for records older than overdue tracking.
    public var trackedFrom: Date?
    /// When it was last confirmed as still in use.
    public var checkedAt: Date?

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
