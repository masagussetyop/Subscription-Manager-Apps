import Foundation
import Testing
@testable import SubscriptionCore

private func calendar(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

@Test func aStoredDayStaysTheSameDayInAnotherTimeZone() {
    let stored = storedDay(day("2026-12-30"), calendar: cal)
    for zone in ["Asia/Jakarta", "America/Los_Angeles", "Pacific/Auckland", "Europe/London"] {
        let there = calendar(zone)
        #expect(dayKey(localDay(stored, calendar: there), calendar: there) == "2026-12-30")
    }
}

@Test func datesSavedBeforeAreReadAsTheyWereAndStoringTwiceChangesNothing() {
    // Saved by an earlier version: local midnight.
    #expect(localDay(day("2026-12-30"), calendar: cal) == day("2026-12-30"))
    let once = storedDay(day("2026-12-30"), calendar: cal)
    #expect(storedDay(once, calendar: calendar("America/Los_Angeles")) == once)
    #expect(isStoredDay(once))
    #expect(!isStoredDay(day("2026-12-30")))
}
