/// Sizes in points, measured on the iOS 27 keyboards (reference/keyboard in the repository).
public struct KeyMetrics: Hashable, Sendable {
    public var suggestionBandHeight: Double
    public var rowHeight: Double
    public var keyTopInset: Double
    public var keyHeight: Double
    public var rowSideInset: Double
    public var keySideInset: Double
    public var cornerRadius: Double
    /// Width of shift and delete as a share of the row, when the letters leave that much room.
    public var flankShareOfRow: Double
    /// Width of the return key in tenths of the row.
    public var returnKeyTenths: Double

    /// With a band of another height above the keys.
    public func withBand(height: Double) -> KeyMetrics {
        var metrics = self
        metrics.suggestionBandHeight = height
        return metrics
    }

    /// With the thin band iOS keeps above the keys when it has no suggestions to show.
    public var withoutSuggestions: KeyMetrics {
        var metrics = self
        metrics.suggestionBandHeight = 24
        return metrics
    }

    public static let phonePortrait = KeyMetrics(
        suggestionBandHeight: 51, rowHeight: 54, keyTopInset: 1, keyHeight: 43,
        rowSideInset: 3.5, keySideInset: 3, cornerRadius: 8.12, flankShareOfRow: 0.13, returnKeyTenths: 2.5)

    public static let phoneLandscape = KeyMetrics(
        suggestionBandHeight: 49, rowHeight: 40, keyTopInset: 1, keyHeight: 32,
        rowSideInset: 3.5, keySideInset: 3, cornerRadius: 8.1, flankShareOfRow: 0.13, returnKeyTenths: 2)
}
