import SwiftUI

struct MoreScreen: View {
    @Environment(AppState.self) private var state

    var body: some View {
        List {
            Section {
                NavigationLink {
                    MethodsScreen()
                } label: {
                    Label(AppSection.methods.title(state.language), systemImage: AppSection.methods.icon)
                }
            }
        }
    }
}
