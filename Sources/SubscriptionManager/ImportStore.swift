import Foundation
import SwiftData
import SubscriptionCore

/// Inserts imported subscriptions, reusing payment methods by name. Returns how many were added.
@MainActor @discardableResult
func importSubscriptions(_ infos: [SubscriptionInfo], includeDuplicates: Bool, into context: ModelContext) throws -> Int {
    let existing = Set(try context.fetch(FetchDescriptor<SubscriptionRecord>()).map { $0.info.title.lowercased() })
    var methods: [String: PaymentMethodRecord] = [:]
    for method in try context.fetch(FetchDescriptor<PaymentMethodRecord>()) {
        methods[method.name.lowercased()] = method
    }

    var added = 0
    for info in infos where includeDuplicates || !existing.contains(info.title.lowercased()) {
        var method: PaymentMethodRecord?
        if let name = info.method?.name {
            method = methods[name.lowercased()]
            if method == nil {
                let created = PaymentMethodRecord(name: name, kind: info.method?.kind ?? .other)
                context.insert(created)
                methods[name.lowercased()] = created
                method = created
            }
        }
        let record = SubscriptionRecord()
        context.insert(record)
        record.apply(info, method: method)
        record.memberPayments = info.memberPaid.map { "\($0.key)=\($0.value)" }.sorted()
        added += 1
    }
    return added
}
