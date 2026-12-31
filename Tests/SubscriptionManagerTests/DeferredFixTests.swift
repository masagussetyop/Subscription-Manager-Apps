import Foundation
import SwiftData
import Testing
import SubscriptionCore
@testable import SubscriptionManager

private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
    appCalendar.date(from: DateComponents(year: y, month: m, day: d))!
}

@Test func datesOutsideThisYearShowTheYear() {
    let today = date(2026, 12, 31)
    #expect(!shortDate(date(2026, 12, 30), .en, today: today).contains("2026"))
    #expect(shortDate(date(2027, 1, 5), .en, today: today).contains("2027"))
}

@MainActor @Test func olderDatesArePinnedOnceWithoutChangingTheDay() throws {
    let container = try makeContainer(inMemory: true)
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    record.anchor = date(2026, 12, 30)
    record.trialEnd = date(2027, 1, 5)
    record.membersData = try JSONEncoder().encode([Member(name: "Budi", since: date(2026, 12, 1))])

    #expect(record.pinDates())
    #expect(isStoredDay(record.anchor))
    #expect(record.info.anchor == date(2026, 12, 30))
    #expect(record.info.trialEnd == date(2027, 1, 5))
    #expect(record.info.members.map(\.since) == [date(2026, 12, 1)])
    #expect(!record.pinDates())
}

@MainActor @Test func importingBringsSharingAndMethodTypeWithIt() throws {
    let container = try makeContainer(inMemory: true)
    var info = SubscriptionInfo(name: "Netflix", price: 186000, anchor: date(2027, 1, 5),
                                method: PaymentMethodInfo(name: "Jago", kind: .debit))
    let budi = Member(name: "Budi", since: date(2027, 1, 1))
    info.members = [budi]
    info.memberPaid = [paymentKey(budi.id, "2027-01-05"): "2027-01-06"]

    try importSubscriptions([info], includeDuplicates: false, into: container.mainContext)

    let record = try #require(try container.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first)
    #expect(record.info.memberPaid == info.memberPaid)
    #expect(record.method?.kind == .debit)
}

@MainActor @Test func aDamagedDatabaseIsAnErrorAndIsLeftAlone() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "data.store")
    let junk = Data(String(repeating: "not a database ", count: 500).utf8)
    try junk.write(to: file)

    #expect(throws: (any Error).self) { try makeContainer(inMemory: false, folder: folder) }
    #expect(try Data(contentsOf: file) == junk)
}
