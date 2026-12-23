import HayatarKeyboardCore
import UIKit

/// The band above the keys: up to three suggestions, the typed word on the left.
final class SuggestionBarView: UIView {
    var onChoose: ((Suggestion) -> Void)?

    private var suggestions: [Suggestion] = []
    private let labels = (0..<SuggestionBar.slotCount).map { _ in UILabel() }
    private let dividers = (0..<SuggestionBar.slotCount - 1).map { _ in CALayer() }

    private static let dividerHeight: CGFloat = 24

    override init(frame: CGRect) {
        super.init(frame: frame)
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

    func apply(_ palette: KeyboardPalette) {
        labels.forEach { $0.textColor = UIColor(rgb: palette.suggestionText) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dividers.forEach { $0.backgroundColor = UIColor(rgb: palette.suggestionDivider).cgColor }
        CATransaction.commit()
    }

    func show(_ newSuggestions: [Suggestion]) {
        suggestions = newSuggestions
        for (index, label) in labels.enumerated() {
            guard index < suggestions.count else {
                label.text = nil
                continue
            }
            let suggestion = suggestions[index]
            label.text = suggestion.showsQuotes ? "«\(suggestion.text)»" : suggestion.text
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, divider) in dividers.enumerated() {
            divider.isHidden = index + 1 >= suggestions.count
        }
        CATransaction.commit()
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
