import Foundation
import SwiftData
import SubscriptionCore

/// Everything the app knows, in one JSON file. Restoring adds and updates; it never deletes.
struct Backup: Codable {
    static let currentVersion = 1

    struct Method: Codable {
        var id: UUID
        var name: String
        var kind: String
        var balance: Decimal?
        var balanceCurrency: String?
        var network: String?
    }

    struct Subscription: Codable {
        var id: UUID
        var name: String
        var price: Decimal
        var currency: String
        var idrEstimate: Decimal?
        var cycleMonths: Int
        var anchor: Date
        var methodID: UUID?
        var category: String
        var status: String
        var trialEnd: Date?
        var notes: String
        var cancelURL: String
        var paidDays: [String]
        var createdAt: Date?
        var deducted: [String]?
        var paidAmounts: [String]?
        var checkedAt: Date?
        var account: String?
        var membersData: Data?
        var memberPayments: [String]?
        var type: String?
        var paymentCount: Int?
        var owner: String?
    }

    struct NewerVersion: LocalizedError {
        var errorDescription: String? { "Backup ini dibuat versi app yang lebih baru. / Made by a newer version of the app." }
    }

    var version = Backup.currentVersion
    var trackingSince: Date?
    var methods: [Method]
    var subscriptions: [Subscription]
    /// Pictures the user chose, by logo name.
    var logos: [String: Data]?

    @MainActor static func make(_ context: ModelContext, trackingSince: Date, logos: LogoStore? = nil) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Backup(trackingSince: trackingSince,
                                         methods: context.fetch(FetchDescriptor<PaymentMethodRecord>()),
                                         subscriptions: context.fetch(FetchDescriptor<SubscriptionRecord>()),
                                         logos: logos))
    }

    static func read(_ data: Data) throws -> Backup {
        let backup = try JSONDecoder().decode(Backup.self, from: data)
        guard backup.version <= currentVersion else { throw NewerVersion() }
        return backup
    }

    /// Entries are matched by id, and methods also by name, so restoring twice changes nothing.
    @MainActor func restore(into context: ModelContext, logos store: LogoStore? = nil, overwrite: Bool = true) throws {
        let existingMethods = try context.fetch(FetchDescriptor<PaymentMethodRecord>())
        var restored: [UUID: PaymentMethodRecord] = [:]
        for method in methods {
            let found = existingMethods.first { $0.id == method.id }
                ?? existingMethods.first { $0.name.caseInsensitiveCompare(method.name) == .orderedSame }
            let record = found ?? PaymentMethodRecord(name: method.name, kind: .other)
            if found == nil {
                record.id = method.id
                context.insert(record)
            }
            restored[method.id] = record
            guard found == nil || overwrite else { continue }
            if let data = logos?[methodLogoKey(method.id)] { try store?.choose(data, for: methodLogoKey(record.id)) }
            record.name = method.name
            record.kindRaw = method.kind
            record.balance = method.balance
            record.balanceCurrency = method.balanceCurrency ?? "IDR"
            record.networkRaw = method.network ?? ""
        }

        let existing = try context.fetch(FetchDescriptor<SubscriptionRecord>())
        for sub in subscriptions {
            let found = existing.first { $0.id == sub.id }
            if found != nil && !overwrite { continue }
            if let data = logos?[sub.name], overwrite || store?.hasChosen(sub.name) == false {
                try store?.choose(data, for: sub.name)
            }
            let record = found ?? SubscriptionRecord()
            if found == nil {
                record.id = sub.id
                context.insert(record)
            }
            record.name = sub.name
            record.price = sub.price
            record.currency = sub.currency
            record.idrEstimate = sub.idrEstimate
            record.cycleMonths = sub.cycleMonths
            record.anchor = sub.anchor
            record.method = sub.methodID.flatMap { id in restored[id] ?? existingMethods.first { $0.id == id } }
            record.category = sub.category
            record.statusRaw = sub.status
            record.trialEnd = sub.trialEnd
            record.notes = sub.notes
            record.cancelURL = sub.cancelURL
            record.paidDays = sub.paidDays
            record.createdAt = sub.createdAt
            record.deducted = sub.deducted ?? []
            record.paidAmounts = sub.paidAmounts ?? []
            record.checkedAt = sub.checkedAt
            record.account = sub.account ?? ""
            record.membersData = sub.membersData
            record.ownerName = sub.owner ?? ""
            record.memberPayments = sub.memberPayments ?? []
            record.typeRaw = sub.type ?? PaymentType.recurring.rawValue
            record.paymentCount = sub.paymentCount ?? 0
        }
        try context.save()
    }
}

extension Backup {
    @MainActor init(trackingSince: Date? = nil, methods: [PaymentMethodRecord], subscriptions: [SubscriptionRecord], logos: LogoStore?) {
        self.trackingSince = trackingSince
        self.methods = methods.map { record in
            Method(id: record.id, name: record.name, kind: record.kindRaw, balance: record.balance, balanceCurrency: record.balanceCurrency, network: record.networkRaw)
        }
        self.subscriptions = subscriptions.map { record in
            Subscription(id: record.id, name: record.name, price: record.price, currency: record.currency, idrEstimate: record.idrEstimate,
                         cycleMonths: record.cycleMonths, anchor: record.anchor, methodID: record.method?.id, category: record.category,
                         status: record.statusRaw, trialEnd: record.trialEnd, notes: record.notes, cancelURL: record.cancelURL,
                         paidDays: record.paidDays, createdAt: record.createdAt, deducted: record.deducted, paidAmounts: record.paidAmounts, checkedAt: record.checkedAt, account: record.account, membersData: record.membersData, memberPayments: record.memberPayments, type: record.typeRaw, paymentCount: record.paymentCount, owner: record.ownerName)
        }
        let keys = methods.map { methodLogoKey($0.id) } + subscriptions.map(\.name)
        let chosen = keys.compactMap { key in logos?.chosenData(key).map { (key, $0) } }
        self.logos = Dictionary(chosen, uniquingKeysWith: { first, _ in first })
    }
}
