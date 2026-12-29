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
    public var glyphSizes: GlyphSizes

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
        languageMarkRightInset: 6.33, languageMarkBottomInset: 5.33, glyphSizes: .ofStandardKeys(height: 43))

    public static let phoneLandscape = KeyMetrics(
        suggestionBandHeight: 49, rowHeight: 40, keyTopInset: 1, keyHeight: 32,
        rowSideInset: 3.5, keySideInset: 3, cornerRadius: 8.1, flankShareOfRow: 0.13, returnKeyTenths: 2,
        languageMarkRightInset: 5.67, languageMarkBottomInset: 5.67, glyphSizes: .ofStandardKeys(height: 32))

    /// Rows, keys and gaps as iOS Armenian's, which cuts the height iOS gives four rows of English into five: a row
    /// holds a key and the 6 pt between rows upright, 5 pt on its side, where keys are also 5 pt apart across.
    public static func phoneCompact(on screen: DeviceScreen) -> KeyMetrics {
        let phone = PhoneClass(screen)
        guard screen.isLandscape else { return phoneCompactUpright(rowsHeight: phone.iosKeyRowsHeightUpright) }
        let rowHeight = phone.iosKeyRowsHeightOnItsSide / 5
        var metrics = phoneLandscape.withRows(height: rowHeight, keyHeight: rowHeight - 5)
        metrics.rowSideInset = 3
        metrics.keySideInset = 2.5
        metrics.glyphSizes = .iosArmenianOnItsSide
        return metrics
    }

    fileprivate static func phoneCompactUpright(rowsHeight: Double) -> KeyMetrics {
        var metrics = phonePortrait.withRows(height: rowsHeight / 5, keyHeight: rowsHeight / 5 - 6)
        metrics.glyphSizes = .iosArmenianUpright
        return metrics
    }

    /// The room to keep clear on each side of a phone's compact keyboard `keyboardWidth` wide for its rows to start
    /// where iOS Armenian's do. On its side iOS centres a keyboard a little wider than its own rows (694 pt against
    /// 693 on an iPhone 17e), so the room is below zero there.
    static func phoneCompactSideInset(on screen: DeviceScreen, keyboardWidth: Double) -> Double {
        guard screen.isLandscape else { return 0 }
        return PhoneClass(screen).iosRowMarginOnItsSide - (screen.width - keyboardWidth) / 2 - phoneCompact(on: screen).rowSideInset
    }

    /// Rows, keys and gaps as iOS Armenian's across an iPad, by the keyboard's width: that of the nearest width measured
    /// on iOS 27.2. A row holds a key and the 9 pt between rows upright, 11 or 12 pt on its side.
    public static func padCompact(width: Double) -> KeyMetrics {
        let nearest = measuredPadSpacings.min { abs($0.width - width) < abs($1.width - width) }!
        var metrics = phonePortrait.withRows(height: nearest.rowHeight, keyHeight: nearest.keyHeight)
        metrics.rowSideInset = nearest.rowSideInset
        metrics.keySideInset = nearest.keySideInset
        metrics.keyTopInset = nearest.keyTopInset
        metrics.glyphSizes = nearest.glyphSizes
        return metrics
    }

    private struct PadSpacing {
        let width: Double
        let rowSideInset: Double
        let keySideInset: Double
        let rowHeight: Double
        let keyHeight: Double
        let keyTopInset: Double
        let glyphSizes: GlyphSizes
    }

    /// iPad mini, iPad and iPad Air 11-inch, iPad Pro 11-inch: upright, then on their side.
    private static let measuredPadSpacings = [
        PadSpacing(width: 756, rowSideInset: 0, keySideInset: 6, rowHeight: 51.625, keyHeight: 42.625, keyTopInset: 4.425, glyphSizes: .iosArmenianUpright),
        PadSpacing(width: 820, rowSideInset: 4, keySideInset: 5, rowHeight: 51, keyHeight: 42, keyTopInset: 4.55, glyphSizes: .iosArmenianUpright),
        PadSpacing(width: 834, rowSideInset: 4, keySideInset: 5, rowHeight: 51.625, keyHeight: 42.625, keyTopInset: 4.425, glyphSizes: .iosArmenianUpright),
        PadSpacing(width: 1158, rowSideInset: 0, keySideInset: 7, rowHeight: 68.625, keyHeight: 57.625, keyTopInset: 5.425, glyphSizes: .iosArmenianOnAPadOnItsSide),
        PadSpacing(width: 1180, rowSideInset: 8, keySideInset: 7, rowHeight: 67.375, keyHeight: 55.375, keyTopInset: 6.05, glyphSizes: .iosArmenianOnAPadOnItsSide),
        PadSpacing(width: 1210, rowSideInset: 8, keySideInset: 7, rowHeight: 68.625, keyHeight: 56.625, keyTopInset: 5.925, glyphSizes: .iosArmenianOnAPadOnItsSide),
    ]

    public static func phone(on screen: DeviceScreen, keySize: KeySize) -> KeyMetrics {
        switch keySize {
        case .standard: return screen.isLandscape ? phoneLandscape : phonePortrait
        case .compact: return phoneCompact(on: screen)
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

/// A device's screen in points, as it is held.
public struct DeviceScreen: Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var isLandscape: Bool { width > height }
    var shortSide: Double { min(width, height) }
    var longSide: Double { max(width, height) }
}

/// The phones iOS 27.2 gives different room for its keys, measured one per screen width.
enum PhoneClass {
    case withHomeButton
    case mini
    case wide
    case regular

    init(_ screen: DeviceScreen) {
        if screen.longSide == 667 {
            self = .withHomeButton
        } else if screen.shortSide == 375 && screen.longSide == 812 {
            self = .mini
        } else {
            self = screen.shortSide >= 414 ? .wide : .regular
        }
    }

    /// All of iOS's key rows together.
    var iosKeyRowsHeightUpright: Double {
        switch self {
        case .withHomeButton, .regular: return 216
        case .wide: return 224
        case .mini: return 225
        }
    }

    var iosKeyRowsHeightOnItsSide: Double {
        switch self {
        case .withHomeButton, .regular, .wide: return 160
        case .mini: return 167
        }
    }

    /// From the screen's edge to iOS Armenian's rows.
    var iosRowMarginOnItsSide: Double {
        switch self {
        case .withHomeButton: return 68.5
        case .wide: return 117.5
        case .regular, .mini: return 75.5
        }
    }
}

/// A keyboard's key sizes and the room to keep clear on each side of its rows.
public struct KeySpacing: Hashable, Sendable {
    public let metrics: KeyMetrics
    public let sideInset: Double

    /// Standard keys are the phone's on an iPad as well, and the keyboard an iPad floats is an upright phone's whichever
    /// way the iPad is held. `safeAreaSideInset` is the wider of the keyboard view's two side insets.
    public init(of form: KeyboardForm, keyboardWidth: Double, on screen: DeviceScreen, keySize: KeySize, safeAreaSideInset: Double) {
        switch (form, keySize) {
        case (.phone, .compact):
            metrics = .phoneCompact(on: screen)
            sideInset = KeyMetrics.phoneCompactSideInset(on: screen, keyboardWidth: keyboardWidth)
        case (.phone, .standard), (.pad, .standard):
            metrics = .phone(on: screen, keySize: .standard)
            sideInset = safeAreaSideInset
        case (.pad, .compact):
            metrics = .padCompact(width: keyboardWidth)
            sideInset = safeAreaSideInset
        case (.floating, .standard):
            metrics = .phonePortrait
            sideInset = safeAreaSideInset
        case (.floating, .compact):
            metrics = .phoneCompactUpright(rowsHeight: PhoneClass.regular.iosKeyRowsHeightUpright)
            sideInset = safeAreaSideInset
        }
    }
}

/// Point sizes of what a key shows: the letter it types, a symbol (shift, delete, return), and a page's name («123»).
public struct GlyphSizes: Hashable, Sendable {
    public var letter: Double
    public var symbol: Double
    public var label: Double

    /// iOS English's on a key 43 pt tall, smaller with the key down to 0.82 of them.
    public static func ofStandardKeys(height: Double) -> GlyphSizes {
        let share = max(height / 43, 0.82)
        return GlyphSizes(letter: 23 * share, symbol: 18 * share, label: 16 * share)
    }

    /// Measured on iOS Armenian 27.2, the same on every phone: a capital 16 pt tall and shift 20 pt wide upright,
    /// 12 pt and 19 pt on its side.
    static let iosArmenianUpright = GlyphSizes(letter: 21.7, symbol: 19, label: 17.3)
    static let iosArmenianOnItsSide = GlyphSizes(letter: 16, symbol: 17.7, label: 15)
    /// Across an iPad on its side a capital is 19.5 pt tall and shift 22.5 pt wide; upright an iPad has the phone's sizes.
    static let iosArmenianOnAPadOnItsSide = GlyphSizes(letter: 26.5, symbol: 21.4, label: 21)

    public func scaled(by factor: Double) -> GlyphSizes {
        GlyphSizes(letter: letter * factor, symbol: symbol * factor, label: label * factor)
    }
}
