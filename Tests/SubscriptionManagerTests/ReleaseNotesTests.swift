import Testing
@testable import SubscriptionManager

@Test func releaseNotesAreNewestFirstAndWrittenInBothLanguages() {
    #expect(!releaseNotes.isEmpty)
    #expect(releaseNotes.map(\.date) == releaseNotes.map(\.date).sorted(by: >))
    for note in releaseNotes.flatMap({ $0.features + $0.fixes }) {
        #expect(!note.id.isEmpty && !note.en.isEmpty)
    }
}
