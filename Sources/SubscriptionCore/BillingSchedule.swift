import Foundation

/// First charge on or after `day`, or nil when the subscription is not billed.
public func nextChargeDate(for sub: SubscriptionInfo, onOrAfter day: Date, calendar: Calendar) -> Date? {
    guard sub.status == .active || sub.status == .trial else { return nil }
    let base = calendar.startOfDay(for: sub.status == .trial ? (sub.trialEnd ?? sub.anchor) : sub.anchor)
    let target = calendar.startOfDay(for: day)
    if base >= target { return base }

    let component: Calendar.Component
    let step: Int
    switch sub.cycle {
    case .weekly: (component, step) = (.day, 7)
    case .months(let n): (component, step) = (.month, max(n, 1))
    case .yearly: (component, step) = (.year, 1)
    }

    // Counted from the anchor each time, so a 31st never drifts to the 28th.
    var k = max(1, (calendar.dateComponents([component], from: base, to: target).value(for: component) ?? 0) / step - 1)
    while let date = calendar.date(byAdding: component, value: k * step, to: base) {
        if date >= target { return date }
        k += 1
    }
    return nil
}
