import Foundation
import Testing
import UserNotifications
@testable import SubscriptionManager

@Test func onlyFutureRequestsAreReplaced() {
    func request(_ id: String, year: Int) -> UNNotificationRequest {
        UNNotificationRequest(identifier: id, content: UNMutableNotificationContent(),
                              trigger: UNCalendarNotificationTrigger(dateMatching: DateComponents(year: year, month: 1, day: 1), repeats: false))
    }
    // A reminder that fell due during sleep must survive the reschedule on wake.
    #expect(replaceableIDs([request("due", year: 2020), request("later", year: 2090)]) == ["later"])
}
