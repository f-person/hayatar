import HayatarKeyboardCore
import UIKit

/// The keyboard as it opens on an empty field, in one theme and appearance.
final class KeyboardPreviewView: UIView {
    private let keyboardView: KeyboardView
    private let suggestionBar = SuggestionBarView()
    private let palette: KeyboardPalette
    private var shownLayout: KeyboardLayout?

    init(showsSuggestions: Bool, theme: KeyboardTheme, appearance: KeyboardAppearance, artwork: KeyArtwork) {
        palette = KeyboardPalette(theme: theme, appearance: appearance)
        keyboardView = KeyboardView(artwork: artwork)
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        keyboardView.translatesAutoresizingMaskIntoConstraints = true
        suggestionBar.isHidden = !showsSuggestions
        suggestionBar.apply(palette)
        suggestionBar.show(.suggestions([]))
        addSubview(keyboardView)
        addSubview(suggestionBar)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func show(_ layout: KeyboardLayout, metrics: KeyMetrics) {
        guard layout != shownLayout else { return }
        shownLayout = layout
        bounds = CGRect(x: 0, y: 0, width: layout.width, height: layout.height)
        keyboardView.frame = bounds
        suggestionBar.frame = CGRect(x: 0, y: 0, width: bounds.width, height: CGFloat(metrics.suggestionBandHeight))
        keyboardView.show(layout, palette: palette, cornerRadius: metrics.cornerRadius)
    }
}
