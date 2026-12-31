import SwiftUI
import SubscriptionCore

struct MoreScreen: View {
    @Environment(AppState.self) private var state

    var body: some View {
        List {
            Section {
                link(AppSection.methods.title(state.language), AppSection.methods.icon) { MethodsScreen() }
                link(state.t("Pengaturan", "Settings"), "gearshape") { SettingsScreen() }
                link("Data", "externaldrive") { DataScreen() }
            }
            Section {
                link(state.t("Baru dihapus", "Recently deleted"), "trash") { TrashScreen() }
                link(state.t("Yang baru", "What's new"), "sparkles") { NewsScreen() }
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    LabeledContent(state.t("Versi", "Version"), value: version)
                }
            }
        }
    }

    private func link(_ title: String, _ icon: String, @ViewBuilder to screen: @escaping () -> some View) -> some View {
        NavigationLink {
            screen().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        } label: {
            Label(title, systemImage: icon)
        }
    }
}

struct NewsScreen: View {
    @Environment(AppState.self) private var state

    var body: some View {
        List {
            ForEach(releaseNotes, id: \.version) { note in
                Section("\(note.version) · \(longDate(note.date, state.language))") {
                    group(state.t("Fitur", "Features"), "sparkles", note.features)
                    group(state.t("Pembenahan", "Improvements"), "wrench.and.screwdriver", note.fixes)
                }
            }
        }
    }

    @ViewBuilder private func group(_ name: String, _ icon: String, _ lines: [ReleaseNote.Line]) -> some View {
        Label(name, systemImage: icon).font(.headline)
        ForEach(lines, id: \.en) { Text(state.t($0.id, $0.en)) }
    }
}

/// "2026-12-30" reads as "30 Desember 2026".
func longDate(_ day: String, _ language: Language) -> String {
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.dateFormat = "yyyy-MM-dd"
    guard let date = parser.date(from: day) else { return day }
    return date.formatted(.dateTime.day().month(.wide).year().locale(language.locale))
}
