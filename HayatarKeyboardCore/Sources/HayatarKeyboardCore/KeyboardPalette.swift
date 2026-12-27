public enum KeyboardTheme: CaseIterable, Hashable, Sendable {
    /// iOS's own colours, light or dark as the system and the field ask.
    case standard
    case brown
    case darkRed
    case teal
    case pink
    case carrot
}

public enum KeyboardAppearance: CaseIterable, Hashable, Sendable {
    case light
    /// Also a field that asks for a dark keyboard while the system is light: iOS draws its dark backdrop lighter there.
    case dark
}

/// 0xRRGGBB painted at `alpha`; below 1 the blurred backdrop iOS draws behind every keyboard shows through.
public struct KeyboardColour: Hashable, Sendable, ExpressibleByIntegerLiteral {
    public var rgb: UInt32
    public var alpha: Double

    public init(_ rgb: UInt32, alpha: Double = 1) {
        self.rgb = rgb
        self.alpha = alpha
    }

    public init(integerLiteral rgb: UInt32) {
        self.init(rgb)
    }
}

public struct KeyboardPalette: Hashable, Sendable {
    public var keyFace: KeyboardColour
    public var glyph: KeyboardColour
    public var accentFace: KeyboardColour
    public var accentGlyph: KeyboardColour
    public var pressedFace: KeyboardColour
    public var disabledAccentFace: KeyboardColour
    /// Every key's face while the keys are blank for moving the caret.
    public var trackpadKeyFace: KeyboardColour
    /// The letter for the keyboard's language in the space bar's corner, over the key's face.
    public var languageMark: KeyboardColour
    public var suggestionText: KeyboardColour
    public var suggestionDivider: KeyboardColour
    /// Behind the likeliest word of a slide in progress, and that word's text.
    public var swipeHighlight: KeyboardColour
    public var swipeLikeliestText: KeyboardColour
    /// The line behind a sliding finger. Not measured on iOS: a grey that shows on the keys and between them.
    public var swipeTrail: KeyboardColour
    /// The enlarged letter over a pressed key and the menu of a held one: opaque, since they cover keys.
    public var popupFace: KeyboardColour
    public var popupShadow: KeyboardColour
    /// The emoji panel lies on the backdrop iOS draws, as the suggestions do: these are iOS's own for every theme.
    public var emojiSearchField: KeyboardColour
    public var emojiSearchText: KeyboardColour
    public var emojiSearchPlaceholder: KeyboardColour
    public var emojiNothingFound: KeyboardColour
    public var emojiSectionTitle: KeyboardColour
    public var emojiSectionIcon: KeyboardColour
    public var emojiShownSectionIcon: KeyboardColour
    public var emojiShownSectionDisk: KeyboardColour
    /// The letters key and the delete key of the panel's bar, which have no face.
    public var emojiBarKey: KeyboardColour

    /// A hint is drawn in its key's glyph colour at this opacity.
    public static let hintOpacity = 0.55
}

/// The four tones a theme paints its keys in. Everything off the keys stays iOS's: the backdrop behind the
/// keyboard and the strip above it are drawn by iOS and cannot be painted, so what lies on them keeps the
/// standard colours that read on them.
struct KeyTones {
    var deep: KeyboardColour
    var face: KeyboardColour
    var held: KeyboardColour
    var light: KeyboardColour
}

extension KeyboardTheme {
    var keyTones: KeyTones? {
        switch self {
        case .standard: return nil
        case .brown: return KeyTones(deep: 0x2E1F16, face: 0x5A3D2B, held: 0x8A664E, light: 0xFBF3EA)
        case .darkRed: return KeyTones(deep: 0x2A0A0F, face: 0x621923, held: 0x98404B, light: 0xFDEEEF)
        case .teal: return KeyTones(deep: 0x042F2E, face: 0x0B514B, held: 0x147E74, light: 0xEEFDF9)
        case .pink: return KeyTones(deep: 0x3D0A26, face: 0x7F1552, held: 0xBA3A82, light: 0xFFF0F7)
        case .carrot: return KeyTones(deep: 0x3A1503, face: 0x7A3306, held: 0xB5540F, light: 0xFFF3E8)
        }
    }
}

extension KeyboardPalette {
    public init(theme: KeyboardTheme, appearance: KeyboardAppearance) {
        switch appearance {
        case .light: self = .light
        case .dark: self = .dark
        }
        guard let tones = theme.keyTones else { return }
        keyFace = tones.face
        trackpadKeyFace = tones.face
        pressedFace = tones.held
        // Lighter than the keys, so the popup stands off them and off iOS's dark backdrop.
        popupFace = tones.held
        disabledAccentFace = tones.held
        // A theme's pale letters on dark keys match iOS's dark keyboard, whose mark is its letters' colour, translucent.
        languageMark = KeyboardColour(tones.light.rgb, alpha: KeyboardPalette.dark.languageMark.alpha)
        glyph = tones.light
        accentFace = tones.light
        accentGlyph = tones.deep
    }

    // Measured on the iOS 27 keyboards; a translucent colour is iOS's own surface fitted over plain and coloured apps.
    static let light = KeyboardPalette(
        keyFace: KeyboardColour(0xFFFFFF, alpha: 0.86), glyph: 0x000000, accentFace: 0x007AFF,
        accentGlyph: 0xFFFFFF, pressedFace: KeyboardColour(0x000000, alpha: 0.125), disabledAccentFace: 0xC0C1C5,
        trackpadKeyFace: KeyboardColour(0xFFFFFF, alpha: 0.445), languageMark: KeyboardColour(0x000000, alpha: 0.2),
        suggestionText: KeyboardColour(0x000000, alpha: 0.675),
        suggestionDivider: KeyboardColour(0x000000, alpha: 0.065), swipeHighlight: 0xEBEDF0, swipeLikeliestText: 0x2C2E31,
        swipeTrail: 0x8E8E93, popupFace: 0xFFFFFF, popupShadow: 0x000000,
        emojiSearchField: KeyboardColour(0xFCFDFF, alpha: 0.5), emojiSearchText: 0x000000, emojiSearchPlaceholder: 0x898A8F,
        emojiNothingFound: 0x848D99, emojiSectionTitle: 0xA5A6A9, emojiSectionIcon: 0x717174, emojiShownSectionIcon: 0x000000,
        emojiShownSectionDisk: 0xBDBFCA, emojiBarKey: 0x2B2B2C)

    static let dark = KeyboardPalette(
        keyFace: KeyboardColour(0xFFFFFF, alpha: 0.16), glyph: 0xFFFFFF, accentFace: 0x007AFF,
        accentGlyph: 0xFFFFFF, pressedFace: KeyboardColour(0xFFFFFF, alpha: 0.44), disabledAccentFace: 0x797979,
        trackpadKeyFace: KeyboardColour(0xFFFFFF, alpha: 0.095), languageMark: KeyboardColour(0xFFFFFF, alpha: 0.3),
        suggestionText: KeyboardColour(0xFFFFFF, alpha: 0.585),
        suggestionDivider: KeyboardColour(0x525258, alpha: 0.33), swipeHighlight: 0x737373, swipeLikeliestText: 0xFFFFFF,
        swipeTrail: 0xD1D1D6, popupFace: 0x444444, popupShadow: 0x000000,
        emojiSearchField: KeyboardColour(0xFFFFFF, alpha: 0.112), emojiSearchText: 0xFFFFFF, emojiSearchPlaceholder: 0x959595,
        emojiNothingFound: 0x9A9AA0, emojiSectionTitle: 0xA5A6A9, emojiSectionIcon: 0x606060, emojiShownSectionIcon: 0x9A9A9A,
        emojiShownSectionDisk: 0x333333, emojiBarKey: 0xC1C1C1)
}
