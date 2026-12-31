import SwiftData
import SwiftUI
import SubscriptionCore

/// "Hari ini", "5 hari lagi"; further than a month away reads better as a date.
func relativeDue(_ date: Date, today: Date, _ language: Language) -> String {
    let days = appCalendar.dateComponents([.day], from: appCalendar.startOfDay(for: today),
                                          to: appCalendar.startOfDay(for: date)).day ?? 0
    switch days {
    case 0: return language.pick("Hari ini", "Today")
    case 1: return language.pick("Besok", "Tomorrow")
    case 2...30: return language.pick("\(days) hari lagi", "in \(days) days")
    default: return shortDate(date, language)
    }
}

/// The service's logo, or its initial on a coloured tile while there is none.
struct Monogram: View {
    let name: String
    var size: CGFloat = 32
    var circle = false
    @Environment(AppState.self) private var state

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: circle ? size / 2 : size * 0.26, style: circle ? .circular : .continuous)
        Group {
            if let logo = state.logos.image(for: name) {
                Image(nsImage: logo).resizable().scaledToFill()
            } else {
                initial
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .accessibilityHidden(true)
        .task(id: name) { await state.logos.load(name) }
    }

    private var initial: some View {
        let palette: [Color] = [.blue, .indigo, .purple, .pink, .red, .orange, .green, .teal]
        let index = name.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        let mark = serviceSymbol(name).map { Text(Image(systemName: $0)) } ?? Text(name.prefix(1).uppercased())
        return mark
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette[index % palette.count].gradient)
    }
}

/// Content-layer surface: a fill, never glass.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The bank's or wallet's logo when the nickname names one, otherwise an icon for the kind.
struct MethodLogo: View {
    let name: String?
    let kind: MethodKind?
    var size: CGFloat = 32
    /// The method whose own picture to show, when it has one.
    var id: UUID? = nil
    @Environment(AppState.self) private var state

    var body: some View {
        mark.task(id: id) { if let id { state.logos.loadLocal(methodLogoKey(id)) } }
    }

    @ViewBuilder private var mark: some View {
        if let id, let own = state.logos.image(for: methodLogoKey(id)) {
            Image(nsImage: own).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
                .accessibilityHidden(true)
        } else if let brand = name.flatMap(paymentBrand(for:)) {
            Monogram(name: brand, size: size)
        } else {
            Image(systemName: kind?.icon ?? "questionmark.circle")
                .font(.system(size: size * 0.45))
                .foregroundStyle(.tint)
                .frame(width: size, height: size)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// "Saldo BCA Debit kurang Rp50.000".
struct ShortfallRow: View {
    let short: Shortfall
    @Environment(AppState.self) private var state

    var body: some View {
        HStack(spacing: 12) {
            MethodLogo(name: short.method.name, kind: short.method.kind, id: short.method.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(short.method.name)
                Text(state.t("Saldo belum cukup untuk 30 hari ke depan", "Balance does not cover the next 30 days"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Text(state.t("Kurang", "Short") + " " + formatMoney(short.missing))
                .monospacedDigit().foregroundStyle(.red)
        }
    }
}

/// "Masih dipakai?" for one subscription, with what stopping it would save.
struct CheckRow: View {
    let record: SubscriptionRecord
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @State private var stopping = false

    var body: some View {
        HStack(spacing: 12) {
            Monogram(name: record.name)
            VStack(alignment: .leading, spacing: 2) {
                Text(record.info.title)
                Text(state.t("Hemat", "Save") + " " + state.total(yearlyTotals([record.info])) + state.t(" per tahun kalau berhenti", " a year by stopping"))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button(state.t("Masih dipakai", "Still using")) {
                record.checkedAt = Date()
                state.save(context)
            }
            Button(state.t("Berhenti…", "Stop…")) { stopping = true }
        }
        .confirmationDialog(state.t("Tandai \(record.info.title) sudah berhenti?", "Mark \(record.info.title) as stopped?"), isPresented: $stopping) {
            if let link {
                Button(state.t("Tandai dan buka link berhenti", "Mark and open cancellation page")) {
                    stop()
                    NSWorkspace.shared.open(link)
                }
            }
            Button(state.t("Tandai berhenti", "Mark as stopped")) { stop() }
        } message: {
            Text(state.t("Ini hanya menandai di app. Hentikan juga langganannya di layanan tersebut.",
                         "This only marks it here. Cancel it with the service as well."))
        }
    }

    private var link: URL? {
        guard let url = URL(string: record.cancelURL), ["http", "https"].contains(url.scheme) else { return nil }
        return url
    }

    private func stop() {
        record.statusRaw = SubStatus.cancelled.rawValue
        state.save(context)
    }
}

extension View {
    /// Shown by the sheet itself, since the main window's alert cannot appear over it.
    func saveFailureAlert(_ message: Binding<String?>, _ state: AppState) -> some View {
        alert(state.t("Belum tersimpan", "Not saved"), isPresented: Binding(
            get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text((message.wrappedValue ?? "") + "\n"
                 + state.t("Isianmu masih ada. Coba simpan lagi.", "What you entered is still here. Try saving again."))
        }
    }
}

extension MethodKind {
    func label(_ language: Language) -> String {
        switch self {
        case .debit: "Debit"
        case .credit: language == .id ? "Kredit" : "Credit"
        case .ewallet: "E-wallet"
        case .other: language == .id ? "Lainnya" : "Other"
        }
    }

    var icon: String {
        switch self {
        case .debit: "creditcard"
        case .credit: "creditcard.fill"
        case .ewallet: "wallet.pass"
        case .other: "banknote"
        }
    }
}
