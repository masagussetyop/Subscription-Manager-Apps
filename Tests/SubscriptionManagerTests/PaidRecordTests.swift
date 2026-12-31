import Foundation
import Testing
import SwiftData
import SubscriptionCore
@testable import SubscriptionManager

@MainActor @Test func tickingSticksThroughAnEdit() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    let day = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
    record.setPaid(true, on: day)
    record.setPaid(true, on: day)
    #expect(record.paidDays == ["2027-01-05"])
    record.apply(SubscriptionInfo(name: "Netflix", price: 1, anchor: day), method: nil)
    #expect(record.info.paidDays == ["2027-01-05"])
    record.setPaid(false, on: day)
    #expect(record.paidDays.isEmpty)
}

@MainActor @Test func tickingTakesTheMoneyOffTheBalanceAndUntickingReturnsIt() throws {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    container.mainContext.insert(method)
    method.setBalance(500000, currency: "IDR")
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    let day = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
    record.apply(SubscriptionInfo(name: "Netflix", price: 186000, anchor: day), method: method)

    record.setPaid(true, on: day)
    record.setPaid(true, on: day)
    #expect(method.balance == 314000)
    record.setPaid(false, on: day)
    #expect(method.balance == 500000)

    // A balance typed after a tick already reflects it, so unticking must not add it again.
    record.setPaid(true, on: day)
    method.setBalance(100000, currency: "IDR")
    record.setPaid(false, on: day)
    #expect(method.balance == 100000)
}

@MainActor @Test func aTrialBecomesActiveTheDayAfterItEnds() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    let end = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
    record.apply(SubscriptionInfo(name: "Netflix", price: 1, anchor: end.addingTimeInterval(-86400 * 9),
                                  status: .trial, trialEnd: end), method: nil)

    #expect(!record.expireTrial(today: end.addingTimeInterval(3600)))
    #expect(record.info.status == .trial)
    #expect(record.expireTrial(today: appCalendar.date(byAdding: .day, value: 1, to: end)!))
    #expect(record.info.status == .active)
    // Billing carries on from the day the trial ended.
    #expect(record.info.anchor == end)
}

@MainActor @Test func theNotificationButtonTicksEveryChargeItNamed() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    let other = SubscriptionRecord()
    container.mainContext.insert(record)
    container.mainContext.insert(other)

    markPaid(["\(record.id.uuidString)|2027-01-05", "nonsense", "\(UUID().uuidString)|2027-01-05"],
             in: [record, other], rates: nil)

    #expect(record.paidDays == ["2027-01-05"])
    #expect(other.paidDays.isEmpty)
}

@MainActor @Test func aTickRemembersWhatWasCharged() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    let day = appCalendar.date(from: DateComponents(year: 2027, month: 1, day: 5))!
    record.apply(SubscriptionInfo(name: "Claude", price: 20, currency: "USD", anchor: day), method: nil)

    record.setPaid(true, on: day)
    record.price = 25
    #expect(record.info.paidAmounts["2027-01-05"] == Money(amount: 20, currency: "USD"))
    record.setPaid(false, on: day)
    #expect(record.info.paidAmounts.isEmpty)
}

@MainActor @Test func backupKeepsWhenASubscriptionWasLastChecked() throws {
    let source = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    source.mainContext.insert(record)
    record.name = "Netflix"
    record.checkedAt = Date(timeIntervalSince1970: 1_800_000_000)
    let data = try Backup.make(source.mainContext, trackingSince: Date())

    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext)
    let restored = try target.mainContext.fetch(FetchDescriptor<SubscriptionRecord>())
    #expect(restored.first?.checkedAt == record.checkedAt)
}

@MainActor @Test func peopleAndTheirPaymentsSurviveABackup() throws {
    let source = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    source.mainContext.insert(record)
    let budi = Member(name: "Budi", amount: 50000,
                      since: appCalendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000)))
    record.members = [budi]
    record.setMemberPaid(true, member: budi.id, day: "2027-01-05", on: Date(timeIntervalSince1970: 1_800_000_000))
    let data = try Backup.make(source.mainContext, trackingSince: Date())

    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext)
    let restored = try #require(try target.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first)
    #expect(restored.info.members == [budi])
    #expect(restored.info.memberPaid.keys.first == paymentKey(budi.id, "2027-01-05"))

    restored.setMemberPaid(false, member: budi.id, day: "2027-01-05")
    #expect(restored.info.memberPaid.isEmpty)
}
