import SharedDefaults
import SwiftUI

/// Every theme on the user's own keyboard, one a page; the page shown becomes the keyboard's theme when selected.
struct ThemePickerView: View {
    @Binding var chosen: Theme
    @State private var shown: Theme
    private let defaults: SharedDefaults

    init(defaults: SharedDefaults, chosen: Binding<Theme>, showing: Theme? = nil) {
        _chosen = chosen
        _shown = State(initialValue: showing ?? chosen.wrappedValue)
        self.defaults = defaults
    }

    var body: some View {
        VStack(spacing: 0) {
            ThemePager(defaults: defaults, shown: $shown)
            VStack(spacing: 12) {
                Text(shown.name).font(.headline)
                Button(action: select) {
                    Label(shown == chosen ? "Selected" : "Select", systemImage: shown == chosen ? "checkmark" : "paintpalette")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(shown == chosen)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Theme")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func select() {
        defaults.keyboardTheme.value = shown.rawValue
        chosen = shown
    }
}
