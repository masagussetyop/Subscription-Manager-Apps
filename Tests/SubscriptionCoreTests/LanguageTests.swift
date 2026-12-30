import Foundation
import Testing
@testable import SubscriptionCore

@Test func remindersInEnglish() {
    let sub = SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2027-01-05"))
    let first = planReminders([sub], now: day("2026-12-20"), language: .en, calendar: cal).first
    #expect(first?.title == "Due in 7 days")
    #expect(first?.body == "No method: set aside Rp186.000 before Jan 5 (Netflix)")
    let trial = SubscriptionInfo(name: "t", price: 1, anchor: day("2027-01-05"), status: .trial, trialEnd: day("2027-01-05"))
    let last = planReminders([trial], now: day("2027-01-04"), language: .en, calendar: cal).first
    #expect(last?.title == "Trial ends in 1 day")
}

@Test func importErrorsInEnglish() {
    let rows = parseCSV("nama,harga,tanggal\n,1,1\n")
    let result = importRows(rows, mapping: guessMapping(header: rows[0]), today: day("2027-01-01"), language: .en, calendar: cal)
    #expect(result.errors.map(\.reason) == ["Name is empty"])
}
