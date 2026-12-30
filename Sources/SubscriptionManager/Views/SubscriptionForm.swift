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
    @State private var service: String

    private static let other = "*other"

    init(record: SubscriptionRecord?) {
        self.record = record
        _draft = State(initialValue: record.map { SubscriptionDraft($0.info) } ?? SubscriptionDraft())
        _methodID = State(initialValue: record?.method?.id)
        let name = record?.name ?? ""
        _service = State(initialValue: name.isEmpty ? "" : serviceNames.contains(name) ? name : Self.other)
    }

    var body: some View {
        Form {
            Section(record == nil ? state.t("Langganan baru", "New subscription") : state.t("Ubah langganan", "Edit subscription")) {
                Picker(state.t("Layanan", "Service"), selection: $service) {
                    Text(state.t("Pilih…", "Choose…")).tag("")
                    ForEach(serviceNames, id: \.self) { Text($0).tag($0) }
                    Divider()
                    Text(state.t("Lainnya…", "Other…")).tag(Self.other)
                }
                .onChange(of: service) { draft.name = service == Self.other ? "" : service }
                if service == Self.other {
                    TextField(state.t("Nama", "Name"), text: $draft.name)
                }
                TextField(state.t("Harga", "Price"), text: $draft.priceText)
                Picker(state.t("Mata uang", "Currency"), selection: $draft.currency) {
                    ForEach(currencies, id: \.self) { Text($0) }
            }
            if draft.currency != "IDR" {
                TextField(state.t("Perkiraan dalam Rp (opsional)", "Estimate in Rp (optional)"), text: $draft.estimateText)
            }
            }
            Section(state.t("Penagihan", "Billing")) {
                Picker(state.t("Siklus", "Cycle"), selection: $draft.cycle) {
                    ForEach(cycles, id: \.self) { Text($0.label(state.language)).tag($0) }
            }
            Picker(state.t("Status", "Status"), selection: $draft.status) {
                ForEach(SubStatus.allCases, id: \.self) { Text($0.label(state.language)) }
            }
            if draft.status == .trial {
                DatePicker(state.t("Trial berakhir", "Trial ends"), selection: $draft.trialEnd, displayedComponents: .date)
            } else {
                DatePicker(state.t("Tanggal tagih", "Billing date"), selection: $draft.anchor, displayedComponents: .date)
            }
            Picker(state.t("Metode bayar", "Payment method"), selection: $methodID) {
                Text(state.t("Tanpa metode", "No method")).tag(UUID?.none)
                ForEach(methods) { Text($0.name).tag(UUID?.some($0.id)) }
            }
            if methodID == nil {
                TextField(state.t("Atau metode baru (mis. BCA Debit)", "Or a new method (e.g. BCA Debit)"), text: $newMethod)
            }
            }
            Section(state.t("Lainnya", "Other")) {
                TextField(state.t("Kategori", "Category"), text: $draft.category)
                TextField(state.t("Link untuk berhenti", "Cancellation link"), text: $draft.cancelURL)
                TextField(state.t("Catatan", "Notes"), text: $draft.notes, axis: .vertical)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 560)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(state.t("Simpan", "Save"), action: save).disabled(draft.build() == nil)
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
    func label(_ language: Language) -> String {
        switch self {
        case .weekly: language.pick("Mingguan", "Weekly")
        case .months(1): language.pick("Bulanan", "Monthly")
        case .months(let n): language.pick("Tiap \(n) bulan", "Every \(n) months")
        case .yearly: language.pick("Tahunan", "Yearly")
        }
    }
}
