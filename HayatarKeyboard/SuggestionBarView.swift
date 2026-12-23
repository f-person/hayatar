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

    private static let dividerHeight: CGFloat = 24
    /// Measured on iOS English 27.2: the highlight fills the middle third of the band and is rounded like a capsule.
    private static let swipeHighlightHeight: CGFloat = 38
    private static let likeliestSlot = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        swipeHighlight.cornerRadius = Self.swipeHighlightHeight / 2
        if #available(iOS 13.0, *) {
            swipeHighlight.cornerCurve = .continuous
        }
        swipeHighlight.isHidden = true
        layer.addSublayer(swipeHighlight)
        for label in labels {
            label.textAlignment = .center
            label.font = .systemFont(ofSize: 16)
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
            label.frame = CGRect(x: CGFloat(index) * slotWidth, y: 0, width: slotWidth, height: bounds.height).insetBy(dx: 6, dy: 0)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        swipeHighlight.frame = CGRect(
            x: CGFloat(Self.likeliestSlot) * slotWidth, y: (bounds.height - Self.swipeHighlightHeight) / 2 - 0.5,
            width: slotWidth, height: Self.swipeHighlightHeight)
        for (index, divider) in dividers.enumerated() {
            divider.frame = CGRect(
                x: CGFloat(index + 1) * slotWidth - 1, y: (bounds.height - Self.dividerHeight) / 2 - 0.5,
                width: 1, height: Self.dividerHeight)
        }
        CATransaction.commit()
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let slot = Int(recognizer.location(in: self).x / (bounds.width / CGFloat(labels.count)))
        guard suggestions.indices.contains(slot) else { return }
        onChoose?(suggestions[slot])
    }
}
