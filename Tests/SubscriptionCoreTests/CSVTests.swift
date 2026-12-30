import Foundation
import Testing
@testable import SubscriptionCore

private func run(_ text: String, today: String = "2027-01-10") -> ImportResult {
    let rows = parseCSV(text)
    return importRows(rows, mapping: guessMapping(header: rows[0]), today: day(today), calendar: cal)
}

@Test func amounts() {
    #expect(parseAmount("Rp 186.000") == 186000)
    #expect(parseAmount("186,000") == 186000)
    #expect(parseAmount("9.99") == Decimal(string: "9.99"))
    #expect(parseAmount("Rp186.000,00") == 186000)
    #expect(parseAmount("1.250.000") == 1250000)
    #expect(parseAmount("-5") == nil)
    #expect(parseAmount("") == nil)
}

@Test func parsesQuotesBOMAndSemicolons() {
    #expect(parseCSV("a;\"b;c\"\r\n") == [["a", "b;c"]])
    #expect(parseCSV("\u{FEFF}x,\"say \"\"hi\"\"\"\n\n") == [["x", "say \"hi\""]])
}

@Test func datesAreDayFirst() {
    let r = run("nama,harga,tanggal\nA,1000,01/02/2027\nB,1000,5 Mei 2027\n")
    #expect(r.subscriptions.map(\.anchor) == [day("2027-02-01"), day("2027-05-05")])
}

@Test func impossibleDateIsReported() {
    let r = run("nama,harga,tanggal\nA,1000,31/02/2027\n")
    #expect(r.subscriptions.isEmpty)
    #expect(r.errors.map(\.line) == [2])
}

@Test func dayOfMonthOnly() {
    let r = run("nama,harga,tanggal\nA,1000,15\nB,1000,31\n", today: "2027-02-10")
    #expect(r.subscriptions.first?.anchor == day("2027-02-15"))
    // February has no 31st: keep the 31 by anchoring in a month that does
    #expect(r.subscriptions.last?.anchor == day("2027-03-31"))
}

@Test func badRowsReportedOthersKept() {
    let r = run("nama,harga,tanggal,siklus\nA,1000,2027-01-05,bulanan\nB,,2027-01-05,\nC,1000,2027-01-05,3 bulan\n")
    #expect(r.subscriptions.map(\.name) == ["A", "C"])
    #expect(r.subscriptions.last?.cycle == .months(3))
    #expect(r.errors.map(\.line) == [3])
}

@Test func roundTrip() {
    let original = SubscriptionInfo(
        name: "Netflix, \"Premium\"", price: Decimal(string: "9.99")!, currency: "USD", idrEstimate: 165000,
        cycle: .months(3), anchor: day("2027-01-31"), method: PaymentMethodInfo(name: "BCA Debit"),
        category: "Hiburan", status: .trial, trialEnd: day("2027-02-05"), notes: "a\nb", cancelURL: "https://example.com")
    let result = run(writeCSV(exportRows([original], calendar: cal)))
    #expect(result.errors.isEmpty)
    var copy = result.subscriptions[0]
    copy.id = original.id
    copy.method?.id = original.method!.id
    #expect(copy == original)
}
