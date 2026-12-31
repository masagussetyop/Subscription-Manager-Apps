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

    var body: some View {
        content
            .toolbar {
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
                                .contentShape(Rectangle())
                                .onTapGesture(count: 2) { editing = method }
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
        .padding(.vertical, 10)
    }

    @ViewBuilder private func actions(_ method: PaymentMethodRecord) -> some View {
        Button(state.t("Ubah…", "Edit…"), systemImage: "pencil") { editing = method }
        Divider()
        Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = method }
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
