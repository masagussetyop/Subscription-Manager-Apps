import SwiftUI

/// The bar above a list while entries are being picked for deleting.
struct SelectionBar: View {
    @Binding var selected: Set<UUID>
    /// What is on screen; "select all" and delete never reach past it.
    let shown: [UUID]
    let delete: () -> Void
    let done: () -> Void
    @Environment(AppState.self) private var state

    var body: some View {
        let count = selected.intersection(shown).count
        HStack(spacing: 12) {
            Text(state.t("\(count) dipilih", "\(count) selected")).font(.headline).monospacedDigit()
            Button(count == shown.count ? state.t("Batalkan semua", "Select none") : state.t("Pilih semua", "Select all")) {
                selected = count == shown.count ? [] : Set(shown)
            }
            .buttonStyle(.link)
            Spacer()
            Button(state.t("Hapus", "Delete"), systemImage: "trash", role: .destructive, action: delete)
                .disabled(count == 0)
            Button(state.t("Selesai", "Done"), action: done)
                .keyboardShortcut(.cancelAction)
        }
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// A row that is opened by a double click, or ticked by a single one while picking.
struct SelectableRow: ViewModifier {
    let id: UUID
    let selecting: Bool
    @Binding var selected: Set<UUID>
    let open: () -> Void

    func body(content: Content) -> some View {
        if selecting {
            let on = selected.contains(id)
            Button {
                selected.formSymmetricDifference([id])
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    content.allowsHitTesting(false)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            content.contentShape(Rectangle()).onTapGesture(count: 2, perform: open)
        }
    }
}
