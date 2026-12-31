import HayatarKeyboardCore
import SharedDefaults
import SwiftUI
import UIKit

/// Pages sideways through the letter layouts on the user's keyboard as `preferences` give it, in the system's appearance.
struct LayoutPager: UIViewRepresentable {
    let layouts: [SLayout]
    let preferences: KeyboardPreferences
    @Binding var shown: SLayout
    @Environment(\.colorScheme) private var colorScheme

    private var appearance: KeyboardAppearance { colorScheme == .dark ? .dark : .light }

    /// What the pages now standing were built from.
    final class Coordinator {
        var preferences: KeyboardPreferences?
        var appearance: KeyboardAppearance?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PageCarouselView {
        context.coordinator.preferences = preferences
        context.coordinator.appearance = appearance
        return PageCarouselView(pageCount: layouts.count, showing: layouts.firstIndex(of: shown) ?? 0, makePage: pageMaker)
    }

    func updateUIView(_ carousel: PageCarouselView, context: Context) {
        carousel.onShow = { shown = layouts[$0] }
        if let index = layouts.firstIndex(of: shown), carousel.shownPage != index {
            carousel.show(index)
        }
        if context.coordinator.preferences != preferences || context.coordinator.appearance != appearance {
            context.coordinator.preferences = preferences
            context.coordinator.appearance = appearance
            carousel.remakePages(with: pageMaker)
        }
    }

    private var pageMaker: (Int) -> KeyboardPreviewPageView {
        let layouts = layouts, preferences = preferences, appearance = appearance
        return { index in
            var laidOut = preferences
            laidOut.settings.letterLayout = layouts[index].letterLayout
            return KeyboardPreviewPageView(preferences: laidOut, appearances: [appearance])
        }
    }
}
