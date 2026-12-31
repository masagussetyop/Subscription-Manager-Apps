import AppKit
import Testing
@testable import SubscriptionManager

private let png: Data = {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    return bitmap.representation(using: .png, properties: [:])!
}()

private func folder() -> URL { URL.temporaryDirectory.appending(path: UUID().uuidString) }

private final class Counter: @unchecked Sendable { var calls = 0 }

@MainActor @Test func downloadsOnceThenReadsFromDisk() async {
    let dir = folder(), counter = Counter()
    let fetch: LogoStore.Fetch = { _ in counter.calls += 1; return png }
    let first = LogoStore(folder: dir, allowed: { true }, fetch: fetch)
    await first.load("Netflix")
    await first.load("netflix")
    #expect(first.image(for: "Netflix") != nil)
    let second = LogoStore(folder: dir, allowed: { false }, fetch: fetch)
    await second.load("Netflix")
    #expect(second.image(for: "Netflix") != nil)
    #expect(counter.calls == 1)
}

@MainActor @Test func nothingLeavesTheMacWhenTurnedOff() async {
    let counter = Counter()
    let store = LogoStore(folder: folder(), allowed: { false }, fetch: { _ in counter.calls += 1; return png })
    await store.load("Netflix")
    #expect(store.image(for: "Netflix") == nil)
    #expect(counter.calls == 0)
}

@MainActor @Test func aChosenImageWinsAndCanBeRemovedAgain() async throws {
    let dir = folder()
    let store = LogoStore(folder: dir, allowed: { true }, fetch: { _ in png })
    await store.load("Claude")
    let downloaded = try #require(store.image(for: "Claude"))

    try store.choose(png, for: "Claude")
    #expect(store.hasChosen("claude"))
    #expect(store.image(for: "Claude") !== downloaded)
    // It is still there the next time the app starts.
    let again = LogoStore(folder: dir, allowed: { false }, fetch: { _ in nil })
    await again.load("Claude")
    #expect(again.hasChosen("Claude") && again.image(for: "Claude") != nil)

    await store.removeChosen("Claude")
    #expect(!store.hasChosen("Claude"))
    #expect(store.image(for: "Claude") != nil)
}

@MainActor @Test func aFileThatIsNotAnImageIsRefused() {
    let store = LogoStore(folder: folder(), allowed: { false }, fetch: { _ in nil })
    #expect(throws: (any Error).self) { try store.choose(Data("teks".utf8), for: "Claude") }
    #expect(!store.hasChosen("Claude"))
}

@MainActor @Test func forgettingAChosenImageNeverAsksTheAppStore() throws {
    let counter = Counter()
    let store = LogoStore(folder: folder(), allowed: { true }, fetch: { _ in counter.calls += 1; return png })
    let key = methodLogoKey(UUID())
    try store.choose(png, for: key)
    #expect(store.hasChosen(key))
    store.forget(key)
    #expect(!store.hasChosen(key) && store.image(for: key) == nil)
    #expect(counter.calls == 0)
}
