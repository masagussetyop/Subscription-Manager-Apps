import Foundation
import Testing
@testable import SubscriptionManager

@Test func releaseNotesAreNewestFirstAndWrittenInBothLanguages() {
    #expect(!releaseNotes.isEmpty)
    #expect(releaseNotes.map(\.date) == releaseNotes.map(\.date).sorted(by: >))
    for note in releaseNotes.flatMap({ $0.features + $0.fixes }) {
        #expect(!note.id.isEmpty && !note.en.isEmpty)
    }
}

@Test func theNewestReleaseNoteMatchesTheAppVersion() throws {
    for plist in ["Info.plist", "Widget-Info.plist"] {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/\(plist)").standardized
        let values = try #require(NSDictionary(contentsOf: url))
        #expect(values["CFBundleShortVersionString"] as? String == releaseNotes.first?.version, "\(plist)")
    }
}

@Test func servicesWithoutABundledPictureStillGetAMark() {
    #expect(serviceSymbol("iCloud+") == "icloud.fill")
    #expect(serviceSymbol("Adobe Creative Cloud") == "paintpalette.fill")
    #expect(serviceSymbol("Netflix") == nil)
    #expect(bundledSlug("GitHub Copilot") == "github")
    #expect(bundledSlug("Netflix") == "netflix")
}
