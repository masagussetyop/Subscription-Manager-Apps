import Foundation
import Testing
import SwiftData
@testable import SubscriptionManager

@MainActor @Test func aFailedSaveIsReported() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // A real store that refuses writes, as a locked or read-only disk would.
    let schema = Schema([PaymentMethodRecord.self, SubscriptionRecord.self])
    let url = folder.appending(path: "data.store")
    _ = try makeContainer(inMemory: false, folder: folder)
    let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, allowsSave: false))
    let state = AppState()
    container.mainContext.insert(SubscriptionRecord())

    #expect(!state.save(container.mainContext))
    #expect(state.errorMessage != nil)
}
