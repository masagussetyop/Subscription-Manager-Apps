import Foundation
import SwiftData
import SubscriptionCore

@Model final class PaymentMethodRecord {
    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = MethodKind.other.rawValue
    @Relationship(deleteRule: .nullify, inverse: \SubscriptionRecord.method)
    var subscriptions: [SubscriptionRecord] = []
    var balance: Decimal?
    var balanceCurrency: String = "IDR"

    /// A typed balance already reflects everything paid so far, so earlier ticks no longer refund it.
    func setBalance(_ amount: Decimal?, currency: String) {
        balance = amount
        balanceCurrency = currency
        for subscription in subscriptions { subscription.deducted = [] }
    }

    init(name: String, kind: MethodKind) {
        self.name = name
        self.kindRaw = kind.rawValue
    }

    var kind: MethodKind {
        get { MethodKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var info: PaymentMethodInfo {
        PaymentMethodInfo(id: id, name: name, kind: kind,
                          balance: balance.map { Money(amount: $0, currency: balanceCurrency) })
    }
}

@Model final class SubscriptionRecord {
    var id: UUID = UUID()
    var name: String = ""
    var price: Decimal = 0
    var currency: String = "IDR"
    var idrEstimate: Decimal?
    /// 0 = weekly, -1 = yearly, otherwise every N months.
    var cycleMonths: Int = 1
    var anchor: Date = Date()
    var method: PaymentMethodRecord?
    var category: String = ""
    var statusRaw: String = SubStatus.active.rawValue
    var trialEnd: Date?
    var notes: String = ""
    var cancelURL: String = ""
    var paidDays: [String] = []
    /// "day=amount" taken off the balance by each tick, so unticking returns exactly that.
    var deducted: [String] = []
    var createdAt: Date?

    init() { createdAt = Date() }

    var info: SubscriptionInfo {
        let cycle: BillingCycle = cycleMonths == 0 ? .weekly : cycleMonths < 0 ? .yearly : .months(cycleMonths)
        var info = SubscriptionInfo(
            id: id, name: name, price: price, currency: currency, idrEstimate: idrEstimate, cycle: cycle,
            anchor: anchor, method: method?.info, category: category,
            status: SubStatus(rawValue: statusRaw) ?? .active, trialEnd: trialEnd, notes: notes, cancelURL: cancelURL)
        info.paidDays = Set(paidDays)
        info.trackedFrom = createdAt
        return info
    }

    func setPaid(_ paid: Bool, on date: Date, rates: ExchangeRates? = nil) {
        let key = dayKey(date, calendar: appCalendar)
        let wasPaid = paidDays.contains(key)
        paidDays.removeAll { $0 == key }
        if paid { paidDays.append(key) }
        guard paid != wasPaid, let method, let balance = method.balance else { return }
        if paid {
            guard let value = convert(effectiveMoney(info), to: method.balanceCurrency, rates: rates)?.amount else { return }
            method.balance = balance - value
            deducted.append("\(key)=\(value)")
        } else if let entry = deducted.first(where: { $0.hasPrefix(key + "=") }),
                  let value = Decimal(string: String(entry.dropFirst(key.count + 1)), locale: Locale(identifier: "en_US_POSIX")) {
            method.balance = balance + value
            deducted.removeAll { $0 == entry }
        }
    }

    func apply(_ info: SubscriptionInfo, method: PaymentMethodRecord?) {
        name = info.name
        price = info.price
        currency = info.currency
        idrEstimate = info.idrEstimate
        switch info.cycle {
        case .weekly: cycleMonths = 0
        case .yearly: cycleMonths = -1
        case .months(let n): cycleMonths = max(n, 1)
        }
        anchor = info.anchor
        if self.method?.id != method?.id { deducted = [] }
        self.method = method
        category = info.category
        statusRaw = info.status.rawValue
        trialEnd = info.trialEnd
        notes = info.notes
        cancelURL = info.cancelURL
    }
}

func makeContainer(inMemory: Bool) throws -> ModelContainer {
    let schema = Schema([PaymentMethodRecord.self, SubscriptionRecord.self])
    let configuration: ModelConfiguration
    if inMemory {
        configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    } else {
        // The app is not sandboxed, so give the store its own folder.
        let folder = URL.applicationSupportDirectory.appending(path: "SubscriptionManager", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        configuration = ModelConfiguration(schema: schema, url: folder.appending(path: "data.store"))
    }
    return try ModelContainer(for: schema, configurations: configuration)
}
