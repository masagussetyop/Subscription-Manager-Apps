import AppKit
import SubscriptionCore

/// Logo lookup order: shipped in the app, saved on disk, then one App Store search.
@MainActor @Observable final class LogoStore {
    typealias Fetch = @Sendable (String) async -> Data?

    private var images: [String: NSImage] = [:]
    @ObservationIgnored private var tried: Set<String> = []
    private let folder: URL
    private let allowed: () -> Bool
    private let fetch: Fetch

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "SubscriptionManager/logos"),
         allowed: @escaping () -> Bool = { UserDefaults.standard.object(forKey: "downloadLogos") as? Bool ?? true },
         fetch: @escaping Fetch = LogoStore.searchAppStore) {
        self.folder = folder
        self.allowed = allowed
        self.fetch = fetch
    }

    func image(for name: String) -> NSImage? { images[logoSlug(name)] }

    func load(_ name: String) async {
        let slug = logoSlug(name)
        guard !slug.isEmpty, images[slug] == nil else { return }
        let saved = folder.appending(path: "\(slug).png")
        let bundled = Bundle.main.url(forResource: slug, withExtension: "png", subdirectory: "Logos")
        if let image = [bundled, saved].lazy.compactMap({ $0.flatMap { NSImage(contentsOf: $0) } }).first {
            images[slug] = image
            return
        }
        guard allowed(), tried.insert(slug).inserted else { return }
        guard let data = await fetch(name), data.count < 5_000_000, let image = NSImage(data: data) else { return }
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
