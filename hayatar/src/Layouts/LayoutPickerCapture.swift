import SharedDefaults
import SwiftUI

/// The picker alone on one layout's page, for a script's screenshots: `-layoutPickerShows <layout>`.
struct LayoutPickerCaptureView: View {
    let shown: SLayout
    private let defaults = SharedDefaults(canAccessCloud: false)
    @State private var chosen: SLayout

    static var fromLaunchArguments: LayoutPickerCaptureView? {
        UserDefaults.standard.string(forKey: "layoutPickerShows").flatMap(SLayout.init(rawValue:)).map(LayoutPickerCaptureView.init)
    }

    private init(shown: SLayout) {
        self.shown = shown
        _chosen = State(initialValue: SLayout(storedValue: defaults.layout.value))
    }

    var body: some View {
        ConditionalNavigationView {
            LayoutPickerView(defaults: defaults, chosen: $chosen, showing: shown)
        }
    }
}
