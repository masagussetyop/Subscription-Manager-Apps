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

@Test func dayOfMonthKeepsThisMonthsBill() {
    let r = run("nama,harga,tanggal\nA,1000,15\nB,1000,31\n", today: "2027-02-10")
    let next = r.subscriptions.map { nextChargeDate(for: $0, onOrAfter: day("2027-02-10"), calendar: cal) }
    #expect(next == [day("2027-02-15"), day("2027-02-28")])
    #expect(r.subscriptions.last?.anchor == day("2027-01-31"))
    let yearly = run("nama,harga,tanggal,siklus\nA,1000,15,tahunan\n", today: "2027-02-10")
    #expect(yearly.subscriptions.first?.anchor == day("2027-02-15"))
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

@Test func malformedGroupingIsNotGuessed() {
    #expect(parseAmount("186000.000") == 186000)
    #expect(parseAmount("0.125") == Decimal(string: "0.125"))
    #expect(parseAmount("186.000.00") == nil)
    #expect(parseAmount("1.2.3") == nil)
    #expect(parseAmount("1,234.567") == Decimal(string: "1234.567"))
    #expect(parseAmount("Rp. 186.000") == 186000)
}

@Test func unclosedQuoteDoesNotSwallowRows() {
    for tail in ["B,1000,2,Jago\nC,1000,3,Jago\n", "B,1000,2,\"Jago\"\nC,1000,3,Jago\n"] {
        let r = run("nama,harga,tanggal,metode\nA,1000,1,\"BCA\n" + tail)
        #expect(r.subscriptions.map(\.name) == ["B", "C"])
        #expect(r.errors.map(\.line) == [2])
    }
}

@Test func blankLinesKeepLineNumbers() {
    let r = run("nama,harga,tanggal\nA,1,1\n\n\nB,,1\n")
    #expect(r.errors.map(\.line) == [5])
}

@Test func currencyFromPriceAndValidation() {
    let r = run("nama,harga,tanggal\nA,$9.99,1\nB,USD 9.99,1\nC,54.99,1\n")
    #expect(r.subscriptions.map(\.currency) == ["USD", "USD"])
    #expect(r.errors.map(\.line) == [4])
    let c = run("nama,harga,tanggal,mata_uang\nA,1000,1,Rupiah\nB,1000,1,Rp.\nC,1000,1,dolar\n")
    #expect(c.subscriptions.map(\.currency) == ["IDR", "IDR"])
    #expect(c.errors.map(\.line) == [4])
}

@Test func twoDigitWordYearAndHugeCycle() {
    let r = run("nama,harga,tanggal,siklus\nA,1,5 Jan 27,\nB,1,1,9223372036854775807 bulan\n")
    #expect(r.subscriptions.map(\.anchor) == [day("2027-01-05")])
    #expect(r.errors.map(\.line) == [3])
}

@Test func exportKeepsTheMethodTypeAndWhoSharesTheBill() {
    var original = SubscriptionInfo(name: "Netflix", price: 186000, anchor: day("2027-01-05"),
                                    method: PaymentMethodInfo(name: "BCA; debit", kind: .credit))
    let budi = Member(name: "Budi; \"B\"", amount: 62000, since: day("2027-01-01"))
    let ani = Member(name: "Ani", since: day("2027-01-01"))
    original.members = [budi, ani]
    original.memberPaid = [paymentKey(budi.id, "2027-01-05"): "2027-01-06"]

    let result = run(writeCSV(exportRows([original], calendar: cal)))

    #expect(result.errors.isEmpty)
    let copy = result.subscriptions[0]
    #expect(copy.method?.kind == .credit)
    #expect(copy.members.map(\.name) == ["Budi; \"B\"", "Ani"])
    #expect(copy.members.map(\.amount) == [62000, nil])
    #expect(copy.members.map(\.since) == [day("2027-01-01"), day("2027-01-01")])
    #expect(copy.memberPaid == [paymentKey(copy.members[0].id, "2027-01-05"): "2027-01-06"])
}

@Test func brokenSharingCellIsReported() {
    let r = run("nama,harga,tanggal,patungan\nA,1000,1,bukan json\n")
    #expect(r.errors.map(\.line) == [2])
}

@Test func aFileWithoutAHeaderKeepsItsFirstRow() {
    let rows = parseCSV("Netflix,186000,2027-01-05\nSpotify,59000,2027-01-09\n")
    #expect(!hasHeader(rows))
    let mapping = guessMapping(rows: rows, hasHeader: false)
    let r = importRows(rows, mapping: mapping, today: day("2027-01-01"), calendar: cal, hasHeader: false)
    #expect(r.subscriptions.map(\.name) == ["Netflix", "Spotify"])
    #expect(r.subscriptions.map(\.price) == [186000, 59000])
    #expect(r.errors.isEmpty)
}

@Test func headersAreStillRecognised() {
    #expect(hasHeader(parseCSV("nama,harga,tanggal\nA,1,1\n")))
    // Unknown column names, but nothing in the line looks like a price.
    #expect(hasHeader(parseCSV("Service,Cost,When\nA,1,1\n")))
    let dayOnly = parseCSV("Netflix,186000,5\n")
    #expect(guessMapping(rows: dayOnly, hasHeader: false) == [.name: 0, .price: 1, .date: 2])
}

@Test func exportKeepsThePaymentType() {
    var fixed = SubscriptionInfo(name: "Laptop", price: 500000, anchor: day("2027-01-05"))
    fixed.type = .fixed
    fixed.paymentCount = 12
    var once = SubscriptionInfo(name: "Domain", price: 150000, anchor: day("2027-01-05"))
    once.type = .oneTime

    let result = run(writeCSV(exportRows([fixed, once], calendar: cal)))

    #expect(result.errors.isEmpty)
    #expect(result.subscriptions.map(\.type) == [.fixed, .oneTime])
    #expect(result.subscriptions.map(\.paymentCount) == [12, 0])
}

@Test func aFixedRowNeedsItsNumberOfPayments() {
    let r = run("nama,harga,tanggal,tipe\nA,1000,1,cicilan\n")
    #expect(r.errors.map(\.line) == [2])
}

@Test func whoIPayGoesThroughCSV() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Jakarta")!
    var sub = SubscriptionInfo(name: "Netflix", price: 50000, anchor: calendar.date(from: DateComponents(year: 2026, month: 12, day: 5))!)
    sub.owner = "Budi"
    let rows = exportRows([sub], calendar: calendar)
    let result = importRows(rows, mapping: guessMapping(header: rows[0]), today: sub.anchor, calendar: calendar)
    #expect(result.subscriptions.first?.owner == "Budi")
}
