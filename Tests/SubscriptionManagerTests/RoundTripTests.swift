import AppKit
import Foundation
import SwiftData
import SubscriptionCore
import Testing
@testable import SubscriptionManager

/// The only way data moves between the Mac and the iPhone, so nothing may be lost on the way.
@MainActor @Test func backupRoundTripKeepsEverything() throws {
    func store() -> LogoStore {
        LogoStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
                  allowed: { false }, fetch: { _ in nil })
    }
    let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 40, bitsPerSample: 8,
                                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let picture = try #require(bitmap.representation(using: .png, properties: [:]))

    let source = try makeContainer(inMemory: true)
    let method = PaymentMethodRecord(name: "Kartu Contoh", kind: .credit)
    method.network = .visa
    source.mainContext.insert(method)
    method.setBalance(250_000, currency: "IDR")
    let record = SubscriptionRecord()
    source.mainContext.insert(record)
    var info = SubscriptionInfo(name: "Layanan Contoh", price: 186_000, currency: "IDR", cycle: .months(1),
                                anchor: Date(timeIntervalSince1970: 1_800_000_000))
    info.members = [Member(name: "Budi", since: Date(timeIntervalSince1970: 1_800_000_000))]
    record.apply(info, method: method)
    try source.mainContext.save()
    let mac = store()
    try mac.choose(picture, for: record.name)
    try mac.choose(picture, for: methodLogoKey(method.id))

    let data = try Backup.make(source.mainContext, trackingSince: Date(), logos: mac)
    let phone = store()
    let target = try makeContainer(inMemory: true)
    try Backup.read(data).restore(into: target.mainContext, logos: phone)

    let restored = try #require(try target.mainContext.fetch(FetchDescriptor<SubscriptionRecord>()).first)
    let restoredMethod = try #require(try target.mainContext.fetch(FetchDescriptor<PaymentMethodRecord>()).first)
    #expect(restored.info == record.info)
    #expect(restoredMethod.balance == 250_000)
    #expect(restoredMethod.network == .visa)
    #expect(phone.hasChosen(record.name))
    #expect(phone.chosenData(methodLogoKey(restoredMethod.id)) != nil)
    #expect(phone.chosenData(record.name) == mac.chosenData(record.name))
}
