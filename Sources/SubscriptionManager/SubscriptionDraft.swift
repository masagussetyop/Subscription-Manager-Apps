import Foundation
import SubscriptionCore

/// One person row in the form; an empty amount means an even share.
struct MemberDraft: Identifiable {
    var id = UUID()
    var name = ""
    var amountText = ""
    /// Kept from the saved person; a new one owes from the start of this month.
    var since: Date?
}

/// In a shared account: I pay the bill and collect, or someone else does and I pay them.
enum SharedRole { case owner, contributor }

/// Form state; `build` returns nil while something required is missing.
struct SubscriptionDraft {
    var name = ""
    var account = ""
    var shared = false
    var role = SharedRole.owner
    var ownerName = ""
    var members: [MemberDraft] = []
    var priceText = ""
    var currency = "IDR"
    var estimateText = ""
    var cycle: BillingCycle = .months(1)
    var anchor = Date()
    var category = ""
    var status: SubStatus = .active
    var type = PaymentType.recurring
    var paymentsText = "12"
    var trialEnd = Date()
    var notes = ""
    var cancelURL = ""

    init() {}

    init(_ info: SubscriptionInfo) {
        name = info.name
        account = info.account
        shared = !info.members.isEmpty || !info.owner.isEmpty
        role = info.owner.isEmpty ? .owner : .contributor
        ownerName = info.owner
        let billed = effectiveMoney(info).currency
        members = info.members.map {
            MemberDraft(id: $0.id, name: $0.name, amountText: $0.amount.map { priceInput($0, currency: billed) } ?? "",
                        since: $0.since)
        }
        currency = info.currency
        priceText = priceInput(info.price, currency: info.currency)
        estimateText = info.idrEstimate.map { priceInput($0, currency: "IDR") } ?? ""
        cycle = info.cycle
        anchor = info.anchor
        category = info.category
        status = info.status
        type = info.type
        if info.paymentCount > 0 { paymentsText = String(info.paymentCount) }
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
        var payments = 0
        if type == .fixed {
            guard let count = Int(paymentsText.trimmingCharacters(in: .whitespaces)), (1...600).contains(count) else { return nil }
            payments = count
        }
        // There is nothing to try before paying once.
        let status = type == .oneTime && self.status == .trial ? .active : status
        let isTrial = status == .trial
        var info = SubscriptionInfo(
            name: name, price: price, currency: currency, idrEstimate: estimate, cycle: cycle,
            anchor: isTrial ? trialEnd : anchor, category: category, status: status,
            trialEnd: isTrial ? trialEnd : nil, notes: notes, cancelURL: cancelURL)
        info.account = account.trimmingCharacters(in: .whitespaces)
        info.type = type
        info.paymentCount = payments
        guard shared else { return info }
        if role == .contributor {
            info.owner = ownerName.trimmingCharacters(in: .whitespaces)
            return info.owner.isEmpty ? nil : info
        }
        let month = appCalendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        for member in members {
            let name = member.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            var amount: Decimal?
            if !member.amountText.trimmingCharacters(in: .whitespaces).isEmpty {
                guard let value = parseAmount(member.amountText) else { return nil }
                amount = value
            }
            info.members.append(Member(id: member.id, name: name, amount: amount, since: member.since ?? month))
        }
        guard info.members.compactMap(\.amount).reduce(0, +) <= effectiveMoney(info).amount else { return nil }
        return info
    }
}
