import HayatarKeyboardCore
import UIKit

/// One page of a picker: the keyboard these preferences give, once per appearance from the top down, each on a card of
/// iOS's keyboard background for its appearance.
final class KeyboardPreviewPageView: UIView {
    private let preferences: KeyboardPreferences
    private let previews: [(card: UIView, keyboard: KeyboardPreviewView)]
    private static let edgePadding: CGFloat = 12
    private static let leastGap: CGFloat = 16
    private static let roomUnderKeys: CGFloat = 8

    init(preferences: KeyboardPreferences, appearances: [KeyboardAppearance]) {
        self.preferences = preferences
        let artwork = KeyArtwork()
        previews = appearances.map { appearance in
            let card = UIView()
            card.backgroundColor = UIColor(appearance.plainBackdrop)
            card.layer.cornerRadius = 22
            card.layer.cornerCurve = .continuous
            card.clipsToBounds = true
            let keyboard = KeyboardPreviewView(
                showsSuggestions: preferences.showsSuggestions, theme: preferences.theme, appearance: appearance, artwork: artwork)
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

    /// As narrow as the cards come out in a page of `room`, so that a carousel can stand the next page's cards right beside them.
    override func sizeThatFits(_ room: CGSize) -> CGSize {
        guard let fitted = fittedKeyboard(in: room) else { return room }
        return CGSize(width: fitted.cardSize.width, height: room.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let fitted = fittedKeyboard(in: bounds.size) else { return }
        let cardCount = CGFloat(previews.count)
        let cardSize = fitted.cardSize
        let roomForCards = fitted.roomForCards
        // Several cards reach from the top edge to the bottom one, as the theme's two always did; one stands in the middle.
        let step = cardCount > 1 ? (roomForCards - cardSize.height) / (cardCount - 1) : 0
        let firstTop = cardCount > 1 ? Self.edgePadding : bounds.midY - cardSize.height / 2
        for (index, (card, keyboard)) in previews.enumerated() {
            let top = firstTop + CGFloat(index) * step
            card.frame = CGRect(x: bounds.midX - cardSize.width / 2, y: top, width: cardSize.width, height: cardSize.height)
            keyboard.show(fitted.layout, metrics: fitted.metrics)
            keyboard.transform = CGAffineTransform(scaleX: fitted.scale, y: fitted.scale)
            keyboard.center = CGPoint(x: cardSize.width / 2, y: (cardSize.height - Self.roomUnderKeys) / 2)
        }
    }

    private struct FittedKeyboard {
        let layout: KeyboardLayout
        let metrics: KeyMetrics
        let scale: CGFloat
        let cardSize: CGSize
        let roomForCards: CGFloat
    }

    /// The keyboard as wide as the window, scaled down until every card fits a page of `room`.
    private func fittedKeyboard(in room: CGSize) -> FittedKeyboard? {
        guard let window, room.height > 0 else { return nil }
        let screen = window.screen
        let emptyField = TypingSession(configuration: preferences.typing, field: FieldTraits(), context: HayatarKeyboardCore.DocumentContext())
        let request = preferences.layoutRequest(
            keyboardWidth: Double(window.bounds.width), safeAreaSideInset: 0,
            screen: DeviceScreen(width: Double(screen.bounds.width), height: Double(screen.bounds.height)), scale: Double(screen.scale),
            onPad: traitCollection.userInterfaceIdiom == .pad, state: emptyField.state,
            // A phone with a home button has no globe key of iOS's own under the keyboard.
            showsNextKeyboardKey: window.safeAreaInsets.bottom == 0)
        let layout = KeyboardLayout(request)
        let cardCount = CGFloat(previews.count)
        let roomForCards = room.height - 2 * Self.edgePadding
        let roomForOne = (roomForCards - (cardCount - 1) * Self.leastGap) / cardCount - Self.roomUnderKeys
        let scale = min(1, roomForOne / CGFloat(layout.height), room.width / CGFloat(layout.width))
        let cardSize = CGSize(width: CGFloat(layout.width) * scale, height: CGFloat(layout.height) * scale + Self.roomUnderKeys)
        return FittedKeyboard(layout: layout, metrics: request.metrics, scale: scale, cardSize: cardSize, roomForCards: roomForCards)
    }
}
