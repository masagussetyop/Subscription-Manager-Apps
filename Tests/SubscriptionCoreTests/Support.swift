import Foundation
@testable import SubscriptionCore

let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    return c
}()

func day(_ text: String, hour: Int = 0) -> Date {
    let p = text.split(separator: "-").map { Int($0)! }
    return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour))!
}
