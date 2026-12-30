import Foundation

/// Services offered in the form; anything else is typed by hand.
public let serviceNames = [
    "Netflix", "Spotify", "YouTube Premium", "Disney+ Hotstar", "Prime Video", "Vidio", "Apple Music",
    "iCloud+", "Google One", "Dropbox", "ChatGPT", "Claude", "Canva", "Notion", "Figma",
    "Microsoft 365", "Adobe Creative Cloud", "GitHub", "Zoom", "Duolingo",
]

/// File name for a service's logo: lowercase letters and digits joined by dashes.
public func logoSlug(_ name: String) -> String {
    name.lowercased()
        .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        .joined(separator: "-")
}

/// Icon of the first App Store result whose title carries the service's first word.
public func logoURL(in searchResponse: Data, for name: String) -> URL? {
    struct Response: Decodable {
        struct App: Decodable { var trackName: String; var artworkUrl512: String }
        var results: [App]
    }
    guard let response = try? JSONDecoder().decode(Response.self, from: searchResponse),
          let word = logoSlug(name).split(separator: "-").first.map(String.init) else { return nil }
    for app in response.results {
        let title = logoSlug(app.trackName).split(separator: "-").map(String.init)
        let matches = word.count < 3 ? title.first == word : title.joined().contains(word)
        guard matches, let url = URL(string: app.artworkUrl512), url.scheme == "https",
              url.host()?.hasSuffix(".mzstatic.com") == true else { continue }
        return url
    }
    return nil
}
