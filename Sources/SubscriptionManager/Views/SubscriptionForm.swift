import SwiftUI
import SwiftData
import SubscriptionCore

struct SubscriptionForm: View {
    let record: SubscriptionRecord?

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @State private var draft: SubscriptionDraft
    @State private var methodID: UUID?
    @State private var newMethod = ""

    init(record: SubscriptionRecord?) {
        self.record = record
        _draft = State(initialValue: record.map { SubscriptionDraft($0.info) } ?? SubscriptionDraft())
        _methodID = State(initialValue: record?.method?.id)
    }

    var body: some View {
        Form {
            TextField("Nama", text: $draft.name)
            TextField("Harga", text: $draft.priceText)
            Picker("Mata uang", selection: $draft.currency) {
                ForEach(currencies, id: \.self) { Text($0) }
            }
            if draft.currency != "IDR" {
                TextField("Perkiraan dalam Rp (opsional)", text: $draft.estimateText)
            }
            Picker("Siklus", selection: $draft.cycle) {
                ForEach(cycles, id: \.self) { Text($0.label).tag($0) }
            }
            Picker("Status", selection: $draft.status) {
                ForEach(SubStatus.allCases, id: \.self) { Text($0.label) }
            }
            if draft.status == .trial {
                DatePicker("Trial berakhir", selection: $draft.trialEnd, displayedComponents: .date)
            } else {
                DatePicker("Tanggal tagih", selection: $draft.anchor, displayedComponents: .date)
            }
            Picker("Metode bayar", selection: $methodID) {
                Text("Tanpa metode").tag(UUID?.none)
                ForEach(methods) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            if methodID == nil {
                TextField("Atau metode baru (mis. BCA Debit)", text: $newMethod)
            }
            TextField("Kategori", text: $draft.category)
            TextField("Link untuk berhenti", text: $draft.cancelURL)
            TextField("Catatan", text: $draft.notes, axis: .vertical)
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 520)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Simpan", action: save).disabled(draft.build() == nil)
            }
        }
    }

    private var currencies: [String] {
        let common = ["IDR", "USD", "EUR", "SGD", "GBP", "JPY", "AUD", "MYR"]
        return common.contains(draft.currency) ? common : common + [draft.currency]
    }

    private var cycles: [BillingCycle] {
        let common: [BillingCycle] = [.weekly, .months(1), .months(2), .months(3), .months(6), .yearly]
        return common.contains(draft.cycle) ? common : common + [draft.cycle]
    }

    private func save() {
        guard let info = draft.build() else { return }
        var method = methods.first { $0.id == methodID }
        let typed = newMethod.trimmingCharacters(in: .whitespaces)
        if method == nil, !typed.isEmpty {
            method = methods.first { $0.name.localizedCaseInsensitiveCompare(typed) == .orderedSame }
            if method == nil {
                let created = PaymentMethodRecord(name: typed, kind: .other)
                context.insert(created)
                method = created
            }
        }
        let target = record ?? SubscriptionRecord()
        if record == nil { context.insert(target) }
        target.apply(info, method: method)
        state.save(context)
        dismiss()
    }
}

extension BillingCycle {
    var label: String {
        switch self {
        case .weekly: "Mingguan"
        case .months(1): "Bulanan"
        case .months(let n): "Tiap \(n) bulan"
        case .yearly: "Tahunan"
        }
    }
}
