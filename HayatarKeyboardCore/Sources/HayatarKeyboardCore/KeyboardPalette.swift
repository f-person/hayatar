/// Colours as 0xRRGGBB, measured on the iOS 27 keyboards.
public struct KeyboardPalette: Hashable, Sendable {
    public var background: UInt32
    public var keyFace: UInt32
    public var glyph: UInt32
    public var accentFace: UInt32
    public var accentGlyph: UInt32
    public var pressedFace: UInt32
    public var disabledAccentFace: UInt32
    /// Every key's face while the keys are blank for moving the caret.
    public var trackpadKeyFace: UInt32
    public var suggestionText: UInt32
    public var suggestionDivider: UInt32

    public static let light = KeyboardPalette(
        background: 0xE2E3E8, keyFace: 0xFFFFFF, glyph: 0x000000, accentFace: 0x007AFF, accentGlyph: 0xFFFFFF,
        pressedFace: 0xC5C5C9, disabledAccentFace: 0xC0C1C5, trackpadKeyFace: 0xF2F2F7,
        suggestionText: 0x4A4A4C, suggestionDivider: 0xD3D4D9)

    public static let dark = KeyboardPalette(
        background: 0x202020, keyFace: 0x444444, glyph: 0xFFFFFF, accentFace: 0x007AFF, accentGlyph: 0xFFFFFF,
        pressedFace: 0x6B6B6B, disabledAccentFace: 0x3A3A3C, trackpadKeyFace: 0x363636,
        suggestionText: 0xA2A2A2, suggestionDivider: 0x313133)

    /// A field that asks for a dark keyboard while the system is light.
    public static let darkOverLight = KeyboardPalette(
        background: 0x373737, keyFace: 0x575757, glyph: 0xFFFFFF, accentFace: 0x007AFF, accentGlyph: 0xFFFFFF,
        pressedFace: 0x7A7A7A, disabledAccentFace: 0x4A4A4C, trackpadKeyFace: 0x4A4A4A,
        suggestionText: 0xC0C0C0, suggestionDivider: 0x4A4A4A)
}
