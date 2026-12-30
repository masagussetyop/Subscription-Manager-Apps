import Foundation

/// An all-day calendar entry for one charge.
public struct CalendarEvent: Hashable, Sendable {
    public var title: String
    public var date: Date
    public var notes: String
}

/// Written into every event's notes, so syncing never touches events the user made.
public let calendarEventMark = "[subscription-manager]"

/// Charges from the start of this month to a year ahead.
public func calendarEvents(_ subs: [SubscriptionInfo], today: Date, language: Language, calendar: Calendar) -> [CalendarEvent] {
    let start = calendar.dateInterval(of: .month, for: today)?.start ?? today
    let end = calendar.date(byAdding: .month, value: 12, to: today) ?? today
    let note = language.pick("Dibuat oleh Subscription Manager. Ubah di app, bukan di sini.",
                             "Made by Subscription Manager. Change it in the app, not here.")
    return charges(for: subs, from: start, through: end, calendar: calendar).map { charge in
        CalendarEvent(title: (charge.isPaid(calendar: calendar) ? "✓ " : "") + "\(charge.sub.title): \(formatMoney(charge.money))",
                      date: charge.date, notes: note + "\n" + calendarEventMark)
    }
}
