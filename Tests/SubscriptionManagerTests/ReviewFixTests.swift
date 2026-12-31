import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

private func date(_ m: Int, _ d: Int) -> Date { appCalendar.date(from: DateComponents(year: 2027, month: m, day: d))! }

@MainActor private func saved(_ container: ModelContainer, anchor: Date = date(1, 5), price: Decimal = 100,
                              method: PaymentMethodRecord? = nil) -> SubscriptionRecord {
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    record.apply(SubscriptionInfo(name: "Netflix", price: price, anchor: anchor), method: method)
    return record
}

@MainActor @Test func pausingAndResumingRecordsTheGap() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    record.setStatus(.paused, today: date(2, 1))
    record.setStatus(.active, today: date(5, 1))
    #expect(record.info.pauses == [Pause(from: "2027-02-01", to: "2027-05-01")])
}

@MainActor @Test func resumingAnOldPauseStartsAfterTheLastTick() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    record.setPaid(true, on: date(1, 5))
    record.statusRaw = SubStatus.cancelled.rawValue
    record.setStatus(.active, today: date(5, 1))
    #expect(record.info.pauses == [Pause(from: "2027-01-05", to: "2027-05-01")])
}

@MainActor @Test func changingTheBillingDayKeepsTicks() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA", kind: .debit)
    container.mainContext.insert(method)
    method.setBalance(1000, currency: "IDR")
    let record = saved(container, method: method)
    record.setPaid(true, on: date(1, 5))
    var info = record.info
    info.anchor = date(1, 10)
    record.apply(info, method: method)
    #expect(record.paidDays == ["2027-01-10"])
    #expect(record.info.paidAmounts["2027-01-10"]?.amount == 100)
    record.setPaid(false, on: date(1, 10))
    #expect(method.balance == 1000)
}

@MainActor @Test func aNewPriceCanLeaveEarlierChargesAlone() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    var info = record.info
    info.price = 200
    record.apply(info, method: nil, keepOldPrice: true, today: date(3, 1))
    info.price = 300
    record.apply(info, method: nil, keepOldPrice: true, today: date(3, 1))
    #expect(record.info.oldPrices == [OldPrice(until: "2027-03-01", money: Money(amount: 100, currency: "IDR"))])
    record.setPaid(true, on: date(1, 5))
    #expect(record.info.paidAmounts["2027-01-05"]?.amount == 100)
}

@MainActor @Test func backupCarriesSettingsAndHistory() throws {
    let source = try #require(UserDefaults(suiteName: "backup-from"))
    let target = try #require(UserDefaults(suiteName: "backup-to"))
    defer { source.removePersistentDomain(forName: "backup-from"); target.removePersistentDomain(forName: "backup-to") }
    source.set("Ayu", forKey: "nickname")
    source.set("USD", forKey: "currency")
    source.set("25", forKey: "budget")
    source.set([1, 0], forKey: "reminderOffsets")
    source.set(false, forKey: "autoRates")
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    record.setStatus(.paused, today: date(2, 1))
    record.oldPrices = ["2027-01-01=50 IDR"]
    let backup = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1), defaults: source))
    let settings = try #require(backup.settings)
    settings.write(to: target)
    #expect(target.string(forKey: "nickname") == "Ayu")
    #expect(target.string(forKey: "budget") == "25")
    #expect(target.array(forKey: "reminderOffsets") as? [Int] == [1, 0])
    #expect(target.object(forKey: "autoRates") as? Bool == false)
    #expect(target.object(forKey: "reminderHour") == nil)

    let other = try makeContainer(inMemory: true)
    try backup.restore(into: other.mainContext)
    let restored = try #require(try other.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first)
    #expect(restored.pausedOn == "2027-02-01")
    #expect(restored.oldPrices == ["2027-01-01=50 IDR"])
}

@MainActor @Test func anOlderBackupDoesNotUntick() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA", kind: .debit)
    container.mainContext.insert(method)
    method.setBalance(1000, currency: "IDR")
    let record = saved(container, method: method)
    record.setPaid(true, on: date(1, 5))
    let old = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    record.setPaid(true, on: date(2, 5))
    try old.restore(into: container.mainContext)
    #expect(record.paidDays == ["2027-01-05", "2027-02-05"])
    #expect(record.info.paidAmounts.count == 2)
    // The balance already had February taken off.
    #expect(method.balance == 800)
    record.setPaid(false, on: date(2, 5))
    #expect(method.balance == 900)
}

@MainActor @Test func automaticBackupsAreListedNewestFirst() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let container = try makeContainer(inMemory: true)
    _ = saved(container)
    let backups = AutoBackup(folder: folder)
    #expect(backups.files().isEmpty)
    try backups.run(container.mainContext, trackingSince: date(1, 1), logos: nil, today: date(1, 1))
    try backups.run(container.mainContext, trackingSince: date(1, 1), logos: nil, today: date(1, 2))
    #expect(backups.files().map(\.lastPathComponent) == ["auto-2027-01-02.json", "auto-2027-01-01.json"])
}

@MainActor @Test func newRatesAreAnnounced() async throws {
    let defaults = try #require(UserDefaults(suiteName: "rates-change"))
    defer { defaults.removePersistentDomain(forName: "rates-change") }
    let store = RateStore(defaults: defaults) { Data(#"{"base":"USD","date":"2027-01-01","rates":{"IDR":16000}}"#.utf8) }
    var changes = 0
    store.onChange = { changes += 1 }
    await store.refresh()
    await store.refresh()
    #expect(changes == 1)
}

private actor Counter {
    var value = 0
    func add() { value += 1 }
}

@MainActor @Test func aFailedLogoIsTriedAgainLater() async {
    let counter = Counter()
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    var now = date(1, 1)
    let store = LogoStore(folder: folder, allowed: { true }, now: { now }) { _ in await counter.add(); return nil }
    await store.load("Zzz Unknown")
    await store.load("Zzz Unknown")
    #expect(await counter.value == 1)
    now = now.addingTimeInterval(601)
    await store.load("Zzz Unknown")
    #expect(await counter.value == 2)
}

@MainActor @Test func anOlderBackupKeepsPausesAndOldPrices() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    let old = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    record.setStatus(.paused, today: date(2, 1))
    record.setStatus(.active, today: date(4, 1))
    var info = record.info
    info.price = 200
    record.apply(info, method: nil, keepOldPrice: true, today: date(5, 1))
    try old.restore(into: container.mainContext)
    #expect(record.pauses == ["2027-02-01|2027-04-01"])
    #expect(record.oldPrices == ["2027-05-01=100 IDR"])
}

@MainActor @Test func restoringAnActiveCopyOverAPauseKeepsTheGap() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    let old = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    record.setStatus(.paused, today: date(1, 20))
    try old.restore(into: container.mainContext, today: date(2, 10))
    #expect(record.statusRaw == SubStatus.active.rawValue)
    #expect(record.pauses == ["2027-01-20|2027-02-10"])
}

@MainActor @Test func restoringAfterAMovedDayDoesNotPayTwice() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA", kind: .debit)
    container.mainContext.insert(method)
    method.setBalance(1000, currency: "IDR")
    let record = saved(container, method: method)
    record.setPaid(true, on: date(1, 5))
    let old = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    var info = record.info
    info.anchor = date(1, 10)
    record.apply(info, method: method)
    try old.restore(into: container.mainContext)
    #expect(record.paidDays == ["2027-01-05"])
    #expect(record.info.paidAmounts.count == 1)
    record.setPaid(false, on: date(1, 5))
    #expect(method.balance == 1000)
}

@Test func calendarMemoryOutlivesAReinstall() throws {
    let before = try #require(UserDefaults(suiteName: "calendar-before"))
    let after = try #require(UserDefaults(suiteName: "calendar-after"))
    defer { before.removePersistentDomain(forName: "calendar-before"); after.removePersistentDomain(forName: "calendar-after") }
    final class Box: @unchecked Sendable { var data: Data? }
    let box = Box()
    let durable = DurableStore(read: { box.data }, write: { box.data = $0 })
    // Written by an earlier version, in the preferences only.
    before.set(["a"], forKey: "calendarWritten")
    let memory = CalendarMemory(defaults: before, durable: durable)
    #expect(memory.keys == ["a"])
    memory.keys = ["b", "c"]
    #expect(CalendarMemory(defaults: after, durable: durable).keys == ["b", "c"])
}

@MainActor @Test func theRecordSaysWhenItWasStopped() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container)
    record.setStatus(.paused, today: date(3, 1))
    #expect(record.info.stoppedOn == "2027-03-01")
    record.setStatus(.active, today: date(4, 1))
    #expect(record.info.stoppedOn == "")
}

@MainActor @Test func skippingLeavesTheBalanceAloneAndSurvivesABackup() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA", kind: .debit)
    container.mainContext.insert(method)
    method.setBalance(1000, currency: "IDR")
    let record = saved(container, method: method)
    let before = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    record.skip(date(1, 5))
    #expect(record.info.skippedDays == ["2027-01-05"])
    #expect(method.balance == 1000)
    let after = try Backup.read(Backup.make(container.mainContext, trackingSince: date(1, 1)))
    try before.restore(into: container.mainContext)
    #expect(record.skippedDays == ["2027-01-05"])
    record.skippedDays = []
    try after.restore(into: container.mainContext)
    #expect(record.skippedDays == ["2027-01-05"])
}

@MainActor @Test func undoingASkipBringsBackOnlyThatCharge() throws {
    let container = try makeContainer(inMemory: true)
    let record = saved(container, method: nil)
    record.skip(date(1, 5))
    let day = try #require(record.skip(date(2, 5)))
    #expect(record.skip(date(2, 5)) == nil)
    record.unskip(day)
    #expect(record.skippedDays == ["2027-01-05"])
}
