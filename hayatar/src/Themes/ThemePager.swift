import HayatarKeyboardCore
import SharedDefaults
import SwiftUI
import UIKit

/// Pages sideways through every theme on the user's keyboard, in light above and in dark below.
struct ThemePager: UIViewRepresentable {
    let defaults: SharedDefaults
    @Binding var shown: Theme

    private static let themes = Theme.allCases

    /// The settings are read here, when the screen opens: SwiftUI builds a link's destination long before.
    func makeUIView(context: Context) -> PageCarouselView {
        let preferences = KeyboardPreferences(defaults)
        return PageCarouselView(pageCount: Self.themes.count, showing: Self.themes.firstIndex(of: shown) ?? 0) { index in
            var themed = preferences
            themed.theme = Self.themes[index].keyboardTheme
            return KeyboardPreviewPageView(preferences: themed, appearances: KeyboardAppearance.allCases)
        }
    }

    func updateUIView(_ carousel: PageCarouselView, context: Context) {
        carousel.onShow = { shown = Self.themes[$0] }
        if let index = Self.themes.firstIndex(of: shown), carousel.shownPage != index {
            carousel.show(index)
        }
    }
}
