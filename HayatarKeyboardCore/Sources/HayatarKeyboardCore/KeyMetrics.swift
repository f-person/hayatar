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
    /// From the space bar's right and bottom edges to the ink of the language mark in its corner.
    public var languageMarkRightInset: Double
    public var languageMarkBottomInset: Double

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
        rowSideInset: 3.5, keySideInset: 3, cornerRadius: 8.12, flankShareOfRow: 0.13, returnKeyTenths: 2.5,
        languageMarkRightInset: 6.33, languageMarkBottomInset: 5.33)

    public static let phoneLandscape = KeyMetrics(
        suggestionBandHeight: 49, rowHeight: 40, keyTopInset: 1, keyHeight: 32,
        rowSideInset: 3.5, keySideInset: 3, cornerRadius: 8.1, flankShareOfRow: 0.13, returnKeyTenths: 2,
        languageMarkRightInset: 5.67, languageMarkBottomInset: 5.67)

    /// Rows and keys as tall as iOS Armenian's, which fits five rows of eleven keys where iOS English has four of ten.
    public static let phonePortraitCompact = phonePortrait.withRows(height: 43.2, keyHeight: 37)
    public static let phoneLandscapeCompact = phoneLandscape.withRows(height: 32, keyHeight: 27)

    public static func phone(isLandscape: Bool, keySize: KeySize) -> KeyMetrics {
        switch keySize {
        case .standard: return isLandscape ? phoneLandscape : phonePortrait
        case .compact: return isLandscape ? phoneLandscapeCompact : phonePortraitCompact
        }
    }

    private func withRows(height: Double, keyHeight: Double) -> KeyMetrics {
        var metrics = self
        metrics.rowHeight = height
        metrics.keyHeight = keyHeight
        return metrics
    }
}

public enum KeySize: CaseIterable, Sendable {
    /// As tall as iOS English's keys.
    case standard
    /// As tall as iOS Armenian's keys.
    case compact
}
