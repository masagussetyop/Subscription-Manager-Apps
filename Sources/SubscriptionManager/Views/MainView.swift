import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        NavigationSplitView {
            List(AppSection.allCases, selection: Binding(get: { state.section },
                                                     set: { state.section = $0 ?? .summary })) { section in
                Label(section.title(state.language), systemImage: section.icon).tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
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
                case .subscriptions: SubscriptionListView()
                case .methods: PaymentMethodsView()
                case .settings: SettingsView()
                }
                }
                .navigationTitle(state.section.title(state.language))
            }
        }
        .sheet(isPresented: $state.addingNew) { SubscriptionForm(record: nil) }
        .alert(state.t("Terjadi masalah", "Something went wrong"), isPresented: Binding(get: { state.errorMessage != nil },
                                                      set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.errorMessage ?? "")
        }
    }
}
