import SharedDefaults
import SwiftUI

/// The picker alone on one theme's page, for a script's screenshots: `-themePickerShows <theme>`.
struct ThemePickerCaptureView: View {
    let shown: Theme
    private let defaults = SharedDefaults(canAccessCloud: false)
    @State private var chosen: Theme

    static var fromLaunchArguments: ThemePickerCaptureView? {
        UserDefaults.standard.string(forKey: "themePickerShows").flatMap(Theme.init(rawValue:)).map(ThemePickerCaptureView.init)
    }

    private init(shown: Theme) {
        self.shown = shown
        _chosen = State(initialValue: Theme(storedValue: defaults.keyboardTheme.value))
    }

    var body: some View {
        ConditionalNavigationView {
            ThemePickerView(defaults: defaults, chosen: $chosen, showing: shown)
        }
    }
}
