import SwiftData
import SwiftUI
import SubscriptionCore

struct CalendarScreen: View {
    @Environment(AppState.self) private var state
    @Query private var records: [SubscriptionRecord]
    @State private var month = Date()
    @State private var selected: Date?

    var body: some View {
        let calendar = localCalendar
        let cells = monthGrid(containing: month, calendar: calendar)
        // The cells around the month show the neighbouring days.
        let leading = cells.firstIndex { $0 != nil } ?? 0
        let first = cells.compactMap { $0 }.first ?? calendar.startOfDay(for: month)
        let dates = cells.indices.compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: first) }
        let due = dates.isEmpty ? [] : charges(for: records.map(\.info), from: dates[0], through: dates[dates.count - 1], calendar: calendar)
        let byDay = Dictionary(grouping: due) { calendar.startOfDay(for: $0.date) }
        var totals: [String: Decimal] = [:]
        for charge in due where calendar.isDate(charge.date, equalTo: month, toGranularity: .month) {
            totals[charge.money.currency, default: 0] += charge.money.amount
        }
        let day = selected ?? calendar.startOfDay(for: state.today)

        return List {
            Section {
                VStack(spacing: 8) {
                    header(total: state.total(totals))
                    // Not a LazyVGrid: inside a list row its height never settles and UIKit kills the app.
                    Grid(horizontalSpacing: 0, verticalSpacing: 4) {
                        GridRow {
                            ForEach(weekdays(calendar), id: \.self) {
                                Text($0).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                            }
                        }
                        ForEach(0..<dates.count / 7, id: \.self) { week in
                            GridRow {
                                ForEach(dates[week * 7..<week * 7 + 7], id: \.self) { date in
                                    cell(date, byDay[date] ?? [], selected: day, calendar: calendar)
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            detail(day, byDay[day] ?? [])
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(month.formatted(.dateTime.month(.wide).year().locale(state.language.locale)))
                    .font(.title2.weight(.bold))
                Text(state.t("Tagihan bulan ini", "Billed this month") + ": \(total)")
                    .font(.footnote).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Button(state.t("Bulan sebelumnya", "Previous month"), systemImage: "chevron.left") { move(-1) }
                .labelStyle(.iconOnly)
                .frame(width: 36, height: 44)
            Button(state.t("Hari ini", "Today")) {
                month = state.today
                selected = nil
            }
            .font(.subheadline)
            Button(state.t("Bulan berikutnya", "Next month"), systemImage: "chevron.right") { move(1) }
                .labelStyle(.iconOnly)
                .frame(width: 36, height: 44)
        }
        // Several buttons in one list row must not all fire at once.
        .buttonStyle(.borderless)
    }

    private func move(_ months: Int) {
        guard let next = appCalendar.date(byAdding: .month, value: months, to: month),
              let start = appCalendar.dateInterval(of: .month, for: next)?.start else { return }
        month = next
        // The list below follows the month on screen.
        selected = start
    }

    private func cell(_ date: Date, _ charges: [Charge], selected day: Date, calendar: Calendar) -> some View {
        let isToday = calendar.isDate(date, inSameDayAs: state.today)
        let inMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
        let number = calendar.component(.day, from: date)
        return Button {
            selected = date
        } label: {
            VStack(spacing: 3) {
                Text("\(number)")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .frame(width: 26, height: 26)
                    .foregroundStyle(isToday ? Color.white : Color.primary)
                    .background(isToday ? Color.red : Color.clear, in: Circle())
                HStack(spacing: -6) {
                    ForEach(charges.prefix(2), id: \.self) { charge in
                        Monogram(name: charge.sub.name, size: 18, circle: true)
                    }
                    if charges.count > 2 {
                        Text("+\(charges.count - 2)")
                            .font(.system(size: 9, weight: .semibold))
                            .frame(width: 18, height: 18)
                            .background(.quaternary, in: Circle())
                    }
                }
                .frame(height: 18)
            }
            .opacity(inMonth ? 1 : 0.35)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(date == day ? Color.accentColor.opacity(0.18) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(shortDate(date, state.language) + (charges.isEmpty ? "" : ": " + charges.map(\.sub.title).joined(separator: ", ")))
        .accessibilityAddTraits(date == day ? .isSelected : [])
    }

    private func detail(_ day: Date, _ charges: [Charge]) -> some View {
        Section(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(state.language.locale))) {
            if charges.isEmpty {
                Text(state.t("Tidak ada tagihan", "Nothing billed")).foregroundStyle(.secondary)
            }
            ForEach(charges.filter { !$0.isPaid(calendar: appCalendar) } + charges.filter { $0.isPaid(calendar: appCalendar) }, id: \.self) {
                ChargeRow(charge: $0, records: records)
            }
            Button(state.t("Tambah langganan di tanggal ini", "Add subscription on this date"), systemImage: "plus") {
                state.newDate = day
                state.addingNew = true
            }
        }
    }
}
