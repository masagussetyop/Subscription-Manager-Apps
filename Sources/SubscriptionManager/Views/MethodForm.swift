import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import SubscriptionCore

/// Adds or edits a payment method, laid out like the subscription form.
struct MethodForm: View {
    let record: PaymentMethodRecord?

    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MethodDraft
    @State private var failure: String?
    @State private var logoFailure: String?
    /// A newly picked picture, or a removal; both take effect on Save.
    @State private var picked: Data?
    @State private var removingLogo = false

    init(record: PaymentMethodRecord?) {
        self.record = record
        let currency = UserDefaults.standard.string(forKey: "currency") ?? "IDR"
        _draft = State(initialValue: record.map { MethodDraft($0, currency: currency) } ?? MethodDraft(currency: currency))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section {
                    TextField(state.t("Nama", "Name"), text: $draft.name, prompt: Text("BCA Debit"))
                        .onSubmit(save)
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
                    TextField(state.t("Saldo", "Balance") + " (\(draft.currency))", text: $draft.balanceText,
                              prompt: Text(state.t("opsional", "optional")))
                        .onChange(of: draft.balanceText) { _, new in
                            // A negative balance is shown after ticking more than it held; typing starts from zero up.
                            guard !new.hasPrefix("-") else { return }
                            let formatted = formatPriceInput(new, currency: draft.currency)
                            if formatted != new { draft.balanceText = formatted }
                        }
                } footer: {
                    Text(state.t("Kalau diisi, app memperingatkan saat saldo tidak cukup.",
                                 "If set, the app warns when it will not cover the charges."))
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 480, height: 440)
        .saveFailureAlert($failure, state)
        .alert(state.t("Logo tidak bisa dipakai", "Could not use that logo"), isPresented: Binding(
            get: { logoFailure != nil }, set: { if !$0 { logoFailure = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(logoFailure ?? "")
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(state.t("Batal", "Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(state.t("Simpan", "Save"), action: save).disabled(!draft.isValid)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            logoButton
            VStack(alignment: .leading, spacing: 2) {
                Text(record == nil ? state.t("Metode pembayaran baru", "New payment method")
                                   : state.t("Ubah metode pembayaran", "Edit payment method"))
                    .font(.title2.weight(.semibold))
                Text(draft.isValid ? "\(draft.trimmedName) · \(draft.kind.label(state.language))" : state.t("Isi nama", "Enter a name"))
                    .font(.subheadline).foregroundStyle(.secondary)
                if hasOwnLogo {
                    Button(state.t("Pakai logo otomatis", "Use the automatic logo")) {
                        picked = nil
                        removingLogo = true
                    }
                    .buttonStyle(.link)
                    .font(.subheadline)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
    }

    private var hasOwnLogo: Bool {
        picked != nil || (!removingLogo && record.map { state.logos.hasChosen(methodLogoKey($0.id)) } == true)
    }

    /// Click or drop a picture to use your own logo.
    private var logoButton: some View {
        Button(action: pickLogo) {
            Group {
                if let picked, let image = NSImage(data: picked) {
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 44 * 0.26, style: .continuous))
                } else {
                    MethodLogo(name: draft.trimmedName, kind: draft.kind, size: 44, id: removingLogo ? nil : record?.id)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "pencil.circle.fill")
                    .font(.system(size: 16))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color.accentColor)
                    .offset(x: 4, y: 4)
            }
        }
        .buttonStyle(.plain)
        .help(state.t("Ganti logo", "Change logo"))
        .accessibilityLabel(state.t("Ganti logo", "Change logo"))
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            useLogo(url)
            return true
        }
    }

    private func pickLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        useLogo(url)
    }

    private func useLogo(_ url: URL) {
        guard let data = try? Data(contentsOf: url), NSImage(data: data) != nil else {
            logoFailure = LogoStore.NotAnImage().localizedDescription
            return
        }
        picked = data
        removingLogo = false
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
