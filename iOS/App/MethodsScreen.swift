import SwiftData
import SwiftUI
import SubscriptionCore

struct MethodsScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @Query private var subscriptions: [SubscriptionRecord]
    @State private var adding = false
    @State private var editing: PaymentMethodRecord?
    @State private var editMode = EditMode.inactive
    @State private var selected: Set<UUID> = []

    var body: some View {
        List(selection: $selected) {
            ForEach(MethodKind.allCases, id: \.self) { kind in
                let list = methods.filter { $0.kind == kind }
                if !list.isEmpty {
                    Section("\(kind.label(state.language)) · \(list.count)") {
                        ForEach(list) { method in
                            Group {
                                // A button would take the tap that should select the row.
                                if editMode.isEditing {
                                    row(method)
                                } else {
                                    Button { editing = method } label: { row(method) }
                                }
                            }
                                .foregroundStyle(.primary)
                                // Deleting can be undone, and is kept 30 days.
                                .swipeActions {
                                    Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) {
                                        state.delete(methods: [method], context)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .overlay {
            if methods.isEmpty {
                ContentUnavailableView {
                    Label(state.t("Belum ada metode pembayaran", "No payment methods yet"), systemImage: "creditcard")
                } description: {
                    Text(state.t("Kartu, rekening, atau dompet yang dipakai membayar.", "The cards, accounts or wallets you pay with."))
                } actions: {
                    Button(state.t("Tambah metode", "Add method")) { adding = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(AppSection.methods.title(state.language))
        .toolbar {
            if !methods.isEmpty { EditButton() }
            if editMode.isEditing {
                let chosen = methods.filter { selected.contains($0.id) }
                Button(state.t("Hapus", "Delete") + " \(chosen.count)", role: .destructive) {
                    state.delete(methods: chosen, context)
                    selected = []
                    editMode = .inactive
                }
                .disabled(chosen.isEmpty)
            }
            Button(state.t("Tambah", "Add"), systemImage: "plus") { adding = true }
        }
        .environment(\.editMode, $editMode)
        .onChange(of: editMode.isEditing) { selected = [] }
        .sheet(isPresented: $adding) { MethodSheet(record: nil) }
        .sheet(item: $editing) { MethodSheet(record: $0) }
    }

    private func row(_ method: PaymentMethodRecord) -> some View {
        let count = method.subscriptions.count
        return HStack(spacing: 12) {
            MethodLogo(name: method.name, kind: method.kind, id: method.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(method.name).fontWeight(.medium)
                Text([method.network?.label, "\(count) " + state.t("langganan", count == 1 ? "subscription" : "subscriptions")]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            balanceColumn(method)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private func balanceColumn(_ method: PaymentMethodRecord) -> some View {
        if let balance = method.balance {
            let short = shortfalls(state.owed(subscriptions.map(\.info)), rates: state.rates.rates)
                .first { $0.method.id == method.id }
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatMoney(Money(amount: balance, currency: method.balanceCurrency))).monospacedDigit()
                if let short {
                    Text(state.t("Kurang", "Short") + " " + formatMoney(short.missing)).font(.caption).foregroundStyle(.red)
                } else {
                    Text(state.t("Cukup untuk 30 hari", "Covers 30 days")).font(.caption).foregroundStyle(.green)
                }
            }
        }
    }
}
