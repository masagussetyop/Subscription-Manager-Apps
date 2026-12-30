import SwiftUI
import SwiftData
import SubscriptionCore

struct CalendarView: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]
    @State private var month = Date()
    @State private var selected: Date?

    var body: some View {
        let calendar = localCalendar
        let cells = monthGrid(containing: month, calendar: calendar)
        let days = cells.compactMap { $0 }
        let due = days.isEmpty ? [] : charges(for: records.map(\.info), from: days[0], through: days[days.count - 1], calendar: calendar)
        let byDay = Dictionary(grouping: due) { calendar.startOfDay(for: $0.date) }
        var totals: [String: Decimal] = [:]
        for charge in due { totals[charge.money.currency, default: 0] += charge.money.amount }
        let day = selected ?? calendar.startOfDay(for: state.today)

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(total: state.total(totals))
                Card {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        ForEach(weekdays(calendar), id: \.self) {
                            Text($0).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                            if let date {
                                cell(date, byDay[date] ?? [], calendar: calendar, isSelected: date == day)
                            } else {
                                Color.clear.frame(height: 58)
                            }
                        }
                    }
                }
                detail(day, byDay[day] ?? [])
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private var localCalendar: Calendar {
        var calendar = appCalendar
        calendar.locale = state.language.locale
        calendar.firstWeekday = state.language == .id ? 2 : 1
        return calendar
    }

    private func weekdays(_ calendar: Calendar) -> [String] {
        let names = calendar.shortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(names[start...] + names[..<start])
    }

    private func header(total: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(month.formatted(.dateTime.month(.wide).year().locale(state.language.locale)))
                    .font(.title2.weight(.semibold))
                Text(state.t("Tagihan bulan ini", "Billed this month") + ": \(total)")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            ControlGroup {
                Button(state.t("Bulan sebelumnya", "Previous month"), systemImage: "chevron.left") { move(-1) }
                    .labelStyle(.iconOnly)
                Button(state.t("Hari ini", "Today")) {
                    month = state.today
                    selected = nil
                }
                Button(state.t("Bulan berikutnya", "Next month"), systemImage: "chevron.right") { move(1) }
                    .labelStyle(.iconOnly)
            }
            .fixedSize()
        }
    }

    private func move(_ months: Int) {
        guard let next = appCalendar.date(byAdding: .month, value: months, to: month),
              let start = appCalendar.dateInterval(of: .month, for: next)?.start else { return }
        month = next
        selected = appCalendar.isDate(next, equalTo: state.today, toGranularity: .month) ? nil : start
    }

    private func cell(_ date: Date, _ charges: [Charge], calendar: Calendar, isSelected: Bool) -> some View {
        let isToday = calendar.isDate(date, inSameDayAs: state.today)
        return Button {
            selected = date
        } label: {
            VStack(spacing: 4) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                HStack(spacing: 2) {
                    ForEach(charges.prefix(3), id: \.self) { Monogram(name: $0.sub.name, size: 18) }
                    if charges.count > 3 { Text("+\(charges.count - 3)").font(.caption2).foregroundStyle(.secondary) }
                }
                .frame(height: 18)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(isSelected ? Color.accentColor.opacity(0.22) : charges.isEmpty ? Color.clear : Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shortDate(date, state.language) + (charges.isEmpty ? "" : ": " + charges.map(\.sub.name).joined(separator: ", ")))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(_ day: Date, _ charges: [Charge]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(state.language.locale)))
                .font(.headline)
            Card {
                if charges.isEmpty {
                    Text(state.t("Tidak ada tagihan di tanggal ini", "Nothing billed on this day")).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 10) {
                        ForEach(charges, id: \.self) { charge in
                            HStack(spacing: 12) {
                                Monogram(name: charge.sub.name)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(charge.sub.name)
                                    Text(charge.sub.method?.name ?? state.t("Tanpa metode", "No method"))
                                        .font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(formatMoney(charge.money)).monospacedDigit()
                                    if let approx = state.approximately(charge.money) {
                                        Text(approx).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
