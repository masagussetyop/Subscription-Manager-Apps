import Foundation

/// Services offered in the form; anything else is typed by hand.
public let serviceNames = [
    "Netflix", "Spotify", "YouTube Premium", "Disney+ Hotstar", "Prime Video", "Vidio", "Apple Music",
    "iCloud+", "Google One", "Dropbox", "ChatGPT", "Claude", "Canva", "Notion", "Figma",
    "Microsoft 365", "Adobe Creative Cloud", "GitHub", "Zoom", "Duolingo",
]

/// Banks and wallets: words found in a method's nickname, the App Store search term and the official app.
/// Ordered so that "blu by BCA" is not read as BCA.
private let paymentApps: [(words: [String], term: String, bundleID: String)] = [
    (["blu"], "blu by BCA Digital", "com.bcadigital.blu"),
    (["bca"], "BCA mobile", "com.bca.bcamobile"),
    (["mandiri", "livin"], "Livin by Mandiri", "id.bmri.livin"),
    (["bni", "wondr"], "wondr by BNI", "id.bni.wondr"),
    (["bri", "brimo"], "BRImo", "id.co.bri.newbrimobile"),
    (["bsi", "byond"], "BYOND by BSI", "co.id.bankbsi.superapp"),
    (["cimb", "octo"], "OCTO CIMB Niaga", "com.cimbniaga.CIMB"),
    (["permata"], "PermataME", "net.myinfosys.PermataMobileX"),
    (["danamon"], "D-Bank PRO Danamon", "com.dbank.mobile"),
    (["jenius"], "Jenius", "com.btpn.jenius.dc"),
    (["jago"], "Bank Jago", "com.jago.digitalBanking"),
    (["seabank"], "SeaBank", "id.co.bankbkemobile.digitalbank"),
    (["gopay"], "GoPay", "com.go-jek.gopay"),
    (["ovo"], "OVO", "ovo.id"),
    (["dana"], "DANA dompet digital", "id.dana.app"),
    (["shopeepay", "shopee"], "ShopeePay", "com.shopeepay.id"),
    (["linkaja"], "LinkAja", "com.telkomsel.wallet"),
    (["paypal"], "PayPal", "com.yourcompany.PPClient"),
    (["wise"], "Wise", "com.transferwise.Transferwise"),
]

/// The name to look up a logo with, or nil when the nickname names no known bank or wallet.
public func paymentBrand(for nickname: String) -> String? {
    let words = Set(logoSlug(nickname).split(separator: "-").map(String.init))
    return paymentApps.first { !words.isDisjoint(with: $0.words) }?.term
}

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
        struct App: Decodable { var trackName: String; var artworkUrl512: String; var bundleId: String? }
        var results: [App]
    }
    let slug = logoSlug(name)
    guard !slug.isEmpty, let response = try? JSONDecoder().decode(Response.self, from: searchResponse) else { return nil }
    let wanted = "-\(appNames[slug] ?? slug)-"
    // Banks and wallets are matched on the publisher's app id, so a look-alike title is not enough.
    let official = paymentApps.first { logoSlug($0.term) == slug }?.bundleID
    for app in response.results {
        guard official.map({ app.bundleId == $0 }) ?? "-\(logoSlug(app.trackName))-".contains(wanted), let url = URL(string: app.artworkUrl512),
              url.scheme == "https", url.host()?.hasSuffix(".mzstatic.com") == true else { continue }
        return url
    }
    return nil
}
