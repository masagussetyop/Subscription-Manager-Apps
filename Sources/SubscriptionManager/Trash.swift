import Foundation
import SwiftData
import SubscriptionCore

/// What was deleted, one file per deletion, kept for 30 days.
struct Trash {
    static let days = 30

    struct Entry: Codable, Identifiable {
        var id = UUID()
        var deletedAt: Date
        /// The deleted records, plus the methods the deleted subscriptions were paid with.
        var backup: Backup
        var methodIDs: [UUID]
        /// Subscription id to the deleted method it used.
        var relink: [UUID: UUID]

        var names: [String] {
            backup.subscriptions.map(\.name) + backup.methods.filter { methodIDs.contains($0.id) }.map(\.name)
        }
    }

    let folder: URL

    private func file(_ id: UUID) -> URL { folder.appending(path: "\(id.uuidString).json") }

    /// Call before deleting: if this throws, nothing should be deleted.
    @MainActor func add(subscriptions: [SubscriptionRecord], methods: [PaymentMethodRecord],
                        logos: LogoStore?, now: Date = Date()) throws -> Entry {
        var carried = methods
        for method in subscriptions.compactMap(\.method) where !carried.contains(where: { $0.id == method.id }) {
            carried.append(method)
        }
        var relink: [UUID: UUID] = [:]
        for method in methods {
            for subscription in method.subscriptions { relink[subscription.id] = method.id }
        }
        let entry = Entry(deletedAt: now, backup: Backup(methods: carried, subscriptions: subscriptions, logos: logos),
                          methodIDs: methods.map(\.id), relink: relink)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(entry).write(to: file(entry.id), options: .atomic)
        return entry
    }

    /// Newest first. Entries older than `days` are removed here.
    func entries(now: Date = Date()) -> [Entry] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let oldest = now.addingTimeInterval(-Double(Trash.days) * 86_400)
        return files.compactMap { url -> Entry? in
            guard let data = try? Data(contentsOf: url), let entry = try? JSONDecoder().decode(Entry.self, from: data) else { return nil }
            guard entry.deletedAt >= oldest else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return entry
        }
        .sorted { $0.deletedAt > $1.deletedAt }
    }

    func remove(_ entry: Entry) { try? FileManager.default.removeItem(at: file(entry.id)) }

    /// Puts back only what is missing; nothing that exists is overwritten.
    @MainActor func restore(_ entry: Entry, into context: ModelContext, logos: LogoStore?) throws {
        try entry.backup.restore(into: context, logos: logos, overwrite: false)
        let methods = try context.fetch(FetchDescriptor<PaymentMethodRecord>())
        for record in try context.fetch(FetchDescriptor<SubscriptionRecord>()) where record.method == nil {
            guard let id = entry.relink[record.id] else { continue }
            record.method = methods.first { $0.id == id }
        }
        try context.save()
        remove(entry)
    }
}

/// A copy of everything, taken the first time the app looks on each day. The last seven are kept.
struct AutoBackup {
    static let kept = 7
    let folder: URL

    /// Newest first.
    func files() -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix("auto-") && $0.hasSuffix(".json") }
            .sorted(by: >).map { folder.appending(path: $0) }
    }

    @MainActor func run(_ context: ModelContext, trackingSince: Date, logos: LogoStore?, today: Date = Date()) throws {
        let file = folder.appending(path: "auto-\(dayKey(today, calendar: appCalendar)).json")
        guard !FileManager.default.fileExists(atPath: file.path) else { return }
        // An empty store is never worth a slot: it is what a mistake leaves behind.
        guard try context.fetchCount(FetchDescriptor<SubscriptionRecord>())
                + context.fetchCount(FetchDescriptor<PaymentMethodRecord>()) > 0 else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Backup.make(context, trackingSince: trackingSince, logos: logos).write(to: file, options: .atomic)
        let old = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasPrefix("auto-") && $0.hasSuffix(".json") }
            .sorted().dropLast(AutoBackup.kept)
        for name in old { try FileManager.default.removeItem(at: folder.appending(path: name)) }
    }
}
