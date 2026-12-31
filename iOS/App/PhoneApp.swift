import SwiftData
import SwiftUI
import SubscriptionCore

@main
struct PhoneApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var state: AppState
    private let container: ModelContainer?
    private let problem: String?

    init() {
        let state = AppState()
        var container: ModelContainer?
        var problem: String?
        do {
            let opened = try makeContainer(inMemory: false)
            let context = opened.mainContext
            // Set before launch ends, so a press that starts the app is not lost.
            state.scheduler.onPaid = { [unowned state] in state.markPaid($0, context) }
            state.rates.onChange = { [unowned state] in state.reschedule(context) }
            container = opened
        } catch {
            problem = error.localizedDescription
        }
        self.container = container
        self.problem = problem
        _state = State(initialValue: state)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let container {
                    RootView()
                        .modelContainer(container)
                        .task { refresh() }
                        .onChange(of: phase) { if phase == .active { refresh() } }
                        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
                            .receive(on: RunLoop.main)) { _ in refresh() }
                        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
                            .receive(on: RunLoop.main)) { _ in refresh() }
                } else {
                    UnreadableDataView(problem: problem ?? "")
                }
            }
            .environment(state)
            .environment(\.locale, state.language.locale)
        }
    }

    /// A new day, a new time zone, or coming back from Settings can all change what is due.
    private func refresh() {
        guard let context = container?.mainContext else { return }
        state.today = Date()
        state.reschedule(context)
        state.autoBackup(context)
        Task { await state.rates.refresh() }
    }
}

/// Says what is wrong and changes nothing, so the file can still be rescued.
private struct UnreadableDataView: View {
    let problem: String
    @Environment(AppState.self) private var state

    var body: some View {
        ContentUnavailableView {
            Label(state.t("Data tidak bisa dibuka", "Your data could not be opened"), systemImage: "exclamationmark.triangle")
        } description: {
            Text(state.t("File datanya mungkin rusak. File itu tidak diubah atau dihapus. Jangan hapus app ini sebelum datanya diselamatkan.",
                         "The data file may be damaged. It was not changed or deleted. Do not remove the app before the data is rescued.")
                 + "\n\n" + problem)
        }
    }
}
