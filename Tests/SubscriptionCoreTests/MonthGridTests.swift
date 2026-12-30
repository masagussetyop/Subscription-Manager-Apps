import Foundation
import Testing
@testable import SubscriptionCore

private func calendar(firstWeekday: Int) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    calendar.firstWeekday = firstWeekday
    return calendar
}

private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
    calendar(firstWeekday: 2).date(from: DateComponents(year: y, month: m, day: d))!
}

@Test func monthStartsUnderItsWeekday() {
    // 1 January 2027 is a Friday.
    let monday = monthGrid(containing: date(2027, 1, 15), calendar: calendar(firstWeekday: 2))
    #expect(monday.prefix(4).allSatisfy { $0 == nil })
    #expect(monday[4] == date(2027, 1, 1))
    let sunday = monthGrid(containing: date(2027, 1, 15), calendar: calendar(firstWeekday: 1))
    #expect(sunday[5] == date(2027, 1, 1))
}

@Test func gridHoldsEveryDayInFullWeeks() {
    let grid = monthGrid(containing: date(2027, 2, 10), calendar: calendar(firstWeekday: 2))
    #expect(grid.count % 7 == 0)
    #expect(grid.compactMap { $0 }.count == 28)
    #expect(grid.compactMap { $0 }.last == date(2027, 2, 28))
}
