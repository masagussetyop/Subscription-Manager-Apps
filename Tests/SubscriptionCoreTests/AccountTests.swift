import Foundation
import Testing
@testable import SubscriptionCore

private func netflix(_ account: String = "", status: SubStatus = .active, name: String = "Netflix") -> SubscriptionInfo {
    var info = SubscriptionInfo(name: name, price: 100000, anchor: day("2027-01-05"), status: status)
    info.account = account
    return info
}

@Test func theLabelTellsSameServiceAccountsApart() {
    #expect(netflix().title == "Netflix")
    #expect(netflix(" Rumah ").title == "Netflix · Rumah")
    let reminders = planReminders([netflix("Rumah"), netflix("Kantor")], now: day("2027-01-04"), offsets: [0], calendar: cal)
    #expect(reminders.first?.body.contains("Netflix · Rumah, Netflix · Kantor") == true)
}

@Test func otherAccountsOfAServiceAreTheRunningOnes() {
    let first = netflix("Rumah")
    let subs = [first, netflix("Kantor", name: "netflix "), netflix(status: .cancelled), netflix(name: "Spotify")]

    #expect(sameService(as: "Netflix", in: subs, excluding: nil).count == 2)
    #expect(sameService(as: "Netflix", in: subs, excluding: first.id).map(\.account) == ["Kantor"])
    #expect(sameService(as: "  ", in: subs, excluding: nil).isEmpty)
}

@Test func theLabelSurvivesCSV() {
    let rows = exportRows([netflix("Rumah")], calendar: cal)
    let read = importRows(rows, mapping: guessMapping(header: rows[0]), today: day("2027-01-01"), calendar: cal)
    #expect(read.subscriptions.first?.account == "Rumah")
}
