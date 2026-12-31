#if os(macOS)
import AppKit
typealias PlatformImage = NSImage
#else
import UIKit
typealias PlatformImage = UIImage
#endif
import SubscriptionCore

/// Where a payment method's own picture is kept; by id, so renaming it keeps the picture.
func methodLogoKey(_ id: UUID) -> String { "method-\(id.uuidString)" }

/// Which shipped picture a service uses; some are sold under another product's name.
func bundledSlug(_ name: String) -> String {
    let slug = logoSlug(name)
    return ["github-copilot": "github"][slug] ?? slug
}

/// A symbol for well-known services that ship without a picture, instead of a bare letter.
func serviceSymbol(_ name: String) -> String? {
    ["icloud": "icloud.fill", "adobe-creative-cloud": "paintpalette.fill"][logoSlug(name)]
}

/// Logo lookup order: chosen by the user, shipped in the app, saved on disk, then one App Store search.
@MainActor @Observable final class LogoStore {
    typealias Fetch = @Sendable (String) async -> Data?

    private var images: [String: PlatformImage] = [:]
    /// When a logo was last looked for, so a failed download is retried, but not on every redraw.
    @ObservationIgnored private var tried: [String: Date] = [:]
    private let now: () -> Date
    private let folder: URL
    private let allowed: () -> Bool
    private let fetch: Fetch

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "SubscriptionManager/logos"),
         allowed: @escaping () -> Bool = { UserDefaults.standard.object(forKey: "downloadLogos") as? Bool ?? true },
         now: @escaping () -> Date = Date.init,
         fetch: @escaping Fetch = LogoStore.searchAppStore) {
        self.now = now
        self.folder = folder
        self.allowed = allowed
        self.fetch = fetch
    }

    func image(for name: String) -> PlatformImage? { images[logoSlug(name)] }

    /// Only what is already on this Mac; safe to call while a name is being typed.
    func loadLocal(_ name: String) {
        let slug = logoSlug(name)
        guard !slug.isEmpty, images[slug] == nil else { return }
        let saved = folder.appending(path: "\(slug).png")
        let bundled = Bundle.main.url(forResource: bundledSlug(name), withExtension: "png", subdirectory: "Logos")
        images[slug] = [chosenFile(slug), bundled, saved].lazy.compactMap { $0.flatMap { (try? Data(contentsOf: $0)).flatMap { PlatformImage(data: $0) } } }.first
    }

    private func chosenFile(_ slug: String) -> URL { folder.appending(path: "\(slug).chosen.png") }

    func hasChosen(_ name: String) -> Bool {
        _ = images[logoSlug(name)]  // Views asking this redraw when the logo changes.
        return FileManager.default.fileExists(atPath: chosenFile(logoSlug(name)).path)
    }

    /// The picture the user chose, for backups.
    func chosenData(_ name: String) -> Data? { try? Data(contentsOf: chosenFile(logoSlug(name))) }

    struct NotAnImage: LocalizedError {
        var errorDescription: String? { "Bukan file gambar. / Not an image file." }
    }

    /// Kept as a 256-point square, filled from the middle of the picture.
    func choose(_ data: Data, for name: String) throws {
        let slug = logoSlug(name)
        guard !slug.isEmpty, let png = LogoStore.squarePNG(data) else { throw NotAnImage() }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png.write(to: chosenFile(slug), options: .atomic)
        images[slug] = PlatformImage(data: png)
    }

    #if os(macOS)
    private static func squarePNG(_ data: Data) -> Data? {
        guard let source = NSImage(data: data), source.size.width > 0, source.size.height > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 256, pixelsHigh: 256, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        let side = min(source.size.width, source.size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: 256, height: 256),
                    from: NSRect(x: (source.size.width - side) / 2, y: (source.size.height - side) / 2, width: side, height: side),
                    operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])
    }
    #else
    private static func squarePNG(_ data: Data) -> Data? {
        guard let source = UIImage(data: data), source.size.width > 0, source.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let side = min(source.size.width, source.size.height)
        let scale = 256 / side
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format).pngData { _ in
            source.draw(in: CGRect(x: -(source.size.width - side) / 2 * scale, y: -(source.size.height - side) / 2 * scale,
                                   width: source.size.width * scale, height: source.size.height * scale))
        }
    }
    #endif

    /// Back to the automatic logo.
    func removeChosen(_ name: String) async {
        forget(name)
        await load(name)
    }

    /// Drops the chosen image without looking for another one.
    func forget(_ name: String) {
        let slug = logoSlug(name)
        try? FileManager.default.removeItem(at: chosenFile(slug))
        images[slug] = nil
    }

    func load(_ name: String) async {
        let slug = logoSlug(name)
        loadLocal(name)
        guard !slug.isEmpty, images[slug] == nil, allowed(),
              tried[slug].map({ now().timeIntervalSince($0) > 600 }) ?? true else { return }
        tried[slug] = now()
        let saved = folder.appending(path: "\(slug).png")
        guard let data = await fetch(name), data.count < 5_000_000, let image = PlatformImage(data: data) else { return }
        images[slug] = image
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: saved, options: .atomic)
        } catch {
            NSLog("Gagal menyimpan logo: \(error.localizedDescription)")
        }
    }

    /// Only the service name is sent.
    nonisolated static let searchAppStore: Fetch = { name in
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [URLQueryItem(name: "term", value: name), URLQueryItem(name: "entity", value: "software"),
                                 URLQueryItem(name: "country", value: "id"), URLQueryItem(name: "limit", value: "8")]
        guard let url = components.url,
              let (response, _) = try? await URLSession.shared.data(from: url),
              let icon = logoURL(in: response, for: name),
              let (data, _) = try? await URLSession.shared.data(from: icon) else { return nil }
        return data
    }
}
