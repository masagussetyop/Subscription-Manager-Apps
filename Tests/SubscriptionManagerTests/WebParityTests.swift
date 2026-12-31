import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

// The web app (site/app) must bill the same days as this app and read the same backup.
// The files in web-tests/fixtures are shared with its tests. UPDATE_WEB_FIXTURES=1 rewrites them.

private let folder = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "../../web-tests/fixtures").standardized
private let updating = ProcessInfo.processInfo.environment["UPDATE_WEB_FIXTURES"] == "1"

private func day(_ text: String) -> Date {
    let p = text.split(separator: "-").compactMap { Int($0) }
    return appCalendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
}

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

@MainActor private func sample(_ context: ModelContext) {
    let card = PaymentMethodRecord(name: "BCA", kind: .debit)
    card.id = id(100)
    context.insert(card)
    card.setBalance(500_000, currency: "IDR")

    func add(_ n: Int, _ name: String, price: Decimal, anchor: String, _ change: (SubscriptionRecord) -> Void = { _ in }) {
        let record = SubscriptionRecord()
        context.insert(record)
        record.id = id(n)
        record.name = name
        record.price = price
        record.anchor = storedDay(day(anchor), calendar: appCalendar)
        record.createdAt = storedDay(day("2026-06-01"), calendar: appCalendar)
        record.method = card
        change(record)
    }
    add(1, "Monthly on the 31st", price: 54_990, anchor: "2026-08-31") {
        $0.paidDays = ["2026-09-30"]
        $0.skippedDays = ["2026-11-30"]
        $0.pauses = ["2027-01-01|2027-03-01"]
        $0.oldPrices = ["2026-12-01=49000 IDR"]
    }
    add(2, "Weekly", price: 10_000, anchor: "2026-12-07") { $0.cycleMonths = 0 }
    add(3, "Yearly leap day", price: 1_200_000, anchor: "2024-02-29") { $0.cycleMonths = -1 }
    add(4, "Installment", price: 250_000, anchor: "2026-10-15") {
        $0.typeRaw = PaymentType.fixed.rawValue
        $0.paymentCount = 4
        $0.pauses = ["2026-11-01|2026-12-01"]
    }
    add(5, "Once", price: 99_000, anchor: "2027-01-20") { $0.typeRaw = PaymentType.oneTime.rawValue }
    add(6, "Trial", price: 65_000, anchor: "2027-01-01") {
        $0.statusRaw = SubStatus.trial.rawValue
        $0.trialEnd = storedDay(day("2027-01-10"), calendar: appCalendar)
    }
    add(7, "Stopped", price: 30_000, anchor: "2026-07-03") {
        $0.statusRaw = SubStatus.cancelled.rawValue
        $0.pausedOn = "2026-11-10"
    }
    add(8, "Shared dollars", price: 20, anchor: "2026-07-18") {
        $0.currency = "USD"
        $0.cycleMonths = 3
        $0.members = [Member(id: id(200), name: "Ayu", since: day("2026-07-01")),
                      Member(id: id(201), name: "Budi", amount: 5, since: day("2026-07-01"))]
    }
}

private struct Golden: Codable, Equatable {
    var charges: [String]
    var overdue: [String]
    var yearly: [String: String]
}

private func line(_ charge: Charge) -> String {
    "\(dayKey(charge.date, calendar: appCalendar))|\(charge.sub.name)|\(charge.money.amount) \(charge.money.currency)"
}

@MainActor @Test func theWebAppSharesBillingRulesWithThisApp() throws {
    let container = try makeContainer(inMemory: true)
    sample(container.mainContext)
    let subs = try container.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).map(\.info)
    let today = day("2027-01-15")
    let golden = Golden(
        charges: charges(for: subs, from: day("2026-06-01"), through: day("2028-03-31"), calendar: appCalendar).map(line),
        overdue: overdueCharges(for: subs, since: day("2026-06-01"), today: today, calendar: appCalendar).map(line),
        yearly: yearlyTotals(subs, today: today, calendar: appCalendar).mapValues { "\($0)" })
    let goldenFile = folder.appending(path: "golden.json")
    let backupFile = folder.appending(path: "mac-backup.json")
    if updating {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(golden).write(to: goldenFile)
        let defaults = UserDefaults(suiteName: "web-parity")!
        defaults.removePersistentDomain(forName: "web-parity")
        try Backup.make(container.mainContext, trackingSince: storedDay(day("2026-06-01"), calendar: appCalendar),
                        defaults: defaults).write(to: backupFile)
    }
    #expect(try JSONDecoder().decode(Golden.self, from: Data(contentsOf: goldenFile)) == golden)
}

@MainActor @Test func aBackupFromTheWebAppRestoresHere() throws {
    let container = try makeContainer(inMemory: true)
    try Backup.read(Data(contentsOf: folder.appending(path: "web-backup.json"))).restore(into: container.mainContext)
    let records = try container.mainContext.fetch(FetchDescriptor<SubscriptionRecord>())
    let added = try #require(records.first { $0.name == "Added on the web" })
    #expect(added.paidDays == ["2027-01-05"])
    #expect(added.skippedDays == ["2027-02-05"])
    #expect(added.method?.name == "BCA")
    #expect(added.method?.balance == 430_000)
    #expect(dayKey(added.info.anchor, calendar: appCalendar) == "2027-01-05")
    let shared = try #require(records.first { $0.name == "Shared dollars" })
    #expect(shared.members.map(\.name) == ["Ayu", "Budi"])
}
