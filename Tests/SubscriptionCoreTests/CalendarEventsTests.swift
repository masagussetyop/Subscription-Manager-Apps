import Foundation
import Testing
@testable import SubscriptionCore

private func netflix(paid: Set<String> = []) -> SubscriptionInfo {
    var info = SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2026-10-05"))
    info.account = "Rumah"
    info.paidDays = paid
    return info
}

@Test func eventsStartThisMonthAndRunAYearAhead() {
    let events = calendarEvents([netflix()], today: day("2027-01-20"), language: .id, calendar: cal)

    #expect(events.first?.date == day("2027-01-05"))
    #expect(events.last?.date == day("2028-01-05"))
    #expect(events.first?.title == "Netflix · Rumah: Rp186.000")
}

@Test func paidChargesAreMarkedAndOursCanBeRecognised() {
    let events = calendarEvents([netflix(paid: ["2027-01-05"])], today: day("2027-01-20"), language: .id, calendar: cal)

    #expect(events[0].title == "✓ Netflix · Rumah: Rp186.000")
    #expect(events[1].title == "Netflix · Rumah: Rp186.000")
    // Only events carrying this mark are ever removed from the user's calendar.
    #expect(events.allSatisfy { $0.notes.contains(calendarEventMark) })
}
