import SwiftData
import SwiftUI

/// Offers to take back the last deletion, for a few seconds.
struct UndoBar: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context

    var body: some View {
        if let skipped = state.lastSkipped {
            HStack(spacing: 12) {
                Image(systemName: "forward.end").foregroundStyle(.secondary)
                Text(state.t("\(skipped.title) dilewati", "\(skipped.title) skipped")).lineLimit(1)
                Button(state.t("Urungkan", "Undo")) { state.undoSkip(skipped, context) }
                    .keyboardShortcut("z", modifiers: .command)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 16)
            .task(id: skipped.id) {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { state.lastSkipped = nil }
            }
        }
        if let entry = state.lastDeleted {
            HStack(spacing: 12) {
                Image(systemName: "trash").foregroundStyle(.secondary)
                Text(state.t("\(entry.names.count) dihapus", "\(entry.names.count) deleted"))
                Button(state.t("Urungkan", "Undo")) { state.restoreDeleted(entry, context) }
                    .keyboardShortcut("z", modifiers: .command)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 8, y: 2)
            .padding(.bottom, 16)
            .task(id: entry.id) {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { state.lastDeleted = nil }
            }
        }
    }
}

struct TrashView: View {
    @Environment(AppState.self) private var state
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [Trash.Entry] = []

    var body: some View {
        // A plain stack: a NavigationStack leaves an empty band above its title in a Mac sheet.
        VStack(spacing: 0) {
            Text(state.t("Baru dihapus", "Recently deleted"))
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()
            Group {
                if entries.isEmpty {
                    ContentUnavailableView(state.t("Tidak ada yang dihapus", "Nothing deleted"), systemImage: "trash",
                                           description: Text(state.t("Yang dihapus disimpan 30 hari.", "Deleted entries are kept for 30 days.")))
                } else {
                    List(entries) { entry in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.names.joined(separator: ", ")).lineLimit(3)
                                Text(entry.deletedAt.formatted(.dateTime.day().month(.wide).hour().minute().locale(state.language.locale)))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(state.t("Pulihkan", "Restore")) {
                                state.restoreDeleted(entry, context)
                                entries = state.trash.entries()
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Spacer()
                Button(state.t("Selesai", "Done")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 520, height: 420)
        .onAppear { entries = state.trash.entries() }
    }
}
