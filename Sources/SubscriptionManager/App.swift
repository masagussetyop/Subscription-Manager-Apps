import SwiftUI
import SwiftData

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct SubscriptionManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var state: AppState
    private let container: ModelContainer

    init() {
        do {
            container = try makeContainer(inMemory: false)
        } catch {
            fatalError("Gagal membuka data: \(error)")
        }
        let state = AppState()
        let main = container.mainContext
        // Set before launch ends, so a press that starts the app is not lost.
        state.scheduler.onPaid = { [unowned state] in state.markPaid($0, main) }
        state.reschedule(main)
        _state = State(initialValue: state)
        Task { await state.rates.refresh() }
        let context = container.mainContext
        for (center, name) in [(NotificationCenter.default, Notification.Name.NSCalendarDayChanged),
                               (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
                               // Picks up notification permission granted in System Settings.
                               (NotificationCenter.default, NSApplication.didBecomeActiveNotification),
                               (NotificationCenter.default, Notification.Name.NSSystemTimeZoneDidChange)] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    state.today = Date()
                    state.reschedule(context)
                    Task { await state.rates.refresh() }
                }
            }
        }
    }

    var body: some Scene {
        Window("Subscription Manager", id: "main") {
            MainView()
                .environment(state)
                .environment(\.locale, state.language.locale)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .modelContainer(container)
        .defaultSize(width: 1200, height: 780)

        MenuBarExtra {
            MenuBarView()
                .environment(state)
                .environment(\.locale, state.language.locale)
                .modelContainer(container)
        } label: {
            Image(nsImage: menuBarIcon)
        }
        .menuBarExtraStyle(.window)
    }
}
