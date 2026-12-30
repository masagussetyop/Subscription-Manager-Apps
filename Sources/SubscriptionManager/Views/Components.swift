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
        return Text(name.prefix(1).uppercased())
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

    var body: some View {
        if let brand = name.flatMap(paymentBrand(for:)) {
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
            MethodLogo(name: short.method.name, kind: short.method.kind)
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

extension MethodKind {
    var icon: String {
        switch self {
        case .debit: "creditcard"
        case .credit: "creditcard.fill"
        case .ewallet: "wallet.pass"
        case .other: "banknote"
        }
    }
}
