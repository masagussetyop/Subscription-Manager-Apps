import SwiftUI
import SubscriptionCore

/// A date row with a roomy calendar popover; the system's pop-up calendar has a fixed, small size.
struct DateField: View {
    let title: String
    @Binding var date: Date

    @Environment(AppState.self) private var state
    @State private var open = false
    @State private var month = Date()

    var body: some View {
        LabeledContent(title) {
            Button {
                month = date
                open = true
            } label: {
                Label(date.formatted(.dateTime.day().month(.abbreviated).year().locale(state.language.locale)),
                      systemImage: "calendar")
            }
            .popover(isPresented: $open, arrowEdge: .bottom) { picker }
        }
    }

    private var calendar: Calendar {
        var calendar = appCalendar
        calendar.locale = state.language.locale
        calendar.firstWeekday = state.language == .id ? 2 : 1
        return calendar
    }

    private var picker: some View {
        let calendar = calendar
        let columns = Array(repeating: GridItem(.fixed(36), spacing: 4), count: 7)
        let names = calendar.shortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return VStack(spacing: 12) {
            header(calendar)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(names[start...] + names[..<start]), id: \.self) {
                    Text($0).font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(height: 20)
                }
                ForEach(Array(monthGrid(containing: month, calendar: calendar).enumerated()), id: \.offset) { _, day in
                    if let day { cell(day, calendar) } else { Color.clear.frame(height: 32) }
                }
            }
            Divider()
            Button(state.t("Hari ini", "Today")) { choose(state.today) }
                .buttonStyle(.link)
        }
        .padding(16)
    }

    private func header(_ calendar: Calendar) -> some View {
        let shownYear = calendar.component(.year, from: month)
        let thisYear = calendar.component(.year, from: state.today)
        let years = Array(min(shownYear, thisYear - 5)...max(shownYear, thisYear + 10))
        return HStack(spacing: 4) {
            Menu(calendar.standaloneMonthSymbols[calendar.component(.month, from: month) - 1]) {
                ForEach(1...12, id: \.self) { number in
                    Button(calendar.standaloneMonthSymbols[number - 1]) {
                        move(.month, number - calendar.component(.month, from: month))
                    }
                }
            }
            .fixedSize()
            Menu(String(shownYear)) {
                ForEach(years, id: \.self) { year in
                    Button(String(year)) { move(.year, year - shownYear) }
                }
            }
            .fixedSize()
            Spacer()
            step(state.t("Bulan sebelumnya", "Previous month"), "chevron.left", -1)
            step(state.t("Bulan berikutnya", "Next month"), "chevron.right", 1)
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(.borderless)
        .font(.headline)
    }

    private func step(_ label: String, _ icon: String, _ months: Int) -> some View {
        Button { move(.month, months) } label: {
            Image(systemName: icon).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private func cell(_ day: Date, _ calendar: Calendar) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: date)
        let today = calendar.isDate(day, inSameDayAs: state.today)
        return Button {
            choose(day)
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .monospacedDigit()
                .fontWeight(selected || today ? .semibold : .regular)
                .foregroundStyle(selected ? Color.white : today ? Color.accentColor : Color.primary)
                .frame(width: 32, height: 32)
                .background(selected ? Color.accentColor : .clear, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.day().month(.wide).year().locale(state.language.locale)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func move(_ component: Calendar.Component, _ value: Int) {
        month = appCalendar.date(byAdding: component, value: value, to: month) ?? month
    }

    private func choose(_ day: Date) {
        date = appCalendar.startOfDay(for: day)
        open = false
    }
}
