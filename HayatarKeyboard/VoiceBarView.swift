import HayatarKeyboardCore
import SharedDefaults
import UIKit

/// The microphone key at the end of the band above the keys and, while the keyboard listens, what it hears in the
/// suggestions' place.
final class VoiceBarView: UIView {
    static let keyWidth: CGFloat = 44
    var onToggle: (() -> Void)?

    private let key = UIImageView()
    private let status = UILabel()
    private let levelTrack = CALayer()
    private let level = CALayer()
    private var state = VoiceCaptureState.idle
    private var palette = KeyboardPalette(theme: .standard, appearance: .light)

    private static let glyph = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
    private static let levelHeight: CGFloat = 3
    private var contentHeight: CGFloat { min(bounds.height, CGFloat(SuggestionBarHeight.compact.points)) }
    var keyFrame: CGRect { CGRect(x: bounds.width - Self.keyWidth, y: 0, width: Self.keyWidth, height: contentHeight) }

    override init(frame: CGRect) {
        super.init(frame: frame)
        key.contentMode = .center
        status.font = .systemFont(ofSize: 15)
        status.adjustsFontSizeToFitWidth = true
        status.minimumScaleFactor = 0.6
        status.numberOfLines = 2
        levelTrack.cornerRadius = Self.levelHeight / 2
        level.cornerRadius = Self.levelHeight / 2
        layer.addSublayer(levelTrack)
        layer.addSublayer(level)
        addSubview(status)
        addSubview(key)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        show(.idle)
    }

    required init?(coder: NSCoder) { fatalError("built in code") }

    func apply(_ newPalette: KeyboardPalette) {
        palette = newPalette
        key.tintColor = UIColor(palette.suggestionText)
        status.textColor = UIColor(palette.suggestionText)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        levelTrack.backgroundColor = UIColor(palette.suggestionDivider).cgColor
        level.backgroundColor = UIColor(palette.suggestionText).cgColor
        CATransaction.commit()
    }

    func show(_ newState: VoiceCaptureState) {
        state = newState
        var heardLevel: Float?
        switch state {
        case .idle: status.text = nil
        case .starting: status.text = "Միացնում եմ խոսափողը…"
        case .listening(let level, let unfinished):
            status.text = unfinished.isEmpty ? "Լսում եմ…" : unfinished
            heardLevel = level
        case .failed(let reason): status.text = reason
        }
        key.image = UIImage(systemName: state == .idle ? "mic" : "mic.fill", withConfiguration: Self.glyph)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        levelTrack.isHidden = heardLevel == nil
        level.isHidden = heardLevel == nil
        level.frame = levelTrack.frame.divided(atDistance: levelTrack.frame.width * CGFloat(min(1, heardLevel ?? 0)), from: .minXEdge).slice
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        key.frame = keyFrame
        let text = CGRect(x: 0, y: 0, width: keyFrame.minX, height: contentHeight).insetBy(dx: 12, dy: 0)
        status.frame = text
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        levelTrack.frame = CGRect(x: text.minX, y: contentHeight - Self.levelHeight - 2, width: text.width, height: Self.levelHeight)
        CATransaction.commit()
        show(state)
    }

    /// Idle, only the key takes touches: the suggestions under the rest stay tappable.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        state == .idle ? keyFrame.contains(point) : bounds.contains(point)
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        guard keyFrame.contains(recognizer.location(in: self)) else { return }
        onToggle?()
    }
}
