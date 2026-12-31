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
    var networkRaw: String = ""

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

    /// Visa or Mastercard; an e-wallet has none, but the choice comes back if it is a card again.
    var network: CardNetwork? {
        get { kind.isCard ? CardNetwork(rawValue: networkRaw) : nil }
        set { networkRaw = newValue?.rawValue ?? "" }
    }

    var info: PaymentMethodInfo {
        PaymentMethodInfo(id: id, name: name, kind: kind,
                          balance: balance.map { Money(amount: $0, currency: balanceCurrency) })
    }
}

@Model final class SubscriptionRecord {
    var id: UUID = UUID()
    var name: String = ""
    var account: String = ""
    var membersData: Data?
    var ownerName: String = ""
    /// "member|billing day" then "=" and the day they paid.
    var memberPayments: [String] = []
    var price: Decimal = 0
    var currency: String = "IDR"
    var idrEstimate: Decimal?
    /// 0 = weekly, -1 = yearly, otherwise every N months.
    var cycleMonths: Int = 1
    var anchor: Date = Date()
    var method: PaymentMethodRecord?
    var category: String = ""
    var statusRaw: String = SubStatus.active.rawValue
    var typeRaw: String = PaymentType.recurring.rawValue
    var paymentCount: Int = 0
    var trialEnd: Date?
    var notes: String = ""
    var cancelURL: String = ""
    var paidDays: [String] = []
    /// "day=amount" taken off the balance by each tick, so unticking returns exactly that.
    var deducted: [String] = []
    /// "day=amount currency" as billed when ticked.
    var paidAmounts: [String] = []
    var createdAt: Date?
    var checkedAt: Date?

    init() { createdAt = Date() }

    var info: SubscriptionInfo {
        let cycle: BillingCycle = cycleMonths == 0 ? .weekly : cycleMonths < 0 ? .yearly : .months(cycleMonths)
        var info = SubscriptionInfo(
            id: id, name: name, price: price, currency: currency, idrEstimate: idrEstimate, cycle: cycle,
            anchor: localDay(anchor, calendar: appCalendar), method: method?.info, category: category,
            status: SubStatus(rawValue: statusRaw) ?? .active,
            trialEnd: trialEnd.map { localDay($0, calendar: appCalendar) }, notes: notes, cancelURL: cancelURL)
        info.paidDays = Set(paidDays)
        for entry in paidAmounts {
            let parts = entry.split(whereSeparator: { $0 == "=" || $0 == " " }).map(String.init)
            guard parts.count == 3, let amount = Decimal(string: parts[1], locale: Locale(identifier: "en_US_POSIX")) else { continue }
            info.paidAmounts[parts[0]] = Money(amount: amount, currency: parts[2])
        }
        info.trackedFrom = createdAt
        info.checkedAt = checkedAt
        info.account = account
        info.type = PaymentType(rawValue: typeRaw) ?? .recurring
        info.paymentCount = paymentCount
        info.members = members
        info.owner = ownerName
        for entry in memberPayments {
            let parts = entry.split(separator: "=").map(String.init)
            if parts.count == 2 { info.memberPaid[parts[0]] = parts[1] }
        }
        return info
    }

    func setPaid(_ paid: Bool, on date: Date, rates: ExchangeRates? = nil) {
        let key = dayKey(date, calendar: appCalendar)
        let wasPaid = paidDays.contains(key)
        paidDays.removeAll { $0 == key }
        if paid { paidDays.append(key) }
        if paid != wasPaid {
            paidAmounts.removeAll { $0.hasPrefix(key + "=") }
            let money = effectiveMoney(info)
            if paid { paidAmounts.append("\(key)=\(money.amount) \(money.currency)") }
        }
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

    /// The day after a trial ends it is an ordinary paid subscription. True when it changed.
    func expireTrial(today: Date) -> Bool {
        guard statusRaw == SubStatus.trial.rawValue, let end = trialEnd,
              localDay(end, calendar: appCalendar) < appCalendar.startOfDay(for: today) else { return false }
        statusRaw = SubStatus.active.rawValue
        anchor = storedDay(end, calendar: appCalendar)
        return true
    }

    var members: [Member] {
        get { storedMembers.map { var member = $0; member.since = localDay(member.since, calendar: appCalendar); return member } }
        set {
            let pinned = newValue.map { var member = $0; member.since = storedDay(member.since, calendar: appCalendar); return member }
            membersData = pinned.isEmpty ? nil : try? JSONEncoder().encode(pinned)
        }
    }

    private var storedMembers: [Member] {
        membersData.flatMap { try? JSONDecoder().decode([Member].self, from: $0) } ?? []
    }

    /// Rewrites dates saved by an earlier version. True when something changed.
    func pinDates() -> Bool {
        var changed = false
        if !isStoredDay(anchor) {
            anchor = storedDay(anchor, calendar: appCalendar)
            changed = true
        }
        if let end = trialEnd, !isStoredDay(end) {
            trialEnd = storedDay(end, calendar: appCalendar)
            changed = true
        }
        if storedMembers.contains(where: { !isStoredDay($0.since) }) {
            members = members
            changed = true
        }
        return changed
    }

    func setMemberPaid(_ paid: Bool, member: UUID, day: String, on date: Date = Date()) {
        let key = paymentKey(member, day)
        memberPayments.removeAll { $0.hasPrefix(key + "=") }
        if paid { memberPayments.append("\(key)=\(dayKey(date, calendar: appCalendar))") }
    }

    func apply(_ info: SubscriptionInfo, method: PaymentMethodRecord?) {
        name = info.name
        account = info.account
        typeRaw = info.type.rawValue
        paymentCount = info.paymentCount
        members = info.members
        ownerName = info.owner
        price = info.price
        currency = info.currency
        idrEstimate = info.idrEstimate
        switch info.cycle {
        case .weekly: cycleMonths = 0
        case .yearly: cycleMonths = -1
        case .months(let n): cycleMonths = max(n, 1)
        }
        anchor = storedDay(info.anchor, calendar: appCalendar)
        if self.method?.id != method?.id { deducted = [] }
        self.method = method
        category = info.category
        statusRaw = info.status.rawValue
        trialEnd = info.trialEnd.map { storedDay($0, calendar: appCalendar) }
        notes = info.notes
        cancelURL = info.cancelURL
    }
}

/// Ticks the charges a notification named; anything unknown is ignored.
func markPaid(_ references: [String], in records: [SubscriptionRecord], rates: ExchangeRates?) {
    for reference in references {
        let parts = reference.split(separator: "|").map(String.init)
        guard parts.count == 2, let record = records.first(where: { $0.id.uuidString == parts[0] }) else { continue }
        let day = parts[1].split(separator: "-").compactMap { Int($0) }
        guard day.count == 3,
              let date = appCalendar.date(from: DateComponents(year: day[0], month: day[1], day: day[2])) else { continue }
        record.setPaid(true, on: date, rates: rates)
    }
}

/// Where the database lives. The app is not sandboxed, so it gets its own folder.
let dataFolder = URL.applicationSupportDirectory.appending(path: "SubscriptionManager", directoryHint: .isDirectory)

func makeContainer(inMemory: Bool, folder: URL = dataFolder) throws -> ModelContainer {
    let schema = Schema([PaymentMethodRecord.self, SubscriptionRecord.self])
    let configuration: ModelConfiguration
    if inMemory {
        configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    } else {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        configuration = ModelConfiguration(schema: schema, url: folder.appending(path: "data.store"))
    }
    return try ModelContainer(for: schema, configurations: configuration)
}
