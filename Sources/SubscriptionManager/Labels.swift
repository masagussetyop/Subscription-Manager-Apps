import Foundation
import SubscriptionCore

// Wording shared by the Mac and iPhone screens.

/// "Hari ini", "5 hari lagi"; further than a month away reads better as a date.
func relativeDue(_ date: Date, today: Date, _ language: Language) -> String {
    let days = appCalendar.dateComponents([.day], from: appCalendar.startOfDay(for: today),
                                          to: appCalendar.startOfDay(for: date)).day ?? 0
    switch days {
    case 0: return language.pick("Hari ini", "Today")
    case 1: return language.pick("Besok", "Tomorrow")
    case 2...30: return language.pick("\(days) hari lagi", "in \(days) days")
    default: return shortDate(date, language)
    }
}

extension MethodKind {
    func label(_ language: Language) -> String {
        switch self {
        case .debit: "Debit"
        case .credit: language == .id ? "Kredit" : "Credit"
        case .ewallet: "E-wallet"
        case .other: language == .id ? "Lainnya" : "Other"
        }
    }

    var icon: String {
        switch self {
        case .debit: "creditcard"
        case .credit: "creditcard.fill"
        case .ewallet: "wallet.pass"
        case .other: "banknote"
        }
    }
}

extension BillingCycle {
    func label(_ language: Language) -> String {
        switch self {
        case .weekly: language.pick("Mingguan", "Weekly")
        case .months(1): language.pick("Bulanan", "Monthly")
        case .months(let n): language.pick("Tiap \(n) bulan", "Every \(n) months")
        case .yearly: language.pick("Tahunan", "Yearly")
        }
    }
}

extension SubStatus {
    func label(_ language: Language) -> String {
        switch self {
        case .active: language.pick("Aktif", "Active")
        case .trial: "Trial"
        case .paused: language.pick("Jeda", "Paused")
        case .cancelled: language.pick("Berhenti", "Cancelled")
        }
    }
}

extension PaymentType {
    func label(_ language: Language) -> String {
        switch self {
        case .recurring: language.pick("Berulang", "Recurring")
        case .fixed: language.pick("Berjangka", "Fixed")
        case .oneTime: language.pick("Sekali bayar", "One-time")
        }
    }
}

extension ImportField {
    func label(_ language: Language) -> String {
        switch self {
        case .name: language.pick("Nama", "Name")
        case .account: language.pick("Akun / label", "Account / label")
        case .price: language.pick("Harga", "Price")
        case .currency: language.pick("Mata uang", "Currency")
        case .idrEstimate: language.pick("Perkiraan Rp", "Rupiah estimate")
        case .cycle: language.pick("Siklus", "Cycle")
        case .date: language.pick("Tanggal tagih", "Billing date")
        case .method: language.pick("Metode bayar", "Payment method")
        case .methodKind: language.pick("Jenis metode", "Method type")
        case .category: language.pick("Kategori", "Category")
        case .status: "Status"
        case .trialEnd: language.pick("Trial berakhir", "Trial ends")
        case .notes: language.pick("Catatan", "Notes")
        case .cancelURL: language.pick("Link berhenti", "Cancellation link")
        case .members: language.pick("Patungan", "Shared with")
        case .owner: language.pick("Bayar ke", "Pay to")
        case .type: language.pick("Tipe", "Type")
        case .paymentCount: language.pick("Jumlah pembayaran", "Number of payments")
        }
    }
}

private func dayDate(_ key: String) -> Date? {
    let parts = key.split(separator: "-").compactMap { Int($0) }
    guard parts.count == 3 else { return nil }
    return appCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
}

/// "5 Des" for a stored billing day.
func dayText(_ key: String, _ language: Language) -> String {
    dayDate(key).map { shortDate($0, language) } ?? key
}
