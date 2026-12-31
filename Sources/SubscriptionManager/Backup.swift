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
        var pausedOn: String?
        var pauses: [String]?
        var oldPrices: [String]?
        var skippedDays: [String]?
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
    var settings: BackupSettings?

    @MainActor static func make(_ context: ModelContext, trackingSince: Date, logos: LogoStore? = nil,
                                defaults: UserDefaults = .standard) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var backup = try Backup(trackingSince: trackingSince,
                                methods: context.fetch(FetchDescriptor<PaymentMethodRecord>()),
                                subscriptions: context.fetch(FetchDescriptor<SubscriptionRecord>()),
                                logos: logos)
        backup.settings = BackupSettings(defaults)
        return try encoder.encode(backup)
    }

    static func read(_ data: Data) throws -> Backup {
        let backup = try JSONDecoder().decode(Backup.self, from: data)
        guard backup.version <= currentVersion else { throw NewerVersion() }
        return backup
    }

    /// Entries are matched by id, and methods also by name, so restoring twice changes nothing.
    @MainActor func restore(into context: ModelContext, logos store: LogoStore? = nil, overwrite: Bool = true,
                            today: Date = Date()) throws {
        let existingMethods = try context.fetch(FetchDescriptor<PaymentMethodRecord>())
        let existing = try context.fetch(FetchDescriptor<SubscriptionRecord>())
        // The backup's billing day wins, so ticks made here move to it first. Otherwise one bill is paid twice.
        for sub in subscriptions where overwrite {
            guard let record = existing.first(where: { $0.id == sub.id }),
                  record.cycleMonths != sub.cycleMonths || record.anchor != sub.anchor else { continue }
            record.cycleMonths = sub.cycleMonths
            record.anchor = sub.anchor
            record.moveTicks()
        }
        // Ticks made here since the backup was taken. Restoring keeps them, and the balance they came out of.
        var newer: [UUID: Set<String>] = [:]
        var spentFrom: Set<UUID> = []
        for sub in subscriptions where overwrite {
            guard let record = existing.first(where: { $0.id == sub.id }) else { continue }
            let days = Set(record.paidDays).subtracting(sub.paidDays)
            if !days.isEmpty {
                newer[sub.id] = days
                if let method = record.method { spentFrom.insert(method.id) }
            }
        }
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
            if !spentFrom.contains(record.id) {
                record.balance = method.balance
                record.balanceCurrency = method.balanceCurrency ?? "IDR"
            }
            record.networkRaw = method.network ?? ""
        }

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
            record.category = sub.category
            // Coming out of a pause made here ends it, so the paused days stay unowed.
            record.setStatus(SubStatus(rawValue: sub.status) ?? .active, today: today)
            record.trialEnd = sub.trialEnd
            record.notes = sub.notes
            record.cancelURL = sub.cancelURL
            let kept = newer[sub.id] ?? []
            let keptAmounts = record.paidAmounts.filter { entry in kept.contains { entry.hasPrefix($0 + "=") } }
            // A kept balance goes with what was taken from it here, not in the backup.
            if !(record.method.map { spentFrom.contains($0.id) } ?? false) { record.deducted = sub.deducted ?? [] }
            record.paidDays = sub.paidDays + kept.sorted()
            record.createdAt = sub.createdAt
            record.paidAmounts = (sub.paidAmounts ?? []) + keptAmounts
            record.method = sub.methodID.flatMap { id in restored[id] ?? existingMethods.first { $0.id == id } }
            record.checkedAt = [record.checkedAt, sub.checkedAt].compactMap { $0 }.max()
            // History only grows: an older backup does not have what happened after it.
            record.pausedOn = sub.pausedOn ?? record.pausedOn
            if ![SubStatus.paused.rawValue, SubStatus.cancelled.rawValue].contains(record.statusRaw) { record.pausedOn = "" }
            record.pauses = Set(record.pauses).union(sub.pauses ?? []).sorted()
            record.skippedDays = Set(record.skippedDays).union(sub.skippedDays ?? []).sorted()
            let restoredPrices = sub.oldPrices ?? []
            let dates = Set(restoredPrices.compactMap { $0.split(separator: "=").first })
            record.oldPrices = (restoredPrices + record.oldPrices.filter { entry in
                entry.split(separator: "=").first.map { !dates.contains($0) } ?? false
            }).sorted()
            record.account = sub.account ?? ""
            record.membersData = sub.membersData
            record.ownerName = sub.owner ?? ""
            let paidBefore = sub.memberPayments ?? []
            let keys = Set(paidBefore.compactMap { $0.split(separator: "=").first })
            record.memberPayments = paidBefore + record.memberPayments.filter { entry in
                entry.split(separator: "=").first.map { !keys.contains($0) } ?? false
            }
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
                         paidDays: record.paidDays, createdAt: record.createdAt, deducted: record.deducted, paidAmounts: record.paidAmounts, checkedAt: record.checkedAt, account: record.account, membersData: record.membersData, memberPayments: record.memberPayments, type: record.typeRaw, paymentCount: record.paymentCount, owner: record.ownerName, pausedOn: record.pausedOn, pauses: record.pauses, oldPrices: record.oldPrices, skippedDays: record.skippedDays)
        }
        let keys = methods.map { methodLogoKey($0.id) } + subscriptions.map(\.name)
        let chosen = keys.compactMap { key in logos?.chosenData(key).map { (key, $0) } }
        self.logos = Dictionary(chosen, uniquingKeysWith: { first, _ in first })
    }
}
