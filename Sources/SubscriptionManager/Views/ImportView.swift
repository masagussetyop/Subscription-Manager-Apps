import SwiftUI
import SwiftData
import SubscriptionCore

struct ImportView: View {
    let rows: [[String]]

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [SubscriptionRecord]
    @State private var mapping: [ImportField: Int]
    @State private var includeDuplicates = false
    @State private var headerRow: Bool
    @State private var failure: String?

    init(rows: [[String]]) {
        self.rows = rows
        let header = hasHeader(rows)
        _headerRow = State(initialValue: header)
        _mapping = State(initialValue: guessMapping(rows: rows, hasHeader: header))
    }

    var body: some View {
        let result = importRows(rows, mapping: mapping, today: state.today, language: state.language, calendar: appCalendar,
                                hasHeader: headerRow)
        let existing = Set(records.map { $0.info.title.lowercased() })
        let duplicates = result.subscriptions.filter { existing.contains($0.title.lowercased()) }
        let count = result.subscriptions.count - (includeDuplicates ? 0 : duplicates.count)

        Form {
            Section(state.t("Cocokkan kolom (Nama, Harga, Tanggal wajib)", "Match columns (Name, Price, Date required)")) {
                Toggle(state.t("Baris pertama adalah judul kolom", "The first row is a header"), isOn: $headerRow)
                    .onChange(of: headerRow) { mapping = guessMapping(rows: rows, hasHeader: headerRow) }
                ForEach(ImportField.allCases, id: \.self) { field in
                    Picker(field.label(state.language), selection: Binding(get: { mapping[field] ?? -1 },
                                                           set: { mapping[field] = $0 < 0 ? nil : $0 })) {
                        Text("—").tag(-1)
                        ForEach(Array((rows.first ?? []).enumerated()), id: \.offset) { index, name in
                            Text(name.isEmpty ? state.t("Kolom", "Column") + " \(index + 1)"
                                 : headerRow ? name : "\(index + 1): \(name)").tag(index)
                        }
                    }
                }
            }
            Section(state.t("Pratinjau: \(result.subscriptions.count) terbaca, \(result.errors.count) bermasalah",
                            "Preview: \(result.subscriptions.count) read, \(result.errors.count) with problems")) {
                ForEach(Array(result.subscriptions.enumerated()), id: \.offset) { _, info in
                    LabeledContent(info.title + (existing.contains(info.title.lowercased()) ? state.t(" (sudah ada)", " (already exists)") : ""),
                                   value: "\(formatMoney(effectiveMoney(info))) · \(shortDate(info.anchor, state.language))")
                }
                ForEach(result.errors, id: \.self) { error in
                    Text(state.t("Baris", "Row") + " \(error.line): \(error.reason)").foregroundStyle(.red)
                }
            }
            if !duplicates.isEmpty {
                Toggle(state.t("Impor juga \(duplicates.count) yang sudah ada", "Also import \(duplicates.count) that already exist"), isOn: $includeDuplicates)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 560)
        .saveFailureAlert($failure, state)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(state.t("Impor", "Import") + " \(count)") {
                    do {
                        try importSubscriptions(result.subscriptions, includeDuplicates: includeDuplicates, into: context)
                        if state.save(context) { return dismiss() }
                        failure = state.errorMessage
                        state.errorMessage = nil
                    } catch {
                        failure = state.t("Gagal mengimpor", "Import failed") + ": \(error.localizedDescription)"
                    }
                    context.rollback()
                }
                .disabled(count == 0)
            }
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
