import PhotosUI
import SwiftData
import SwiftUI
import SubscriptionCore

struct MethodSheet: View {
    let record: PaymentMethodRecord?

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MethodDraft
    @State private var failure: String?
    @State private var logoFailure: String?
    @State private var photo: PhotosPickerItem?
    /// A newly picked picture, or a removal; both take effect on Save.
    @State private var picked: Data?
    @State private var removingLogo = false

    init(record: PaymentMethodRecord?) {
        self.record = record
        let currency = UserDefaults.standard.string(forKey: "currency") ?? "IDR"
        _draft = State(initialValue: record.map { MethodDraft($0, currency: currency) } ?? MethodDraft(currency: currency))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(state.t("Nama, mis. BCA Debit", "Name, e.g. BCA Debit"), text: $draft.name)
                    Picker(state.t("Jenis", "Type"), selection: $draft.kind) {
                        ForEach(MethodKind.allCases, id: \.self) { Text($0.label(state.language)).tag($0) }
                    }
                    if draft.kind.isCard {
                        Picker(state.t("Jaringan", "Network"), selection: $draft.network) {
                            Text(state.t("Tidak diisi", "Not set")).tag(CardNetwork?.none)
                            ForEach(CardNetwork.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                        }
                    }
                } footer: {
                    Text(state.t("Cukup nama panggilan. Jangan isi nomor kartu.", "A nickname is enough. Never enter a card number."))
                }
                Section {
                    LabeledContent(state.t("Saldo", "Balance") + " (\(draft.currency))") {
                        MoneyField(title: state.t("opsional", "optional"), text: $draft.balanceText, currency: draft.currency)
                    }
                } footer: {
                    Text(state.t("Kalau diisi, app memperingatkan saat saldo tidak cukup.",
                                 "If set, the app warns when it will not cover the charges."))
                }
                Section {
                    HStack(spacing: 12) {
                        logo
                        PhotosPicker(state.t("Ganti logo", "Change logo"), selection: $photo, matching: .images)
                            .buttonStyle(.borderless)
                        Spacer()
                        if hasOwnLogo {
                            Button(state.t("Otomatis", "Automatic")) {
                                picked = nil
                                removingLogo = true
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(record == nil ? state.t("Metode baru", "New method") : state.t("Ubah metode", "Edit method"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(state.t("Simpan", "Save"), action: save).disabled(!draft.isValid)
                }
            }
            .saveFailureAlert($failure, state)
            .alert(state.t("Logo tidak bisa dipakai", "Could not use that logo"), isPresented: Binding(
                get: { logoFailure != nil }, set: { if !$0 { logoFailure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(logoFailure ?? "")
            }
            .onChange(of: photo) { usePhoto() }
        }
        .interactiveDismissDisabled()
    }

    private var hasOwnLogo: Bool {
        picked != nil || (!removingLogo && record.map { state.logos.hasChosen(methodLogoKey($0.id)) } == true)
    }

    @ViewBuilder private var logo: some View {
        if let picked, let image = UIImage(data: picked) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 36 * 0.26, style: .continuous))
        } else {
            MethodLogo(name: draft.trimmedName, kind: draft.kind, id: removingLogo ? nil : record?.id)
        }
    }

    private func usePhoto() {
        guard let item = photo else { return }
        photo = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), UIImage(data: data) != nil else {
                logoFailure = LogoStore.NotAnImage().localizedDescription
                return
            }
            picked = data
            removingLogo = false
        }
    }

    private func save() {
        guard draft.isValid else { return }
        let method = record ?? PaymentMethodRecord(name: draft.trimmedName, kind: draft.kind)
        if record == nil { context.insert(method) }
        draft.apply(to: method)
        if state.save(context) {
            let key = methodLogoKey(method.id)
            do {
                if let picked { try state.logos.choose(picked, for: key) } else if removingLogo { state.logos.forget(key) }
            } catch {
                state.errorMessage = state.t("Logo tidak bisa dipakai", "Could not use that logo") + ": \(error.localizedDescription)"
            }
            return dismiss()
        }
        // Stay open with what was typed, and undo the half-made record so a retry does not double it.
        context.rollback()
        failure = state.errorMessage
        state.errorMessage = nil
    }
}
