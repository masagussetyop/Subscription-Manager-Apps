import SwiftUI
import SwiftData
import SubscriptionCore

struct PaymentMethodsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @State private var name = ""
    @State private var kind = MethodKind.debit
    @State private var network: CardNetwork?
    @Query private var subscriptions: [SubscriptionRecord]
    @State private var deleting: PaymentMethodRecord?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state.t("Metode baru", "New method")).font(.headline)
                    Card {
                        VStack(spacing: 12) {
                            HStack(spacing: 12) {
                                MethodLogo(name: trimmed, kind: kind, size: 36)
                                TextField(state.t("Nama", "Name"), text: $name, prompt: Text("BCA Debit"))
                                    .labelsHidden()
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit(add)
                            }
                            HStack(spacing: 16) {
                                kindPicker($kind).fixedSize()
                                if kind.isCard { networkPicker($network).fixedSize() }
                                Spacer()
                                Button(state.t("Tambah", "Add"), action: add)
                                    .buttonStyle(.borderedProminent)
                                    .disabled(trimmed.isEmpty)
                            }
                        }
                    }
                    Text(state.t("Cukup nama panggilan, misalnya \"BCA Debit\" atau \"GoPay\". Jangan isi nomor kartu.",
                                 "A nickname is enough, such as \"BCA Debit\" or \"GoPay\". Never enter a card number."))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(MethodKind.allCases, id: \.self) { group in
                    let list = methods.filter { $0.kind == group }
                    if !list.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(title(group)).font(.headline)
                            Card {
                                VStack(spacing: 12) {
                                    ForEach(Array(list.enumerated()), id: \.element.id) { index, method in
                                        if index > 0 { Divider() }
                                        row(method)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog(state.t("Hapus", "Delete") + " \(deleting?.name ?? "")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button(state.t("Hapus", "Delete"), role: .destructive) {
                if let deleting {
                    context.delete(deleting)
                    state.save(context)
                }
                deleting = nil
            }
            Button(state.t("Batal", "Cancel"), role: .cancel) { deleting = nil }
        } message: {
            Text(state.t("Langganan yang memakainya tetap ada sebagai \"Tanpa metode\".",
                         "Subscriptions using it are kept as \"No method\"."))
        }
    }

    private func row(_ method: PaymentMethodRecord) -> some View {
        @Bindable var method = method
        let count = method.subscriptions.count
        return HStack(spacing: 12) {
            MethodLogo(name: method.name, kind: method.kind, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                MethodNameField(method: method)
                HStack(spacing: 6) {
                    if let network = method.network { NetworkBadge(network: network) }
                    Text("\(count) " + state.t("langganan", count == 1 ? "subscription" : "subscriptions"))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Spacer()
            balanceColumn(method)
            Menu {
                kindPicker($method.kind).pickerStyle(.menu)
                if method.kind.isCard { networkPicker($method.network).pickerStyle(.menu) }
                Divider()
                Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive) { deleting = method }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(state.t("Tindakan", "Actions"))
            .onChange(of: method.kindRaw) { state.save(context) }
            .onChange(of: method.networkRaw) { state.save(context) }
        }
    }

    private func balanceColumn(_ method: PaymentMethodRecord) -> some View {
        let short = shortfalls(state.owed(subscriptions.map(\.info)), rates: state.rates.rates)
            .first { $0.method.id == method.id }
        return VStack(alignment: .trailing, spacing: 2) {
            BalanceField(method: method)
            if let short {
                Text(state.t("Kurang", "Short") + " " + formatMoney(short.missing)).font(.caption).foregroundStyle(.red)
            } else if method.balance != nil {
                Text(state.t("Cukup untuk 30 hari", "Covers 30 days")).font(.caption).foregroundStyle(.green)
            }
        }
    }

    private func title(_ kind: MethodKind) -> String {
        switch kind {
        case .debit: "Debit"
        case .credit: state.t("Kredit", "Credit")
        case .ewallet: "E-wallet"
        case .other: state.t("Lainnya", "Other")
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    private func add() {
        guard !trimmed.isEmpty else { return }
        let method = PaymentMethodRecord(name: trimmed, kind: kind)
        method.network = kind.isCard ? network : nil
        context.insert(method)
        // The typed name stays when it could not be saved.
        if state.save(context) {
            name = ""
            network = nil
        } else {
            context.rollback()
        }
    }

    private func networkPicker(_ selection: Binding<CardNetwork?>) -> some View {
        Picker(state.t("Jaringan", "Network"), selection: selection) {
            Text(state.t("Tidak diisi", "Not set")).tag(CardNetwork?.none)
            ForEach(CardNetwork.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
        }
    }

    private func kindPicker(_ selection: Binding<MethodKind>) -> some View {
        Picker(state.t("Jenis", "Type"), selection: selection) {
            Text("Debit").tag(MethodKind.debit)
            Text(state.t("Kredit", "Credit")).tag(MethodKind.credit)
            Text("E-wallet").tag(MethodKind.ewallet)
            Text(state.t("Lainnya", "Other")).tag(MethodKind.other)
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

/// Saved on Return or when the field loses focus; an empty name is put back.
private struct MethodNameField: View {
    let method: PaymentMethodRecord
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @FocusState private var focused: Bool
    @State private var text = ""

    var body: some View {
        TextField(state.t("Nama", "Name"), text: $text)
            .labelsHidden()
            .textFieldStyle(.plain)
            .focused($focused)
            .onSubmit(commit)
            .onAppear { text = method.name }
            .onDisappear(perform: commit)
            .onChange(of: focused) { if !focused { commit() } }
            .onChange(of: method.name) { text = method.name }
    }

    private func commit() {
        guard !method.isDeleted else { return }
        let name = text.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != method.name else {
            text = method.name
            return
        }
        method.name = name
        state.save(context)
    }
}

/// Saved on Return or when the field loses focus; empty stops tracking.
private struct BalanceField: View {
    let method: PaymentMethodRecord
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @FocusState private var focused: Bool
    @State private var text = ""

    private var currency: String { method.balance == nil ? state.currency : method.balanceCurrency }

    var body: some View {
        HStack(spacing: 6) {
            Text(state.t("Saldo", "Balance") + " (\(currency))").font(.subheadline).foregroundStyle(.secondary)
            TextField(state.t("Saldo", "Balance"), text: $text, prompt: Text(state.t("opsional", "optional")))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 120)
                .focused($focused)
                .onSubmit(commit)
        }
        .onAppear(perform: reload)
        .onDisappear(perform: commit)
        .onChange(of: focused) { if !focused { commit() } }
        .onChange(of: method.balance) { reload() }
        .onChange(of: text) { _, new in
            // A negative balance is shown after ticking more than it held; typing starts from zero up.
            guard !new.hasPrefix("-") else { return }
            let formatted = formatPriceInput(new, currency: currency)
            if formatted != new { text = formatted }
        }
    }

    private var stored: String {
        guard let balance = method.balance else { return "" }
        return (balance < 0 ? "-" : "") + priceInput(abs(balance), currency: method.balanceCurrency)
    }

    private func reload() { text = stored }

    private func commit() {
        guard !method.isDeleted, text != stored else { return }
        let neutral = currency == "IDR" || currency == "EUR"
            ? text.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            : text.replacingOccurrences(of: ",", with: "")
        method.setBalance(Decimal(string: neutral, locale: Locale(identifier: "en_US_POSIX")), currency: currency)
        state.save(context)
        reload()
    }
}
