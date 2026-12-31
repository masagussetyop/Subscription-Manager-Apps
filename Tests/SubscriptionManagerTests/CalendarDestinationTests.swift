import EventKit
import Testing
@testable import SubscriptionManager

@Test func aNewCalendarIsOnlyOfferedWhereOneCanBeWritten() {
    #expect(acceptsNewCalendar(.calDAV, hasWritableCalendar: true))
    #expect(acceptsNewCalendar(.exchange, hasWritableCalendar: true))
    #expect(acceptsNewCalendar(.local, hasWritableCalendar: false))
    // Holiday feeds and calendars shared read-only show up as accounts too.
    #expect(!acceptsNewCalendar(.calDAV, hasWritableCalendar: false))
    #expect(!acceptsNewCalendar(.subscribed, hasWritableCalendar: true))
}
