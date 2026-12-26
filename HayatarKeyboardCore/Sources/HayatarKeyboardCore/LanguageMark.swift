/// The letter iOS draws in the space bar's lower right corner for the keyboard's language.
public struct LanguageMark: Hashable, Sendable {
    public let text: String
    /// The box the letter's ink fills; its lower right corner lies on whole pixels.
    public let drawn: KeyRectangle

    /// iOS Armenian's «Ա»: 13.5 pt regular system font, its tail below the baseline included.
    static let armenianLetter = "Ա"
    static let armenianInk = (width: 7.67, height: 10.0)

    init(onSpaceKey space: KeyRectangle, metrics: KeyMetrics, scale: Double) {
        let right = snappedToPixels(space.maxX - metrics.languageMarkRightInset, scale: scale)
        let bottom = snappedToPixels(space.maxY - metrics.languageMarkBottomInset, scale: scale)
        text = Self.armenianLetter
        drawn = KeyRectangle(
            x: right - Self.armenianInk.width, y: bottom - Self.armenianInk.height,
            width: Self.armenianInk.width, height: Self.armenianInk.height)
    }

    /// On the space bar while the keys show their labels; caret mode blanks it with them.
    init?(over keys: [PlacedKey], request: LayoutRequest) {
        guard request.state.surface != .caretTrackpad, let space = keys.first(where: { $0.role == .space }) else { return nil }
        self.init(onSpaceKey: space.drawn, metrics: request.metrics, scale: request.scale)
    }
}
