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

    init(rows: [[String]]) {
        self.rows = rows
        _mapping = State(initialValue: guessMapping(header: rows.first ?? []))
    }

    var body: some View {
        let result = importRows(rows, mapping: mapping, today: state.today, calendar: appCalendar)
        let existing = Set(records.map { $0.name.lowercased() })
        let duplicates = result.subscriptions.filter { existing.contains($0.name.lowercased()) }
        let count = result.subscriptions.count - (includeDuplicates ? 0 : duplicates.count)

        Form {
            Section("Cocokkan kolom (Nama, Harga, Tanggal wajib)") {
                ForEach(ImportField.allCases, id: \.self) { field in
                    Picker(field.label, selection: Binding(get: { mapping[field] ?? -1 },
                                                           set: { mapping[field] = $0 < 0 ? nil : $0 })) {
                        Text("—").tag(-1)
                        ForEach(Array((rows.first ?? []).enumerated()), id: \.offset) { index, name in
                            Text(name.isEmpty ? "Kolom \(index + 1)" : name).tag(index)
                        }
                    }
                }
            }
            Section("Pratinjau: \(result.subscriptions.count) terbaca, \(result.errors.count) bermasalah") {
                ForEach(Array(result.subscriptions.enumerated()), id: \.offset) { _, info in
                    LabeledContent(info.name + (existing.contains(info.name.lowercased()) ? " (sudah ada)" : ""),
                                   value: "\(formatMoney(effectiveMoney(info))) · \(shortDate(info.anchor))")
                }
                ForEach(result.errors, id: \.self) { error in
                    Text("Baris \(error.line): \(error.reason)").foregroundStyle(.red)
                }
            }
            if !duplicates.isEmpty {
                Toggle("Impor juga \(duplicates.count) yang sudah ada", isOn: $includeDuplicates)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 560)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Impor \(count)") {
                    do {
                        try importSubscriptions(result.subscriptions, includeDuplicates: includeDuplicates, into: context)
                        state.save(context)
                        dismiss()
                    } catch {
                        state.errorMessage = "Gagal mengimpor: \(error.localizedDescription)"
                        dismiss()
                    }
                }
                .disabled(count == 0)
            }
        }
    }
}

extension ImportField {
    var label: String {
        switch self {
        case .name: "Nama"
        case .price: "Harga"
        case .currency: "Mata uang"
        case .idrEstimate: "Perkiraan Rp"
        case .cycle: "Siklus"
        case .date: "Tanggal tagih"
        case .method: "Metode bayar"
        case .category: "Kategori"
        case .status: "Status"
        case .trialEnd: "Trial berakhir"
        case .notes: "Catatan"
        case .cancelURL: "Link berhenti"
        }
    }
}
