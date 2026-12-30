import SwiftUI
import SwiftData
import SubscriptionCore

struct PaymentMethodsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Query(sort: \PaymentMethodRecord.name) private var methods: [PaymentMethodRecord]
    @State private var name = ""
    @State private var kind = MethodKind.debit
    @State private var deleting: PaymentMethodRecord?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state.t("Metode baru", "New method")).font(.headline)
                    Card {
                        HStack(spacing: 12) {
                            MethodLogo(name: trimmed, kind: kind, size: 36)
                            TextField(state.t("Nama", "Name"), text: $name, prompt: Text("BCA Debit"))
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .onSubmit(add)
                            kindPicker($kind).labelsHidden().fixedSize()
                            Button(state.t("Tambah", "Add"), action: add)
                                .buttonStyle(.borderedProminent)
                                .disabled(trimmed.isEmpty)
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
        return HStack(spacing: 12) {
            MethodLogo(name: method.name, kind: method.kind, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                TextField(state.t("Nama", "Name"), text: $method.name)
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .onChange(of: method.name) { state.save(context) }
                Text("\(method.subscriptions.count) " + state.t("langganan", method.subscriptions.count == 1 ? "subscription" : "subscriptions"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            kindPicker($method.kind)
                .labelsHidden()
                .fixedSize()
                .onChange(of: method.kindRaw) { state.save(context) }
            Button(state.t("Hapus", "Delete"), systemImage: "trash") { deleting = method }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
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
        context.insert(PaymentMethodRecord(name: trimmed, kind: kind))
        state.save(context)
        name = ""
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
