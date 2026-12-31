import SwiftUI

struct WhatsNewView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ForEach(releaseNotes, id: \.version) { note in
                    Section("\(note.version) · \(title(note.date))") {
                        group(state.t("Fitur", "Features"), "sparkles", note.features)
                        group(state.t("Pembenahan", "Improvements"), "wrench.and.screwdriver", note.fixes)
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(state.t("Tutup", "Close")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 480, height: 560)
    }

    private func group(_ name: String, _ icon: String, _ lines: [ReleaseNote.Line]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(name, systemImage: icon).font(.headline)
            ForEach(lines, id: \.en) { line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(state.t(line.id, line.en)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func title(_ day: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: day) else { return day }
        return date.formatted(.dateTime.day().month(.wide).year().locale(state.language.locale))
    }
}
