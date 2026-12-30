import HayatarKeyboardCore
import SharedDefaults
import UIKit

/// The band above the keys: up to three suggestions, the typed word on the left; during a slide, what it may spell.
final class SuggestionBarView: UIView {
    var onChoose: ((Suggestion) -> Void)?
    /// Room at the trailing end that the suggestions leave to what lies over the band there.
    var trailingReserve: CGFloat = 0 { didSet { setNeedsLayout() } }
    private var slotWidth: CGFloat { (bounds.width - trailingReserve) / CGFloat(labels.count) }

    private var suggestions: [Suggestion] = []
    private let labels = (0..<SuggestionBar.slotCount).map { _ in UILabel() }
    private let dividers = (0..<SuggestionBar.slotCount - 1).map { _ in CALayer() }
    private let swipeHighlight = CALayer()
    private var palette = KeyboardPalette(theme: .standard, appearance: .light)
    private var showsSwipeCandidates = false

    /// The system font at 17 pt, as measured on iOS English 27.2.
    private static let font = UIFont.systemFont(ofSize: 17)
    private static let dividerInset: CGFloat = 3
    /// The suggestions keep to the top of a taller band: iOS 26 and later put 18 pt of their own above this view,
    /// which the room below then balances.
    private var contentHeight: CGFloat { min(bounds.height, CGFloat(SuggestionBarHeight.compact.points)) }
    private static let likeliestSlot = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        if #available(iOS 13.0, *) {
            swipeHighlight.cornerCurve = .continuous
        }
        swipeHighlight.isHidden = true
        layer.addSublayer(swipeHighlight)
        for label in labels {
            label.textAlignment = .center
            label.font = Self.font
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            addSubview(label)
        }
        dividers.forEach(layer.addSublayer)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func apply(_ newPalette: KeyboardPalette) {
        palette = newPalette
        colourLabels()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividers.forEach { $0.backgroundColor = UIColor(palette.suggestionDivider).cgColor }
        swipeHighlight.backgroundColor = UIColor(palette.swipeHighlight).cgColor
        CATransaction.commit()
    }

    func show(_ band: SuggestionBand) {
        let texts: [String?]
        switch band {
        case .suggestions(let newSuggestions):
            suggestions = newSuggestions
            showsSwipeCandidates = false
            texts = suggestions.map { $0.showsQuotes ? "«\($0.text)»" : $0.text }
        case .swipeCandidates(let left, let likeliest, let right):
            suggestions = []
            showsSwipeCandidates = true
            texts = [left, likeliest, right]
        }
        for (index, label) in labels.enumerated() {
            label.text = index < texts.count ? texts[index] : nil
        }
        colourLabels()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, divider) in dividers.enumerated() {
            divider.isHidden = index + 1 >= suggestions.count
        }
        swipeHighlight.isHidden = !showsSwipeCandidates
        CATransaction.commit()
    }

    private func colourLabels() {
        for (index, label) in labels.enumerated() {
            let isLikeliest = showsSwipeCandidates && index == Self.likeliestSlot
            label.textColor = UIColor(isLikeliest ? palette.swipeLikeliestText : palette.suggestionText)
        }
    }

    /// The boxes of the slots that hold a suggestion now.
    var shownSlotFrames: [CGRect] {
        labels.prefix(suggestions.count).map(\.frame)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (index, label) in labels.enumerated() {
            label.frame = CGRect(x: CGFloat(index) * slotWidth, y: 0, width: slotWidth, height: contentHeight).insetBy(dx: 6, dy: 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        swipeHighlight.frame = CGRect(x: CGFloat(Self.likeliestSlot) * slotWidth, y: 0, width: slotWidth, height: contentHeight)
        swipeHighlight.cornerRadius = contentHeight / 2
        for (index, divider) in dividers.enumerated() {
            divider.frame = CGRect(
                x: CGFloat(index + 1) * slotWidth - 1, y: Self.dividerInset, width: 1, height: max(0, contentHeight - 2 * Self.dividerInset))
        }
        CATransaction.commit()
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let slot = Int(recognizer.location(in: self).x / slotWidth)
        guard suggestions.indices.contains(slot) else { return }
        onChoose?(suggestions[slot])
    }
}
