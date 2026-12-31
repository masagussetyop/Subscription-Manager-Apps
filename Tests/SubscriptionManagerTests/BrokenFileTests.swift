import Foundation
import SubscriptionCore
import Testing
@testable import SubscriptionManager

/// A damaged or unrelated file must be refused before anything is written.
@Test(arguments: ["", "not json", "{}", "[]", #"{"version":1,"methods":[{"id":"x"}],"subscriptions":[]}"#,
                  #"{"version":1,"methods":[],"subscriptions":[{"#])
func brokenBackupIsRefused(_ text: String) {
    #expect(throws: (any Error).self) { try Backup.read(Data(text.utf8)) }
}

/// Picking a picture or other binary file as CSV reads nothing and does not crash.
@Test func binaryFileImportsNothing() {
    let bytes = Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ 11) })
    let rows = parseCSV(String(data: bytes, encoding: .isoLatin1) ?? "")
    let header = hasHeader(rows)
    let result = importRows(rows, mapping: guessMapping(rows: rows, hasHeader: header), today: Date(), language: .id,
                            calendar: Calendar(identifier: .gregorian), hasHeader: header)
    #expect(result.subscriptions.isEmpty)
}
