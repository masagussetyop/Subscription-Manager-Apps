import AppKit
import Foundation
import Testing
import SwiftData
import SubscriptionCore
@testable import SubscriptionManager

private func folder() -> URL { URL.temporaryDirectory.appending(path: UUID().uuidString) }

private let png: Data = {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    return bitmap.representation(using: .png, properties: [:])!
}()

@MainActor private func logoStore() -> LogoStore { LogoStore(folder: folder(), allowed: { false }, fetch: { _ in nil }) }

@MainActor private func filled() throws -> ModelContainer {
    let container = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "BCA Debit", kind: .debit)
    container.mainContext.insert(method)
    method.balance = 100
    let record = SubscriptionRecord()
    container.mainContext.insert(record)
    record.name = "Netflix"
    record.method = method
    try container.mainContext.save()
    return container
}

@MainActor private func subs(_ c: ModelContainer) throws -> [SubscriptionRecord] {
    try c.mainContext.fetch(FetchDescriptor<SubscriptionRecord>())
}

@MainActor private func methods(_ c: ModelContainer) throws -> [PaymentMethodRecord] {
    try c.mainContext.fetch(FetchDescriptor<PaymentMethodRecord>())
}

@MainActor private func delete(_ c: ModelContainer, _ s: [SubscriptionRecord], _ m: [PaymentMethodRecord],
                               _ trash: Trash, _ logos: LogoStore, now: Date = Date()) throws -> Trash.Entry {
    let entry = try trash.add(subscriptions: s, methods: m, logos: logos, now: now)
    s.forEach(c.mainContext.delete)
    m.forEach(c.mainContext.delete)
    try c.mainContext.save()
    return entry
}

@MainActor @Test func aDeletedSubscriptionComesBackWithItsMethod() throws {
    let c = try filled(), trash = Trash(folder: folder()), logos = logoStore()
    let entry = try delete(c, try subs(c), [], trash, logos)
    try methods(c)[0].balance = 7
    try trash.restore(entry, into: c.mainContext, logos: logos)
    #expect(try subs(c).map(\.name) == ["Netflix"])
    #expect(try subs(c)[0].method?.name == "BCA Debit")
    #expect(try methods(c)[0].balance == 7)
    #expect(trash.entries(now: Date()).isEmpty)
}

@MainActor @Test func subscriptionsAndMethodsDeletedSeparatelyRelinkInEitherOrder() throws {
    for methodFirst in [true, false] {
        let c = try filled(), trash = Trash(folder: folder()), logos = logoStore()
        let first = try delete(c, try subs(c), [], trash, logos)
        let second = try delete(c, [], try methods(c), trash, logos)
        for entry in methodFirst ? [second, first] : [first, second] {
            try trash.restore(entry, into: c.mainContext, logos: logos)
        }
        #expect(try subs(c)[0].method?.name == "BCA Debit")
        #expect(try methods(c).count == 1)
    }
}

@MainActor @Test func aDeletedMethodIsReconnectedToItsSubscriptions() throws {
    let c = try filled(), trash = Trash(folder: folder()), logos = logoStore()
    let key = methodLogoKey(try methods(c)[0].id)
    try logos.choose(png, for: key)
    let entry = try delete(c, [], try methods(c), trash, logos)
    logos.forget(key)
    try trash.restore(entry, into: c.mainContext, logos: logos)
    #expect(try subs(c)[0].method?.name == "BCA Debit")
    #expect(logos.hasChosen(key))
}

@MainActor @Test func trashIsEmptiedAfterThirtyDays() throws {
    let c = try filled(), trash = Trash(folder: folder()), logos = logoStore()
    let now = Date()
    _ = try delete(c, try subs(c), [], trash, logos, now: now.addingTimeInterval(-31 * 86_400))
    #expect(trash.entries(now: now).isEmpty)
}

@MainActor @Test func aBackupCarriesChosenLogos() throws {
    let c = try filled(), logos = logoStore(), other = logoStore()
    let key = methodLogoKey(try methods(c)[0].id)
    try logos.choose(png, for: key)
    try logos.choose(png, for: "Netflix")
    let data = try Backup.make(c.mainContext, trackingSince: Date(), logos: logos)
    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext, logos: other)
    #expect(other.hasChosen(key))
    #expect(other.hasChosen("Netflix"))
}

@MainActor @Test func oneAutomaticBackupADayAndSevenAreKept() throws {
    let c = try filled(), dir = folder(), auto = AutoBackup(folder: dir)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    for offset in 0..<9 {
        let day = start.addingTimeInterval(Double(offset) * 86_400)
        try auto.run(c.mainContext, trackingSince: start, logos: nil, today: day)
        try auto.run(c.mainContext, trackingSince: start, logos: nil, today: day)
    }
    let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
    #expect(names.count == 7)
    #expect(names.first == "auto-\(dayKey(start.addingTimeInterval(2 * 86_400), calendar: appCalendar)).json")
}

@MainActor @Test func anEmptyStoreIsNotBackedUp() throws {
    let c = try makeContainer(inMemory: true), dir = folder()
    try AutoBackup(folder: dir).run(c.mainContext, trackingSince: Date(), logos: nil, today: Date())
    #expect(!FileManager.default.fileExists(atPath: dir.path))
}
