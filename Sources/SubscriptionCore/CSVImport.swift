import Foundation

public enum ImportField: CaseIterable, Sendable {
    case name, price, currency, idrEstimate, cycle, date, method, category, status, trialEnd, notes, cancelURL
}

public struct RowError: Hashable, Sendable {
    public var line: Int
    public var reason: String
}

public struct ImportResult: Sendable {
    public var subscriptions: [SubscriptionInfo]
    public var errors: [RowError]
}

/// Column names accepted per field; the first one is what export writes.
private let columnNames: [ImportField: [String]] = [
    .name: ["nama", "name", "langganan", "layanan"],
    .price: ["harga", "price", "biaya", "nominal", "amount"],
    .currency: ["mata_uang", "mata uang", "currency"],
    .idrEstimate: ["perkiraan_idr", "perkiraan rp", "idr"],
    .cycle: ["siklus", "cycle", "periode", "billing cycle"],
    .date: ["tanggal", "date", "tanggal tagih", "jatuh tempo"],
    .method: ["metode", "method", "kartu", "pembayaran", "payment method"],
    .category: ["kategori", "category"],
    .status: ["status"],
    .trialEnd: ["trial_berakhir", "trial berakhir", "trial end"],
    .notes: ["catatan", "notes", "keterangan"],
    .cancelURL: ["link_berhenti", "link berhenti", "cancel url"],
]

public func guessMapping(header: [String]) -> [ImportField: Int] {
    let cleaned = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    var mapping: [ImportField: Int] = [:]
    for (field, names) in columnNames {
        if let index = cleaned.firstIndex(where: { names.contains($0) }) { mapping[field] = index }
    }
    return mapping
}

public func parseAmount(_ text: String) -> Decimal? {
    var value = text.lowercased()
    for symbol in ["rp", "idr", "usd", "$", "€", "£", " ", "\u{00A0}"] {
        value = value.replacingOccurrences(of: symbol, with: "")
    }
    if value.hasSuffix(",-") { value.removeLast(2) }
    guard !value.isEmpty, value.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }),
          value.contains(where: \.isNumber) else { return nil }

    var decimalSeparator: Character?
    if value.contains("."), value.contains(",") {
        decimalSeparator = value.last { $0 == "." || $0 == "," }
    } else if let only = value.first(where: { $0 == "." || $0 == "," }) {
        // A single kind followed by exactly three digits is a thousands separator.
        let parts = value.split(separator: only, omittingEmptySubsequences: false)
        if parts.count == 2, parts[1].count != 3 { decimalSeparator = only }
    }
    let normalized = value.compactMap { char -> Character? in
        if char.isNumber { return char }
        return char == decimalSeparator ? "." : nil
    }
    return Decimal(string: String(normalized), locale: Locale(identifier: "en_US_POSIX"))
}

private func makeDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
    guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
    let check = calendar.dateComponents([.year, .month, .day], from: date)
    return check.year == year && check.month == month && check.day == day ? date : nil
}

private let monthPrefixes = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "mei": 5, "may": 5, "jun": 6, "jul": 7,
                             "agu": 8, "aug": 8, "sep": 9, "okt": 10, "oct": 10, "nov": 11, "des": 12, "dec": 12]

private func parseDate(_ text: String, today: Date, calendar: Calendar) -> Date? {
    let dashed = text.split(separator: "-").compactMap { Int($0) }
    if dashed.count == 3, dashed[0] > 31 {
        return makeDate(year: dashed[0], month: dashed[1], day: dashed[2], calendar: calendar)
    }
    let slashed = text.split(separator: "/").compactMap { Int($0) }
    if slashed.count == 3 {
        let year = slashed[2] < 100 ? slashed[2] + 2000 : slashed[2]
        return makeDate(year: year, month: slashed[1], day: slashed[0], calendar: calendar)
    }
    let words = text.split(separator: " ")
    if words.count == 3, let day = Int(words[0]), let year = Int(words[2]),
       let month = monthPrefixes[String(words[1].lowercased().prefix(3))] {
        return makeDate(year: year, month: month, day: day, calendar: calendar)
    }
    // A bare day of month: the nearest month from today that has it.
    guard let wanted = Int(text), (1...31).contains(wanted) else { return nil }
    let start = calendar.startOfDay(for: today)
    let now = calendar.dateComponents([.year, .month], from: start)
    for offset in 0..<13 {
        let index = now.month! - 1 + offset
        if let date = makeDate(year: now.year! + index / 12, month: index % 12 + 1, day: wanted, calendar: calendar),
           date >= start {
            return date
        }
    }
    return nil
}

private func parseCycle(_ text: String) -> BillingCycle? {
    let value = text.lowercased()
    switch value {
    case "", "bulanan", "monthly", "per bulan": return .months(1)
    case "mingguan", "weekly": return .weekly
    case "tahunan", "yearly", "annual", "per tahun": return .yearly
    default:
        let words = value.split(separator: " ")
        if words.count == 2, let n = Int(words[0]), n >= 1, ["bulan", "months", "month"].contains(words[1]) {
            return .months(n)
        }
        return nil
    }
}

private let statusNames: [String: SubStatus] = [
    "": .active, "active": .active, "aktif": .active, "trial": .trial,
    "paused": .paused, "jeda": .paused, "cancelled": .cancelled, "berhenti": .cancelled,
]

public func importRows(_ rows: [[String]], mapping: [ImportField: Int], today: Date, calendar: Calendar) -> ImportResult {
    var result = ImportResult(subscriptions: [], errors: [])
    var methods: [String: PaymentMethodInfo] = [:]

    for (index, row) in rows.enumerated().dropFirst() {
        func value(_ field: ImportField) -> String {
            guard let column = mapping[field], column >= 0, column < row.count else { return "" }
            return row[column].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
        func fail(_ reason: String) { result.errors.append(RowError(line: index + 1, reason: reason)) }

        let name = value(.name)
        guard !name.isEmpty else { fail("Nama kosong"); continue }
        guard let price = parseAmount(value(.price)), price > 0 else { fail("Harga kosong atau tidak valid"); continue }
        guard let date = parseDate(value(.date), today: today, calendar: calendar) else {
            fail("Tanggal kosong atau tidak valid"); continue
        }
        guard let cycle = parseCycle(value(.cycle)) else { fail("Siklus tidak dikenal: \(value(.cycle))"); continue }
        guard let status = statusNames[value(.status).lowercased()] else {
            fail("Status tidak dikenal: \(value(.status))"); continue
        }
        var trialEnd: Date?
        if !value(.trialEnd).isEmpty {
            guard let end = parseDate(value(.trialEnd), today: today, calendar: calendar) else {
                fail("Tanggal trial tidak valid"); continue
            }
            trialEnd = end
        }
        var estimate: Decimal?
        if !value(.idrEstimate).isEmpty {
            guard let amount = parseAmount(value(.idrEstimate)) else { fail("Perkiraan Rp tidak valid"); continue }
            estimate = amount
        }

        var method: PaymentMethodInfo?
        let methodName = value(.method)
        if !methodName.isEmpty {
            method = methods[methodName.lowercased()] ?? PaymentMethodInfo(name: methodName)
            methods[methodName.lowercased()] = method
        }

        let currency = value(.currency).uppercased()
        result.subscriptions.append(SubscriptionInfo(
            name: name, price: price,
            currency: currency.isEmpty || currency == "RP" ? "IDR" : currency,
            idrEstimate: estimate, cycle: cycle, anchor: date, method: method,
            category: value(.category), status: status, trialEnd: trialEnd,
            notes: value(.notes), cancelURL: value(.cancelURL)))
    }
    return result
}

public func exportRows(_ subs: [SubscriptionInfo], calendar: Calendar) -> [[String]] {
    func text(_ date: Date?) -> String {
        guard let date else { return "" }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
    // A trailing zero keeps "1.125" from being read back as one thousand one hundred and twenty five.
    func number(_ amount: Decimal) -> String {
        var value = "\(amount)"
        if let dot = value.firstIndex(of: "."), value[value.index(after: dot)...].count == 3 { value += "0" }
        return value
    }
    func cycle(_ value: BillingCycle) -> String {
        switch value {
        case .weekly: return "mingguan"
        case .months(1): return "bulanan"
        case .months(let n): return "\(n) bulan"
        case .yearly: return "tahunan"
        }
    }
    let header = ImportField.allCases.map { columnNames[$0]![0] }
    return [header] + subs.map { sub in
        ImportField.allCases.map { field in
            switch field {
            case .name: return sub.name
            case .price: return number(sub.price)
            case .currency: return sub.currency
            case .idrEstimate: return sub.idrEstimate.map(number) ?? ""
            case .cycle: return cycle(sub.cycle)
            case .date: return text(sub.anchor)
            case .method: return sub.method?.name ?? ""
            case .category: return sub.category
            case .status: return sub.status.rawValue
            case .trialEnd: return text(sub.trialEnd)
            case .notes: return sub.notes
            case .cancelURL: return sub.cancelURL
            }
        }
    }
}
