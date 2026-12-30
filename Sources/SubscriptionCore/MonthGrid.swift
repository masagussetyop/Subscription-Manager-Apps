import Foundation

/// The days of a month laid out in weeks of seven; nil marks a cell outside the month.
public func monthGrid(containing date: Date, calendar: Calendar) -> [Date?] {
    guard let month = calendar.dateInterval(of: .month, for: date),
          let days = calendar.range(of: .day, in: .month, for: date) else { return [] }
    let leading = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
    var cells: [Date?] = Array(repeating: nil, count: leading)
    cells += days.map { calendar.date(byAdding: .day, value: $0 - 1, to: month.start) }
    cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
    return cells
}
