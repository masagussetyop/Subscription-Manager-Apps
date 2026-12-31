import SwiftUI
import SwiftData
import SubscriptionCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct SubscriptionManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var state: AppState
    private let container: ModelContainer

    init() {
        let state = AppState()
        do {
            container = try makeContainer(inMemory: false)
        } catch {
            reportUnreadableData(error, state.language)
        }
        let main = container.mainContext
        // Set before launch ends, so a press that starts the app is not lost.
        state.scheduler.onPaid = { [unowned state] in state.markPaid($0, main) }
        state.reschedule(main)
        state.autoBackup(main)
        state.rates.onChange = { [unowned state] in state.reschedule(main) }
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
                    state.autoBackup(context)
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

/// Says what is wrong before quitting. The file is left as it is, so it can still be rescued.
@MainActor private func reportUnreadableData(_ error: Error, _ language: Language) -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.activate(ignoringOtherApps: true)
    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = language.pick("Data tidak bisa dibuka", "Your data could not be opened")
    alert.informativeText = language.pick(
        "File datanya mungkin rusak. File itu tidak diubah atau dihapus. Salin folder datanya dulu, lalu pulihkan dari backup.",
        "The data file may be damaged. It was not changed or deleted. Copy the data folder first, then restore from a backup.")
        + "\n\n" + dataFolder.path(percentEncoded: false) + "\n\n" + error.localizedDescription
    alert.addButton(withTitle: language.pick("Tampilkan di Finder", "Show in Finder"))
    alert.addButton(withTitle: language.pick("Keluar", "Quit"))
    if alert.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.activateFileViewerSelecting([dataFolder])
    }
    exit(1)
}
