import Foundation

/// First charge on or after `day`, or nil when the subscription is not billed.
public func nextChargeDate(for sub: SubscriptionInfo, onOrAfter day: Date, calendar: Calendar) -> Date? {
    guard sub.status == .active || sub.status == .trial else { return nil }
    let base = calendar.startOfDay(for: sub.status == .trial ? (sub.trialEnd ?? sub.anchor) : sub.anchor)
    let target = calendar.startOfDay(for: day)
    if base >= target { return base }
    if sub.type == .oneTime { return nil }

    let component: Calendar.Component
    let step: Int
    switch sub.cycle {
    case .weekly: (component, step) = (.day, 7)
    case .months(let n): (component, step) = (.month, max(n, 1))
    case .yearly: (component, step) = (.year, 1)
    }

    // A paused billing day does not use up a payment of a fixed one.
    var limit = Int.max
    if sub.type == .fixed {
        var counted = 0
        limit = 0
        while counted < max(sub.paymentCount, 1), limit < 5000,
              let date = calendar.date(byAdding: component, value: limit * step, to: base) {
            if sub.owes(dayKey(date, calendar: calendar)) { counted += 1 }
            limit += 1
        }
    }

    // Counted from the anchor each time, so a 31st never drifts to the 28th.
    var k = max(1, (calendar.dateComponents([component], from: base, to: target).value(for: component) ?? 0) / step - 1)
    while k < limit, let date = calendar.date(byAdding: component, value: k * step, to: base) {
        if date >= target { return date }
        k += 1
    }
    return nil
}

/// Which payment of a fixed subscription `today` is at: how many billing days have come, up to the total.
public func paymentNumber(_ sub: SubscriptionInfo, today: Date, calendar: Calendar) -> Int {
    // With no record of when it stopped, only what was ticked is known.
    guard let source = asBilled(sub, calendar: calendar) else { return min(sub.paidDays.count, sub.paymentCount) }
    var cursor = calendar.startOfDay(for: sub.status == .trial ? (sub.trialEnd ?? sub.anchor) : sub.anchor)
    let now = min(calendar.startOfDay(for: today), source.last)
    var count = 0
    while count < sub.paymentCount, let date = nextChargeDate(for: source.sub, onOrAfter: cursor, calendar: calendar), date <= now {
        if sub.owes(dayKey(date, calendar: calendar)) { count += 1 }
        guard let following = calendar.date(byAdding: .day, value: 1, to: date) else { break }
        cursor = following
    }
    return count
}
