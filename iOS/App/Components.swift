import SwiftData
import SwiftUI
import SubscriptionCore

/// The service's logo, or its initial on a coloured tile while there is none.
struct Monogram: View {
    let name: String
    var size: CGFloat = 36
    var circle = false
    @Environment(AppState.self) private var state

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: circle ? size / 2 : size * 0.26, style: circle ? .circular : .continuous)
        Group {
            if let logo = state.logos.image(for: name) {
                Image(uiImage: logo).resizable().scaledToFill()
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

/// The bank's or wallet's logo when the nickname names one, otherwise an icon for the kind.
struct MethodLogo: View {
    let name: String?
    let kind: MethodKind?
    var size: CGFloat = 36
    /// The method whose own picture to show, when it has one.
    var id: UUID? = nil
    @Environment(AppState.self) private var state

    var body: some View {
        mark.task(id: id) { if let id { state.logos.loadLocal(methodLogoKey(id)) } }
    }

    @ViewBuilder private var mark: some View {
        if let id, let own = state.logos.image(for: methodLogoKey(id)) {
            Image(uiImage: own).resizable().scaledToFill()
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

/// An amount, with its value in the default currency underneath when it differs.
struct Amount: View {
    let money: Money
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(formatMoney(money)).monospacedDigit()
            if let approx = state.approximately(money) {
                Text(approx).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

/// One charge with its paid tick.
struct ChargeRow: View {
    let charge: Charge
    let records: [SubscriptionRecord]
    @Environment(AppState.self) private var state

    var body: some View {
        let paid = charge.isPaid(calendar: appCalendar)
        let late = !paid && charge.date < appCalendar.startOfDay(for: state.today)
        HStack(spacing: 12) {
            PaidToggle(charge: charge, records: records)
                .buttonStyle(.borderless)
            Monogram(name: charge.sub.name, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(charge.sub.title).strikethrough(paid)
                Text(detail(late: late))
                    .font(.footnote).foregroundStyle(late ? Color.red : Color.secondary)
            }
            Spacer(minLength: 8)
            // Stacked, so the detail on the left keeps its width.
            VStack(alignment: .trailing, spacing: 4) {
                Amount(money: charge.money)
                if late { SkipButton(charge: charge, records: records) }
            }
        }
        .opacity(paid ? 0.55 : 1)
    }

    private func detail(late: Bool) -> String {
        var parts: [String] = [shortDate(charge.date, state.language),
                               charge.sub.method?.name ?? state.t("Tanpa metode", "No method")]
        if late { parts.append(state.t("terlewat", "overdue")) }
        return parts.joined(separator: " · ")
    }
}

/// Offers to take back the last deletion, for a few seconds.
struct UndoBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context

    var body: some View {
        if let skipped = state.lastSkipped {
            HStack(spacing: 16) {
                Text(state.t("\(skipped.title) dilewati", "\(skipped.title) skipped")).lineLimit(1)
                Button(state.t("Urungkan", "Undo")) { state.undoSkip(skipped, context) }
                    .fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 12)
            .task(id: skipped.id) {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { state.lastSkipped = nil }
            }
        }
        if let entry = state.lastDeleted {
            HStack(spacing: 16) {
                Text(state.t("\(entry.names.count) dihapus", "\(entry.names.count) deleted"))
                Button(state.t("Urungkan", "Undo")) { state.restoreDeleted(entry, context) }
                    .fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 12)
            .task(id: entry.id) {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { state.lastDeleted = nil }
            }
        }
    }
}

extension View {
    /// Shown by the sheet itself, since the root alert cannot appear over it.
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
