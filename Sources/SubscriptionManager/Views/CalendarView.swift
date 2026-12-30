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
        // Like Calendar.app, the cells around the month show the neighbouring days.
        let leading = cells.firstIndex { $0 != nil } ?? 0
        let first = cells.compactMap { $0 }.first ?? calendar.startOfDay(for: month)
        let dates = cells.indices.compactMap { calendar.date(byAdding: .day, value: $0 - leading, to: first) }
        let due = dates.isEmpty ? [] : charges(for: records.map(\.info), from: dates[0], through: dates[dates.count - 1], calendar: calendar)
        let byDay = Dictionary(grouping: due) { calendar.startOfDay(for: $0.date) }
        var totals: [String: Decimal] = [:]
        for charge in due where calendar.isDate(charge.date, equalTo: month, toGranularity: .month) {
            totals[charge.money.currency, default: 0] += charge.money.amount
        }

        return VStack(spacing: 0) {
            header(total: state.total(totals))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            HStack(spacing: 0) {
                ForEach(weekdays(calendar), id: \.self) {
                    Text($0).font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 8)
                }
            }
            .padding(.bottom, 4)
            ForEach(0..<dates.count / 7, id: \.self) { week in
                Divider()
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let date = dates[week * 7 + column]
                        if column > 0 { Divider() }
                        cell(date, byDay[date] ?? [], calendar: calendar)
                    }
                }
                .frame(maxHeight: .infinity)
            }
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
                (Text(month.formatted(.dateTime.month(.wide).locale(state.language.locale))).bold()
                    + Text(" " + month.formatted(.dateTime.year().locale(state.language.locale))))
                    .font(.largeTitle)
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
        guard let next = appCalendar.date(byAdding: .month, value: months, to: month) else { return }
        month = next
        selected = nil
    }

    private func cell(_ date: Date, _ charges: [Charge], calendar: Calendar) -> some View {
        let isToday = calendar.isDate(date, inSameDayAs: state.today)
        let inMonth = calendar.isDate(date, equalTo: month, toGranularity: .month)
        let weekday = calendar.component(.weekday, from: date)
        let number = calendar.component(.day, from: date)
        return Button {
            selected = date
        } label: {
            VStack(spacing: 2) {
                HStack {
                    Spacer()
                    // The first of a month carries its name, as in Calendar.app.
                    if number == 1 && !isToday {
                        Text(shortDate(date, state.language)).font(.callout.weight(.medium)).frame(minHeight: 22)
                    } else {
                        Text("\(number)")
                            .font(.callout.weight(isToday ? .bold : .regular))
                            .frame(minWidth: 22, minHeight: 22)
                            .foregroundStyle(isToday ? Color.white : Color.primary)
                            .background(isToday ? Color.red : Color.clear, in: Circle())
                    }
                }
                .opacity(inMonth || isToday ? 1 : 0.35)
                ViewThatFits(in: .horizontal) {
                    logos(charges, showing: 3)
                    logos(charges, showing: 2)
                    logos(charges, showing: 1)
                }
                .opacity(inMonth ? 1 : 0.45)
                Spacer(minLength: 0)
            }
            .padding(4)
            // minWidth 0 keeps all seven columns equal however many logos a day holds.
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .background(selected == date ? Color.accentColor.opacity(0.18)
                        : weekday == 1 || weekday == 7 ? Color.primary.opacity(0.035) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: Binding(get: { selected == date },
                                      set: { if !$0 && selected == date { selected = nil } })) {
            detail(date, charges)
        }
        .accessibilityLabel(shortDate(date, state.language) + (charges.isEmpty ? "" : ": " + charges.map(\.sub.title).joined(separator: ", ")))
        .accessibilityAddTraits(selected == date ? .isSelected : [])
    }

    private func logos(_ charges: [Charge], showing limit: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(charges.prefix(limit), id: \.self) { charge in
                Monogram(name: charge.sub.name, size: 22, circle: true)
                    .overlay(alignment: .bottomTrailing) {
                        if charge.isPaid(calendar: appCalendar) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 10))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .green)
                        }
                    }
            }
            if charges.count > limit {
                Text("+\(charges.count - limit)")
                    .font(.caption2.weight(.semibold))
                    .frame(width: 22, height: 22)
                    .background(.quaternary, in: Circle())
            }
        }
    }

    private func add(on day: Date) {
        selected = nil
        state.newDate = day
        // The sheet cannot open while the popover is still closing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { state.addingNew = true }
    }

    private func detail(_ day: Date, _ charges: [Charge]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(state.language.locale)))
                .font(.headline)
            if charges.isEmpty {
                Text(state.t("Tidak ada tagihan", "Nothing billed")).foregroundStyle(.secondary)
            }
            ForEach(charges.filter { !$0.isPaid(calendar: appCalendar) } + charges.filter { $0.isPaid(calendar: appCalendar) }, id: \.self) { charge in
                HStack(spacing: 10) {
                    PaidToggle(charge: charge, records: records)
                    Monogram(name: charge.sub.name, size: 28, circle: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(charge.sub.title)
                        Text(charge.sub.method?.name ?? state.t("Tanpa metode", "No method"))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 20)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(formatMoney(charge.money)).monospacedDigit()
                        if let approx = state.approximately(charge.money) {
                            Text(approx).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            Divider()
            Button(state.t("Tambah langganan", "Add subscription"), systemImage: "plus") { add(on: day) }
                .buttonStyle(.borderless)
        }
        .padding(14)
        .frame(minWidth: 280)
    }
}
