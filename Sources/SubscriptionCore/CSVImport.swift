import Foundation

public enum ImportField: CaseIterable, Sendable {
    case name, account, price, currency, idrEstimate, cycle, date, method, methodKind, category, status, trialEnd, notes, cancelURL, members, owner, type, paymentCount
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
    .account: ["akun", "account", "label"],
    .price: ["harga", "price", "biaya", "nominal", "amount"],
    .currency: ["mata_uang", "mata uang", "currency"],
    .idrEstimate: ["perkiraan_idr", "perkiraan rp", "idr"],
    .cycle: ["siklus", "cycle", "periode", "billing cycle"],
    .date: ["tanggal", "date", "tanggal tagih", "jatuh tempo"],
    .method: ["metode", "method", "kartu", "pembayaran", "payment method"],
    .methodKind: ["jenis_metode", "jenis metode", "method type"],
    .category: ["kategori", "category"],
    .status: ["status"],
    .trialEnd: ["trial_berakhir", "trial berakhir", "trial end"],
    .notes: ["catatan", "notes", "keterangan"],
    .cancelURL: ["link_berhenti", "link berhenti", "cancel url"],
    .members: ["patungan", "shared", "members"],
    .owner: ["bayar_ke", "bayar ke", "pemilik", "owner", "paid to"],
    .type: ["tipe", "type", "jenis"],
    .paymentCount: ["jumlah_bayar", "jumlah bayar", "payments", "tenor"],
]

public func guessMapping(header: [String]) -> [ImportField: Int] {
    let cleaned = header.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
    var mapping: [ImportField: Int] = [:]
    for (field, names) in columnNames {
        if let index = cleaned.firstIndex(where: { names.contains($0) }) { mapping[field] = index }
    }
    return mapping
}

/// One person of a shared bill, as written into the CSV cell.
private struct SharedPerson: Codable {
    var nama: String
    var bagian: String?
    var sejak: String
    /// Billing day to the day they paid.
    var bayar: [String: String]?
}

/// A first line with no known column name but with a price in it is data, not a header.
public func hasHeader(_ rows: [[String]]) -> Bool {
    guard let first = rows.first else { return true }
    if !guessMapping(header: first).isEmpty { return true }
    return !first.contains { (parseAmount($0.trimmingCharacters(in: .whitespaces)) ?? 0) > 0 }
}

/// Without a header the columns are guessed from the first line's content.
public func guessMapping(rows: [[String]], hasHeader: Bool) -> [ImportField: Int] {
    guard let first = rows.first else { return [:] }
    if hasHeader { return guessMapping(header: first) }
    let cells = first.map { $0.trimmingCharacters(in: .whitespaces) }
    var mapping: [ImportField: Int] = [:]
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    func isDate(_ text: String) -> Bool { parseDate(text, today: Date(), calendar: utc) != nil }
    // A written-out date first; a bare day of month only if there is none.
    mapping[.date] = cells.firstIndex { Int($0) == nil && isDate($0) }
        ?? cells.lastIndex { (1...31).contains(Int($0) ?? 0) }
    mapping[.price] = cells.indices.filter { $0 != mapping[.date] && parseAmount(cells[$0]) != nil }
        .max { parseAmount(cells[$0])! < parseAmount(cells[$1])! }
    mapping[.name] = cells.indices.first { $0 != mapping[.date] && $0 != mapping[.price] && !cells[$0].isEmpty }
    return mapping
}

/// "1.234.567": one to three leading digits, not zero, then groups of exactly three.
private func isGrouped(_ text: Substring, by separator: Character) -> Bool {
    let parts = text.split(separator: separator, omittingEmptySubsequences: false)
    guard let first = parts.first, (1...3).contains(first.count), first.first != "0" else { return false }
    return parts.dropFirst().allSatisfy { $0.count == 3 }
}

/// nil rather than a guess when the separators make no sense.
public func parseAmount(_ text: String) -> Decimal? {
    var value = text.lowercased()
    for symbol in ["rupiah", "rp.", "rp", "idr", "usd", "gbp", "eur", "$", "€", "£", " ", "\u{00A0}"] {
        value = value.replacingOccurrences(of: symbol, with: "")
    }
    if value.hasSuffix(",-") { value.removeLast(2) }
    guard let first = value.first, first.isNumber, value.last?.isNumber == true,
          value.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }) else { return nil }

    var decimalSeparator: Character?
    let used = Set(value.filter { !$0.isNumber })
    if used.count == 2 {
        let decimal = value.last { !$0.isNumber }!
        let grouping: Character = decimal == "." ? "," : "."
        let parts = value.split(separator: decimal, omittingEmptySubsequences: false)
        guard parts.count == 2, isGrouped(parts[0], by: grouping), !parts[1].contains(grouping) else { return nil }
        decimalSeparator = decimal
    } else if let only = used.first, !isGrouped(value[...], by: only) {
        guard value.filter({ $0 == only }).count == 1 else { return nil }
        decimalSeparator = only
    }
    let normalized = value.compactMap { char -> Character? in
        if char.isNumber { return char }
        return char == decimalSeparator ? "." : nil
    }
    return Decimal(string: String(normalized), locale: Locale(identifier: "en_US_POSIX"))
}

/// Text that `parseAmount` reads back as the same number.
public func amountText(_ amount: Decimal) -> String {
    var value = "\(amount)"
    // A trailing zero keeps "1.125" from being read as a thousands separator.
    if let dot = value.firstIndex(of: "."), value[value.index(after: dot)...].count == 3 { value += "0" }
    return value
}

public func isWholeRupiah(_ amount: Decimal) -> Bool {
    var value = amount, rounded = Decimal()
    NSDecimalRound(&rounded, &value, 0, .plain)
    return rounded == amount
}

private func currencyCode(cell: String, price: String) -> String? {
    let text = cell.uppercased()
    if text.isEmpty {
        let lower = price.lowercased()
        if lower.contains("$") || lower.contains("usd") { return "USD" }
        if lower.contains("€") || lower.contains("eur") { return "EUR" }
        if lower.contains("£") || lower.contains("gbp") { return "GBP" }
        return "IDR"
    }
    if ["RP", "RP.", "RUPIAH"].contains(text) { return "IDR" }
    return text.count == 3 && text.allSatisfy({ $0.isASCII && $0.isLetter }) ? text : nil
}

private func makeDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
    guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
    let check = calendar.dateComponents([.year, .month, .day], from: date)
    return check.year == year && check.month == month && check.day == day ? date : nil
}

private let monthPrefixes = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "mei": 5, "may": 5, "jun": 6, "jul": 7,
                             "agu": 8, "aug": 8, "sep": 9, "okt": 10, "oct": 10, "nov": 11, "des": 12, "dec": 12]

private func parseDate(_ text: String, today: Date, calendar: Calendar, backdated: Bool = false) -> Date? {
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
        return makeDate(year: year < 100 ? year + 2000 : year, month: month, day: day, calendar: calendar)
    }
    // A bare day of month: the nearest month from today that has it. `backdated` looks the other way,
    // so a monthly bill on the 31st is still charged at the end of a shorter current month.
    guard let wanted = Int(text), (1...31).contains(wanted) else { return nil }
    let start = calendar.startOfDay(for: today)
    let now = calendar.dateComponents([.year, .month], from: start)
    for offset in 0..<13 {
        let index = now.year! * 12 + now.month! - 1 + (backdated ? -offset : offset)
        if let date = makeDate(year: index / 12, month: index % 12 + 1, day: wanted, calendar: calendar),
           backdated ? date <= start : date >= start {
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
        if words.count == 2, let n = Int(words[0]), (1...120).contains(n), ["bulan", "months", "month"].contains(words[1]) {
            return .months(n)
        }
        return nil
    }
}

private let typeNames: [String: PaymentType] = [
    "": .recurring, "recurring": .recurring, "berulang": .recurring,
    "fixed": .fixed, "berjangka": .fixed, "cicilan": .fixed,
    "one-time": .oneTime, "onetime": .oneTime, "sekali": .oneTime,
]

private let statusNames: [String: SubStatus] = [
    "": .active, "active": .active, "aktif": .active, "trial": .trial,
    "paused": .paused, "jeda": .paused, "cancelled": .cancelled, "berhenti": .cancelled,
]

public func importRows(_ rows: [[String]], mapping: [ImportField: Int], today: Date,
                       language: Language = .id, calendar: Calendar, hasHeader: Bool = true) -> ImportResult {
    var result = ImportResult(subscriptions: [], errors: [])
    var methods: [String: PaymentMethodInfo] = [:]

    for (index, row) in rows.enumerated().dropFirst(hasHeader ? 1 : 0) {
        func value(_ field: ImportField) -> String {
            guard let column = mapping[field], column >= 0, column < row.count else { return "" }
            return row[column].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
        func fail(_ reason: String) { result.errors.append(RowError(line: index + 1, reason: reason)) }
        if row == [brokenQuoteRow] { fail(language.pick("Tanda kutip tidak ditutup dengan benar", "Quote is not closed properly")); continue }

        let name = value(.name)
        guard !name.isEmpty else { fail(language.pick("Nama kosong", "Name is empty")); continue }
        guard let price = parseAmount(value(.price)), price > 0 else { fail(language.pick("Harga kosong atau tidak valid", "Price is empty or invalid")); continue }
        guard let currency = currencyCode(cell: value(.currency), price: value(.price)) else {
            fail(language.pick("Mata uang tidak dikenal: \(value(.currency))", "Unknown currency: \(value(.currency))")); continue
        }
        guard currency != "IDR" || isWholeRupiah(price) else {
            fail(language.pick("Harga rupiah tidak boleh berpecahan: \(value(.price))", "Rupiah price cannot have a fraction: \(value(.price))")); continue
        }
        guard let cycle = parseCycle(value(.cycle)) else { fail(language.pick("Siklus tidak dikenal: \(value(.cycle))", "Unknown cycle: \(value(.cycle))")); continue }
        guard let type = typeNames[value(.type).lowercased()] else {
            fail(language.pick("Tipe tidak dikenal: \(value(.type))", "Unknown type: \(value(.type))")); continue
        }
        var paymentCount = 0
        if type == .fixed {
            guard let count = Int(value(.paymentCount)), (1...600).contains(count) else {
                fail(language.pick("Jumlah pembayaran tidak valid", "Number of payments is invalid")); continue
            }
            paymentCount = count
        }
        // A bare day of a running monthly bill means the latest one; otherwise the coming one.
        guard let date = parseDate(value(.date), today: today, calendar: calendar,
                                   backdated: type == .recurring && cycle == .months(1)) else {
            fail(language.pick("Tanggal kosong atau tidak valid", "Date is empty or invalid")); continue
        }
        guard let status = statusNames[value(.status).lowercased()] else {
            fail(language.pick("Status tidak dikenal: \(value(.status))", "Unknown status: \(value(.status))")); continue
        }
        var trialEnd: Date?
        if !value(.trialEnd).isEmpty {
            guard let end = parseDate(value(.trialEnd), today: today, calendar: calendar) else {
                fail(language.pick("Tanggal trial tidak valid", "Trial date is invalid")); continue
            }
            trialEnd = end
        }
        var estimate: Decimal?
        if !value(.idrEstimate).isEmpty {
            guard let amount = parseAmount(value(.idrEstimate)) else { fail(language.pick("Perkiraan Rp tidak valid", "Rupiah estimate is invalid")); continue }
            estimate = amount
        }

        var method: PaymentMethodInfo?
        let methodName = value(.method)
        if !methodName.isEmpty {
            method = methods[methodName.lowercased()]
                ?? PaymentMethodInfo(name: methodName, kind: MethodKind(rawValue: value(.methodKind).lowercased()) ?? .other)
            methods[methodName.lowercased()] = method
        }

        var info = SubscriptionInfo(
            name: name, price: price,
            currency: currency,
            idrEstimate: estimate, cycle: cycle, anchor: date, method: method,
            category: value(.category), status: status, trialEnd: trialEnd,
            notes: value(.notes), cancelURL: value(.cancelURL))
        info.account = value(.account)
        info.owner = value(.owner)
        info.type = type
        info.paymentCount = paymentCount
        if !value(.members).isEmpty {
            let people = try? JSONDecoder().decode([SharedPerson].self, from: Data(value(.members).utf8))
            var valid = people != nil
            for person in people ?? [] {
                let amount = person.bagian.flatMap(parseAmount)
                guard let since = parseDate(person.sejak, today: today, calendar: calendar),
                      person.bagian == nil || amount != nil else { valid = false; break }
                let member = Member(name: person.nama, amount: amount, since: since)
                info.members.append(member)
                for (day, paidOn) in person.bayar ?? [:] { info.memberPaid[paymentKey(member.id, day)] = paidOn }
            }
            guard valid else { fail(language.pick("Data patungan tidak valid", "Sharing data is invalid")); continue }
        }
        result.subscriptions.append(info)
    }
    return result
}

public func exportRows(_ subs: [SubscriptionInfo], calendar: Calendar) -> [[String]] {
    func text(_ date: Date?) -> String {
        guard let date else { return "" }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
    func cycle(_ value: BillingCycle) -> String {
        switch value {
        case .weekly: return "mingguan"
        case .months(1): return "bulanan"
        case .months(let n): return "\(n) bulan"
        case .yearly: return "tahunan"
        }
    }
    func people(_ sub: SubscriptionInfo) -> String {
        guard !sub.members.isEmpty else { return "" }
        let list = sub.members.map { member in
            let prefix = paymentKey(member.id, "")
            let paid = sub.memberPaid.filter { $0.key.hasPrefix(prefix) }
                .map { (String($0.key.dropFirst(prefix.count)), $0.value) }
            return SharedPerson(nama: member.name, bagian: member.amount.map(amountText), sejak: text(member.since),
                                bayar: paid.isEmpty ? nil : Dictionary(uniqueKeysWithValues: paid))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(list)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
    let header = ImportField.allCases.map { columnNames[$0]![0] }
    return [header] + subs.map { sub in
        ImportField.allCases.map { field in
            switch field {
            case .name: return sub.name
            case .account: return sub.account
            case .price: return amountText(sub.price)
            case .currency: return sub.currency
            case .idrEstimate: return sub.idrEstimate.map(amountText) ?? ""
            case .cycle: return cycle(sub.cycle)
            case .date: return text(sub.anchor)
            case .method: return sub.method?.name ?? ""
            case .methodKind: return sub.method?.kind.rawValue ?? ""
            case .category: return sub.category
            case .status: return sub.status.rawValue
            case .trialEnd: return text(sub.trialEnd)
            case .notes: return sub.notes
            case .cancelURL: return sub.cancelURL
            case .members: return people(sub)
            case .owner: return sub.owner
            case .type: return sub.type.rawValue
            case .paymentCount: return sub.type == .fixed ? String(sub.paymentCount) : ""
            }
        }
    }
}
