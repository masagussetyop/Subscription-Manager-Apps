import SwiftData
import SwiftUI
import SubscriptionCore

enum PhoneTab: String, CaseIterable {
    case summary, calendar, subscriptions, history, more

    func title(_ language: Language) -> String {
        switch self {
        case .summary: AppSection.summary.title(language)
        case .calendar: AppSection.calendar.title(language)
        case .subscriptions: AppSection.subscriptions.title(language)
        case .history: AppSection.history.title(language)
        case .more: language.pick("Lainnya", "More")
        }
    }

    var icon: String {
        switch self {
        case .summary: AppSection.summary.icon
        case .calendar: AppSection.calendar.icon
        case .subscriptions: AppSection.subscriptions.icon
        case .history: AppSection.history.icon
        case .more: "ellipsis.circle"
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var state
    @State private var tab = PhoneTab.summary

    var body: some View {
        @Bindable var state = state
        TabView(selection: $tab) {
            ForEach(PhoneTab.allCases, id: \.self) { item in
                NavigationStack {
                    screen(item)
                        .navigationTitle(item.title(state.language))
                }
                .tabItem { Label(item.title(state.language), systemImage: item.icon) }
                .tag(item)
            }
        }
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 56) }
        .sheet(isPresented: $state.addingNew, onDismiss: { state.newDate = nil }) {
            SubscriptionSheet(record: nil, date: state.newDate)
        }
        .alert(state.t("Ada masalah", "Something went wrong"), isPresented: Binding(
            get: { state.errorMessage != nil }, set: { if !$0 { state.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.errorMessage ?? "")
        }
    }

    @ViewBuilder private func screen(_ item: PhoneTab) -> some View {
        switch item {
        case .summary: SummaryScreen()
        case .subscriptions: SubscriptionsScreen()
        case .calendar: CalendarScreen()
        case .history: HistoryScreen()
        case .more: MoreScreen()
        }
    }
}
