import Foundation
import Testing
@testable import SubscriptionCore

private let bca = PaymentMethodInfo(name: "BCA Debit", kind: .debit)

private func sub(_ name: String, _ price: Decimal, anchor: String = "2027-01-05",
                 status: SubStatus = .active) -> SubscriptionInfo {
    SubscriptionInfo(name: name, price: price, anchor: day(anchor), method: bca, status: status,
                     trialEnd: status == .trial ? day(anchor) : nil)
}

private let three = [sub("Netflix", 186000), sub("Spotify", 54990), sub("iCloud", 99010)]

@Test func groupsOneCardOneDay() {
    let r = planReminders(three, now: day("2026-12-20"), calendar: cal)
    #expect(r.first?.body == "BCA Debit: siapkan Rp340.000 sebelum 5 Jan (Netflix, Spotify, iCloud)")
    #expect(r.first?.title == "Tagihan H-7")
    #expect(r.first?.fireDate == day("2026-12-29", hour: 9))
    #expect(r.first?.id == "\(bca.id.uuidString)|2027-01-05|7")
}

@Test func pastFireTimesAreDropped() {
    let r = planReminders(three, now: day("2027-01-03", hour: 10), calendar: cal)
    let forFifth = r.filter { $0.id.contains("2027-01-05") }
    #expect(forFifth.map(\.title) == ["Tagihan H-1", "Tagihan hari ini"])
}

@Test func keepsNearestSixtyFour() {
    let subs = (0..<100).map { i -> SubscriptionInfo in
        var s = sub("s\(i)", 1000)
        s.anchor = cal.date(byAdding: .day, value: i, to: day("2027-01-10"))!
        return s
    }
    let r = planReminders(subs, now: day("2027-01-01"), calendar: cal)
    #expect(r.count == 64)
    #expect(r.map(\.fireDate) == r.map(\.fireDate).sorted())
}

@Test func pausedSilentAndTrialTitled() {
    #expect(planReminders([sub("p", 1, status: .paused)], now: day("2026-12-20"), calendar: cal).isEmpty)
    let r = planReminders([sub("t", 1, status: .trial)], now: day("2026-12-20"), calendar: cal)
    #expect(r.first?.title == "Trial berakhir H-7")
    // the month after the trial is an ordinary charge
    #expect(r.first { $0.id.contains("2027-02-05") }?.title == "Tagihan H-7")
}

@Test func remindsOnTheDayItself() {
    let r = planReminders(three, now: day("2027-01-05", hour: 7), offsets: [0], calendar: cal)
    #expect(r.first?.title == "Tagihan hari ini")
    #expect(r.first?.body == "BCA Debit: bayar Rp340.000 hari ini (Netflix, Spotify, iCloud)")
    #expect(r.first?.fireDate == day("2027-01-05", hour: 9))
}

@Test func aReminderNamesTheChargesItIsAbout() {
    let reminders = planReminders(three, now: day("2027-01-04", hour: 10), offsets: [0], calendar: cal)
    #expect(reminders.first?.charges == three.map { "\($0.id.uuidString)|2027-01-05" })
}
