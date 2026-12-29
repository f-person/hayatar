import HayatarKeyboardCore
import UIKit

/// One theme's page: the keyboard in light above and in dark below, each on a card of iOS's keyboard background for its appearance.
final class ThemePageView: UIView {
    private let preferences: KeyboardPreferences
    private let previews: [(card: UIView, keyboard: KeyboardPreviewView)]
    private static let edgePadding: CGFloat = 12
    private static let leastGap: CGFloat = 16
    private static let roomUnderKeys: CGFloat = 8

    init(preferences: KeyboardPreferences, theme: KeyboardTheme) {
        self.preferences = preferences
        let artwork = KeyArtwork()
        previews = KeyboardAppearance.allCases.map { appearance in
            let card = UIView()
            card.backgroundColor = UIColor(appearance.plainBackdrop)
            card.layer.cornerRadius = 22
            card.layer.cornerCurve = .continuous
            card.clipsToBounds = true
            let keyboard = KeyboardPreviewView(showsSuggestions: preferences.showsSuggestions, theme: theme, appearance: appearance, artwork: artwork)
            card.addSubview(keyboard)
            return (card, keyboard)
        }
        super.init(frame: .zero)
        previews.forEach { addSubview($0.card) }
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let window, bounds.height > 0 else { return }
        let screen = window.screen
        let emptyField = TypingSession(configuration: preferences.typing, field: FieldTraits(), context: HayatarKeyboardCore.DocumentContext())
        let request = preferences.layoutRequest(
            keyboardWidth: Double(window.bounds.width), safeAreaSideInset: 0,
            screen: DeviceScreen(width: Double(screen.bounds.width), height: Double(screen.bounds.height)), scale: Double(screen.scale),
            onPad: traitCollection.userInterfaceIdiom == .pad, state: emptyField.state,
            // A phone with a home button has no globe key of iOS's own under the keyboard.
            showsNextKeyboardKey: window.safeAreaInsets.bottom == 0)
        let layout = KeyboardLayout(request)
        let roomForOne = (bounds.height - 2 * Self.edgePadding - Self.leastGap) / 2 - Self.roomUnderKeys
        let scale = min(1, roomForOne / CGFloat(layout.height), bounds.width / CGFloat(layout.width))
        let cardSize = CGSize(width: CGFloat(layout.width) * scale, height: CGFloat(layout.height) * scale + Self.roomUnderKeys)
        let cardTops = [Self.edgePadding, bounds.height - Self.edgePadding - cardSize.height]
        for ((card, keyboard), top) in zip(previews, cardTops) {
            card.frame = CGRect(x: bounds.midX - cardSize.width / 2, y: top, width: cardSize.width, height: cardSize.height)
            keyboard.show(layout, metrics: request.metrics)
            keyboard.transform = CGAffineTransform(scaleX: scale, y: scale)
            keyboard.center = CGPoint(x: cardSize.width / 2, y: (cardSize.height - Self.roomUnderKeys) / 2)
        }
    }
}
