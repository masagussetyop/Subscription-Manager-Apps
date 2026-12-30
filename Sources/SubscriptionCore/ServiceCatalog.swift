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

/// Services sold under a different name than their app.
private let appNames = ["youtube-premium": "youtube", "disney-hotstar": "disney"]

/// Icon of the first App Store result whose title contains the whole service name.
public func logoURL(in searchResponse: Data, for name: String) -> URL? {
    struct Response: Decodable {
        struct App: Decodable { var trackName: String; var artworkUrl512: String }
        var results: [App]
    }
    let slug = logoSlug(name)
    guard !slug.isEmpty, let response = try? JSONDecoder().decode(Response.self, from: searchResponse) else { return nil }
    let wanted = "-\(appNames[slug] ?? slug)-"
    for app in response.results {
        guard "-\(logoSlug(app.trackName))-".contains(wanted), let url = URL(string: app.artworkUrl512),
              url.scheme == "https", url.host()?.hasSuffix(".mzstatic.com") == true else { continue }
        return url
    }
    return nil
}
