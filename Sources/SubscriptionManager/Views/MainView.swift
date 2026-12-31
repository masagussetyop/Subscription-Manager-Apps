import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            // Rows are drawn here so the active one gets Apple Music's grey pill, not the accent fill.
            List {
                ForEach([AppSection.summary, .calendar, .history], id: \.self) { row($0) }
                Section(state.t("Kelola", "Manage")) {
                    ForEach([AppSection.subscriptions, .methods], id: \.self) { row($0) }
                }
                Section(state.t("Aplikasi", "App")) { row(.settings) }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 220, ideal: 235, max: 300)
        } detail: {
            VStack(spacing: 0) {
                if state.scheduler.denied {
                    Label(state.t("Notifikasi dimatikan. Aktifkan di System Settings > Notifications agar pengingat muncul.",
                                  "Notifications are off. Turn them on in System Settings > Notifications to get reminders."),
                          systemImage: "bell.slash")
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(.yellow.opacity(0.25))
                }
                Group {
                switch state.section {
                case .summary: SummaryView()
                case .calendar: CalendarView()
                case .history: HistoryView()
                case .subscriptions: SubscriptionListView()
                case .methods: PaymentMethodsView()
                case .settings: SettingsView()
                }
                }
                .navigationTitle(state.section.title(state.language))
                .overlay(alignment: .bottom) { UndoBar() }
            }
        }
        .sheet(isPresented: $state.addingNew, onDismiss: { state.newDate = nil }) {
            SubscriptionForm(record: nil, date: state.newDate)
        }
        .alert(state.t("Terjadi masalah", "Something went wrong"), isPresented: Binding(get: { state.errorMessage != nil },
                                                      set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.errorMessage ?? "")
        }
    }

    private func row(_ section: AppSection) -> some View {
        let active = state.section == section
        let number = (AppSection.allCases.firstIndex(of: section) ?? 0) + 1
        return Button {
            state.section = section
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22)
                Text(section.title(state.language))
                    .fontWeight(active ? .semibold : .regular)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(active ? Color.primary.opacity(0.12) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
        .listRowInsets(EdgeInsets())
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
