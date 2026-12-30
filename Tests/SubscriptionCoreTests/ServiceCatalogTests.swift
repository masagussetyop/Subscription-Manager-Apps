import Foundation
import Testing
@testable import SubscriptionCore

private func response(_ apps: [(String, String)]) -> Data {
    let results = apps.map { #"{"trackName":"\#($0.0)","artworkUrl512":"\#($0.1)"}"# }.joined(separator: ",")
    return Data(#"{"results":[\#(results)]}"#.utf8)
}

@Test func slugsAreFileSafe() {
    #expect(logoSlug("Disney+ Hotstar") == "disney-hotstar")
    #expect(logoSlug(" iCloud+ ") == "icloud")
    #expect(logoSlug("../..") == "")
}

@Test func picksOnlyAMatchingApp() {
    let data = response([("Some Game", "https://is1-ssl.mzstatic.com/a.png"),
                         ("Netflix", "https://is1-ssl.mzstatic.com/b.png")])
    #expect(logoURL(in: data, for: "Netflix")?.lastPathComponent == "b.png")
    #expect(logoURL(in: data, for: "Kos bulanan") == nil)
}

@Test func onlyAppleImageHostsOverHTTPS() {
    #expect(logoURL(in: response([("Netflix", "http://is1-ssl.mzstatic.com/a.png")]), for: "Netflix") == nil)
    #expect(logoURL(in: response([("Netflix", "https://evil.example/a.png")]), for: "Netflix") == nil)
    #expect(logoURL(in: Data("oops".utf8), for: "Netflix") == nil)
}

@Test func catalogNamesAreUniqueAndSluggable() {
    #expect(Set(serviceNames.map(logoSlug)).count == serviceNames.count)
}

@Test func siblingAppsOfTheSameCompanyAreRejected() {
    let url = "https://is1-ssl.mzstatic.com/a.png"
    #expect(logoURL(in: response([("Microsoft Copilot", url)]), for: "Microsoft 365") == nil)
    #expect(logoURL(in: response([("Adobe Express: Create Anything", url)]), for: "Adobe Creative Cloud") == nil)
    #expect(logoURL(in: response([("Google Photos", url)]), for: "Google One") == nil)
    #expect(logoURL(in: response([("Amazon Prime Video", url)]), for: "Prime Video") != nil)
    #expect(logoURL(in: response([("YouTube", url)]), for: "YouTube Premium") != nil)
    #expect(logoURL(in: response([("Disney+", url)]), for: "Disney+ Hotstar") != nil)
}
