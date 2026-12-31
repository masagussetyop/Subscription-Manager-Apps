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

    @MainActor static func make(_ context: ModelContext, trackingSince: Date) throws -> Data {
        let methods = try context.fetch(FetchDescriptor<PaymentMethodRecord>()).map {
            Method(id: $0.id, name: $0.name, kind: $0.kindRaw, balance: $0.balance, balanceCurrency: $0.balanceCurrency, network: $0.networkRaw)
        }
        let subscriptions = try context.fetch(FetchDescriptor<SubscriptionRecord>()).map {
            Subscription(id: $0.id, name: $0.name, price: $0.price, currency: $0.currency, idrEstimate: $0.idrEstimate,
                         cycleMonths: $0.cycleMonths, anchor: $0.anchor, methodID: $0.method?.id, category: $0.category,
                         status: $0.statusRaw, trialEnd: $0.trialEnd, notes: $0.notes, cancelURL: $0.cancelURL,
                         paidDays: $0.paidDays, createdAt: $0.createdAt, deducted: $0.deducted, paidAmounts: $0.paidAmounts, checkedAt: $0.checkedAt, account: $0.account, membersData: $0.membersData, memberPayments: $0.memberPayments, type: $0.typeRaw, paymentCount: $0.paymentCount, owner: $0.ownerName)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(Backup(trackingSince: trackingSince, methods: methods, subscriptions: subscriptions))
    }

    static func read(_ data: Data) throws -> Backup {
        let backup = try JSONDecoder().decode(Backup.self, from: data)
        guard backup.version <= currentVersion else { throw NewerVersion() }
        return backup
    }

    /// Entries are matched by id, and methods also by name, so restoring twice changes nothing.
    @MainActor func restore(into context: ModelContext) throws {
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
            record.name = method.name
            record.kindRaw = method.kind
            record.balance = method.balance
            record.balanceCurrency = method.balanceCurrency ?? "IDR"
            record.networkRaw = method.network ?? ""
            restored[method.id] = record
        }

        let existing = try context.fetch(FetchDescriptor<SubscriptionRecord>())
        for sub in subscriptions {
            let found = existing.first { $0.id == sub.id }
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
            record.method = sub.methodID.flatMap { restored[$0] }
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
