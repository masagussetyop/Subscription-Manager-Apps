import SwiftUI
import SwiftData
import SubscriptionCore

struct PaymentMethodsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @Query private var subscriptions: [SubscriptionRecord]
    @State private var adding = false
    @State private var editing: PaymentMethodRecord?
    @State private var deleting: PaymentMethodRecord?
    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var deletingMany = false

    var body: some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if selecting {
                    SelectionBar(selected: $selected, shown: methods.map(\.id), delete: { deletingMany = true }, done: stopSelecting)
                }
            }
            .toolbar {
                Button(state.t("Pilih", "Select"), systemImage: "checklist") {
                    if selecting { stopSelecting() } else { selecting = true }
                }
                .disabled(methods.isEmpty)
                Button(state.t("Tambah", "Add"), systemImage: "plus") { adding = true }
            }
            .sheet(isPresented: $adding) { MethodForm(record: nil) }
            .sheet(item: $editing) { MethodForm(record: $0) }
            .confirmationDialog(state.t("Hapus", "Delete") + " \(deleting?.name ?? "")?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button(state.t("Hapus", "Delete"), role: .destructive) {
                    if let deleting {
                        let key = methodLogoKey(deleting.id)
                        context.delete(deleting)
                        if state.save(context) { state.logos.forget(key) }
                    }
                    deleting = nil
                }
                Button(state.t("Batal", "Cancel"), role: .cancel) { deleting = nil }
            } message: {
                Text(state.t("Langganan yang memakainya tetap ada sebagai \"Tanpa metode\".",
                             "Subscriptions using it are kept as \"No method\"."))
            }
            .confirmationDialog(state.t("Hapus \(picked.count) metode pembayaran?", "Delete \(picked.count) payment methods?"),
                                isPresented: $deletingMany) {
                Button(state.t("Hapus", "Delete"), role: .destructive, action: deletePicked)
                Button(state.t("Batal", "Cancel"), role: .cancel) {}
            } message: {
                Text(picked.map(\.name).joined(separator: ", ") + "\n"
                     + state.t("Langganan yang memakainya tetap ada sebagai \"Tanpa metode\". Tidak bisa dibatalkan.",
                               "Subscriptions using them are kept as \"No method\". This cannot be undone."))
            }
    }

    private var picked: [PaymentMethodRecord] { methods.filter { selected.contains($0.id) } }

    private func stopSelecting() {
        selecting = false
        selected = []
    }

    private func deletePicked() {
        let keys = picked.map { methodLogoKey($0.id) }
        picked.forEach(context.delete)
        if state.save(context) { keys.forEach(state.logos.forget) }
        stopSelecting()
    }

    @ViewBuilder private var content: some View {
        if methods.isEmpty {
            ContentUnavailableView {
                Label(state.t("Belum ada metode pembayaran", "No payment methods yet"), systemImage: "creditcard")
            } description: {
                Text(state.t("Kartu, rekening, atau dompet yang dipakai membayar.", "The cards, accounts or wallets you pay with."))
            } actions: {
                Button(state.t("Tambah metode", "Add method")) { adding = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(MethodKind.allCases, id: \.self) { kind in
                        group(kind, methods.filter { $0.kind == kind })
                    }
                }
                .padding(20)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder private func group(_ kind: MethodKind, _ list: [PaymentMethodRecord]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(kind.label(state.language)) · \(list.count)").font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Card {
                    VStack(spacing: 0) {
                        ForEach(list) { method in
                            if method.id != list.first?.id { Divider().padding(.leading, 48) }
                            row(method)
                                .modifier(SelectableRow(id: method.id, selecting: selecting, selected: $selected) { editing = method })
                                .contextMenu { actions(method) }
                        }
                    }
                    .padding(.vertical, -10)
                }
            }
        }
    }

    private func row(_ method: PaymentMethodRecord) -> some View {
        let count = method.subscriptions.count
        return HStack(spacing: 12) {
            MethodLogo(name: method.name, kind: method.kind, size: 36, id: method.id)
            VStack(alignment: .leading, spacing: 4) {
                Text(method.name)
                HStack(spacing: 6) {
                    if let network = method.network { NetworkBadge(network: network) }
                    Text("\(count) " + state.t("langganan", count == 1 ? "subscription" : "subscriptions"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer()
            balanceColumn(method)
            if !selecting {
                Menu {
                    actions(method)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(state.t("Tindakan", "Actions"))
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder private func actions(_ method: PaymentMethodRecord) -> some View {
        Group {
            Button(state.t("Ubah", "Edit"), systemImage: "pencil") { editing = method }
            Divider()
            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = method }
        }
        .labelStyle(.titleAndIcon)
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

/// The network's mark: Mastercard's two circles, or the word Visa.
private struct NetworkBadge: View {
    let network: CardNetwork

    var body: some View {
        Group {
            switch network {
            case .visa:
                Text("VISA").font(.system(size: 10, weight: .heavy)).italic()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(height: 16)
                    .background(Color(red: 0.1, green: 0.12, blue: 0.44), in: RoundedRectangle(cornerRadius: 3))
            case .mastercard:
                HStack(spacing: -5) {
                    Circle().fill(Color(red: 0.92, green: 0, blue: 0.1))
                    Circle().fill(Color(red: 0.97, green: 0.62, blue: 0.1).opacity(0.9))
                }
                .frame(width: 23, height: 14)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(network.label)
    }
}
