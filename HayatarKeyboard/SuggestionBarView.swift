import HayatarKeyboardCore
import UIKit

/// The band above the keys: up to three suggestions, the typed word on the left; during a slide, what it may spell.
final class SuggestionBarView: UIView {
    var onChoose: ((Suggestion) -> Void)?

    private var suggestions: [Suggestion] = []
    private let labels = (0..<SuggestionBar.slotCount).map { _ in UILabel() }
    private let dividers = (0..<SuggestionBar.slotCount - 1).map { _ in CALayer() }
    private let swipeHighlight = CALayer()
    private var palette = KeyboardPalette.light
    private var showsSwipeCandidates = false

    /// Measured on iOS English 27.2: suggestions are the system font at 17 pt, their baseline 31.3 pt below the
    /// keyboard's top edge, which is 13.3 pt into this view (iOS draws the 18 pt above it).
    private static let font = UIFont.systemFont(ofSize: 17)
    private static let baseline: CGFloat = 13.3
    /// The middle of the lowercase letters, which the dividers and the highlight are centred on.
    private var middleOfText: CGFloat { Self.baseline - Self.font.xHeight / 2 }
    /// iOS draws the dividers 24 pt tall and the highlight 38 pt, in a band that reaches above this view.
    private var dividerHeight: CGFloat { min(24, 2 * (middleOfText - 1)) }
    private var highlightHeight: CGFloat { max(0, bounds.height - 3) }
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
        dividers.forEach { $0.backgroundColor = UIColor(rgb: palette.suggestionDivider).cgColor }
        swipeHighlight.backgroundColor = UIColor(rgb: palette.swipeHighlight).cgColor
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
            label.textColor = UIColor(rgb: isLikeliest ? palette.swipeLikeliestText : palette.suggestionText)
        }
    }

    /// The boxes of the slots that hold a suggestion now.
    var shownSlotFrames: [CGRect] {
        labels.prefix(suggestions.count).map(\.frame)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let slotWidth = bounds.width / CGFloat(labels.count)
        for (index, label) in labels.enumerated() {
            label.frame = CGRect(
                x: CGFloat(index) * slotWidth, y: Self.baseline - Self.font.ascender, width: slotWidth, height: Self.font.lineHeight
            ).insetBy(dx: 6, dy: 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        swipeHighlight.frame = CGRect(
            x: CGFloat(Self.likeliestSlot) * slotWidth, y: 1, width: slotWidth, height: highlightHeight)
        swipeHighlight.cornerRadius = highlightHeight / 2
        for (index, divider) in dividers.enumerated() {
            divider.frame = CGRect(
                x: CGFloat(index + 1) * slotWidth - 1, y: middleOfText - dividerHeight / 2, width: 1, height: dividerHeight)
        }
        CATransaction.commit()
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let slot = Int(recognizer.location(in: self).x / (bounds.width / CGFloat(labels.count)))
        guard suggestions.indices.contains(slot) else { return }
        onChoose?(suggestions[slot])
    }
}
