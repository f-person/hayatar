public enum KeyboardTheme: CaseIterable, Hashable, Sendable {
    /// iOS's own colours, light or dark as the system and the field ask.
    case standard
    case brown
    case darkRed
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
    public var background: KeyboardColour
    public var keyFace: KeyboardColour
    public var glyph: KeyboardColour
    public var accentFace: KeyboardColour
    public var accentGlyph: KeyboardColour
    public var pressedFace: KeyboardColour
    public var disabledAccentFace: KeyboardColour
    /// Every key's face while the keys are blank for moving the caret.
    public var trackpadKeyFace: KeyboardColour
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

    /// A hint is drawn in its key's glyph colour at this opacity.
    public static let hintOpacity = 0.55
}

extension KeyboardPalette {
    public init(theme: KeyboardTheme, appearance: KeyboardAppearance) {
        switch (theme, appearance) {
        case (.standard, .light): self = .light
        case (.standard, .dark): self = .dark
        case (.brown, _): self = .brown
        case (.darkRed, _): self = .darkRed
        }
    }

    /// The backdrop iOS draws behind every keyboard is the standard theme's background.
    static let clear = KeyboardColour(0xFFFFFF, alpha: 0)

    // Measured on the iOS 27 keyboards; a translucent colour is iOS's own surface fitted over plain and coloured apps.
    static let light = KeyboardPalette(
        background: clear, keyFace: KeyboardColour(0xFFFFFF, alpha: 0.86), glyph: 0x000000, accentFace: 0x007AFF,
        accentGlyph: 0xFFFFFF, pressedFace: KeyboardColour(0x000000, alpha: 0.125), disabledAccentFace: 0xC0C1C5,
        trackpadKeyFace: KeyboardColour(0xFFFFFF, alpha: 0.445), suggestionText: KeyboardColour(0x000000, alpha: 0.675),
        suggestionDivider: KeyboardColour(0x000000, alpha: 0.065), swipeHighlight: 0xEBEDF0, swipeLikeliestText: 0x2C2E31,
        swipeTrail: 0x8E8E93, popupFace: 0xFFFFFF, popupShadow: 0x000000)

    static let dark = KeyboardPalette(
        background: clear, keyFace: KeyboardColour(0xFFFFFF, alpha: 0.16), glyph: 0xFFFFFF, accentFace: 0x007AFF,
        accentGlyph: 0xFFFFFF, pressedFace: KeyboardColour(0xFFFFFF, alpha: 0.44), disabledAccentFace: 0x797979,
        trackpadKeyFace: KeyboardColour(0xFFFFFF, alpha: 0.095), suggestionText: KeyboardColour(0xFFFFFF, alpha: 0.585),
        suggestionDivider: KeyboardColour(0x525258, alpha: 0.33), swipeHighlight: 0x737373, swipeLikeliestText: 0xFFFFFF,
        swipeTrail: 0xD1D1D6, popupFace: 0x444444, popupShadow: 0x000000)

    static let brown = KeyboardPalette(
        background: 0x2E1F16, keyFace: 0x5A3D2B, glyph: 0xFBF3EA, accentFace: 0xFBF3EA, accentGlyph: 0x2E1F16,
        pressedFace: 0x8A664E, disabledAccentFace: 0x8A664E, trackpadKeyFace: 0x5A3D2B, suggestionText: 0xFBF3EA,
        suggestionDivider: 0x5A3D2B, swipeHighlight: 0x5A3D2B, swipeLikeliestText: 0xFBF3EA, swipeTrail: 0xFBF3EA,
        popupFace: 0x5A3D2B, popupShadow: 0x2E1F16)

    static let darkRed = KeyboardPalette(
        background: 0x2A0A0F, keyFace: 0x621923, glyph: 0xFDEEEF, accentFace: 0xFDEEEF, accentGlyph: 0x2A0A0F,
        pressedFace: 0x98404B, disabledAccentFace: 0x98404B, trackpadKeyFace: 0x621923, suggestionText: 0xFDEEEF,
        suggestionDivider: 0x621923, swipeHighlight: 0x621923, swipeLikeliestText: 0xFDEEEF, swipeTrail: 0xFDEEEF,
        popupFace: 0x621923, popupShadow: 0x2A0A0F)
}
