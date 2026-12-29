import Foundation
import HayatarKeyboardCore
import XCTest

final class KeyboardThemeTests: XCTestCase {
    private let addedThemes = KeyboardTheme.allCases.filter { $0 != .standard }

    private func palettes(of theme: KeyboardTheme) -> [KeyboardPalette] {
        KeyboardAppearance.allCases.map { KeyboardPalette(theme: theme, appearance: $0) }
    }

    private static let keyRoles: [String] = [
        "keyFace", "glyph", "accentFace", "accentGlyph", "pressedFace", "disabledAccentFace", "trackpadKeyFace", "popupFace",
        "languageMark", "selectedFace", "selectedGlyph", "plainReturnFace", "plainReturnGlyph",
    ]

    /// Letters, the return key, the slide's likeliest word and what covers the keys stay opaque, as iOS's are.
    func testTheStandardThemeIsOpaqueWhereItCarriesText() {
        let opaqueRoles: [KeyPath<KeyboardPalette, KeyboardColour>] = [
            \.glyph, \.accentFace, \.accentGlyph, \.selectedFace, \.selectedGlyph, \.swipeHighlight, \.swipeLikeliestText, \.popupFace, \.popupShadow,
        ]
        for palette in palettes(of: .standard) {
            for role in opaqueRoles {
                XCTAssertEqual(palette[keyPath: role].alpha, 1, "\(role)")
            }
        }
        XCTAssertEqual(KeyboardPalette.hintOpacity, 0.55)
    }

    /// iOS draws the backdrop and the strip above the keyboard, which an extension cannot paint: what lies on them
    /// (suggestions, dividers, the slide highlight, the trail) keeps the standard colours that read there.
    func testAddedThemesColourOnlyTheKeys() {
        for theme in addedThemes {
            for appearance in KeyboardAppearance.allCases {
                let themed = colourRoles(of: KeyboardPalette(theme: theme, appearance: appearance))
                let standard = colourRoles(of: KeyboardPalette(theme: .standard, appearance: appearance))
                for (role, colour) in standard where !Self.keyRoles.contains(role) {
                    XCTAssertEqual(themed[role], colour, "\(theme) \(appearance) \(role)")
                }
                for role in Self.keyRoles {
                    XCTAssertNotEqual(themed[role], standard[role], "\(theme) \(appearance) \(role)")
                }
            }
        }
    }

    /// Opaque but for the language mark: the letters' tone at the opacity of iOS's dark mark, over the opaque face.
    func testAddedThemesPaintTheirKeysWithTheirTonesTheSameInLightAndDark() {
        let darkMarkOpacity = KeyboardPalette(theme: .standard, appearance: .dark).languageMark.alpha
        XCTAssertEqual(Set(Self.fourTones.keys).union(Self.paintedTones.keys), Set(addedThemes))
        for theme in addedThemes {
            let expected = Self.fourTones[theme].map(Self.keyColours(ofFourTones:)) ?? Self.paintedTones[theme]!
            for appearance in KeyboardAppearance.allCases {
                var keyColours = colourRoles(of: KeyboardPalette(theme: theme, appearance: appearance)).filter { Self.keyRoles.contains($0.key) }
                XCTAssertEqual(keyColours.removeValue(forKey: "languageMark"), KeyboardColour(expected["glyph"]!, alpha: darkMarkOpacity), "\(theme) \(appearance)")
                XCTAssertEqual(keyColours, expected.mapValues { KeyboardColour($0) }, "\(theme) \(appearance)")
            }
        }
    }

    /// Deep, key face, held, light.
    private static let fourTones: [KeyboardTheme: [UInt32]] = [
        .brown: [0x2E1F16, 0x5A3D2B, 0x8A664E, 0xFBF3EA], .darkRed: [0x2A0A0F, 0x621923, 0x98404B, 0xFDEEEF],
        .teal: [0x042F2E, 0x0B514B, 0x147E74, 0xEEFDF9], .pink: [0x3D0A26, 0x7F1552, 0xBA3A82, 0xFFF0F7],
        .carrot: [0x3A1503, 0x7A3306, 0xB5540F, 0xFFF3E8],
    ]

    private static func keyColours(ofFourTones tones: [UInt32]) -> [String: UInt32] {
        let (deep, face, held, light) = (tones[0], tones[1], tones[2], tones[3])
        return [
            "keyFace": face, "trackpadKeyFace": face, "pressedFace": held, "disabledAccentFace": held, "popupFace": held,
            "glyph": light, "accentFace": light, "selectedFace": light, "accentGlyph": deep, "selectedGlyph": deep,
            "plainReturnFace": face, "plainReturnGlyph": light,
        ]
    }

    /// From Saryan's 1919 watercolour.
    private static let paintedTones: [KeyboardTheme: [String: UInt32]] = [
        .red: [
            "keyFace": 0x7A2429, "trackpadKeyFace": 0x7A2429, "selectedGlyph": 0x7A2429, "pressedFace": 0x361012, "glyph": 0xFFF7F8,
            "selectedFace": 0xFFF7F8, "accentFace": 0x95464A, "accentGlyph": 0xFFF7F8, "disabledAccentFace": 0x361012, "popupFace": 0x95464A,
            "plainReturnFace": 0x95464A, "plainReturnGlyph": 0xFFF7F8,
        ],
        .orange: [
            "keyFace": 0x974813, "trackpadKeyFace": 0x974813, "selectedGlyph": 0x974813, "pressedFace": 0x612E0C, "glyph": 0xFFFAF7,
            "selectedFace": 0xFFFAF7, "accentFace": 0xE68C15, "accentGlyph": 0x170D00, "disabledAccentFace": 0xBE6A14, "popupFace": 0x974813,
            "plainReturnFace": 0xE68C15, "plainReturnGlyph": 0x170D00,
        ],
        .yellow: [
            "keyFace": 0xC9A92A, "trackpadKeyFace": 0xC9A92A, "selectedGlyph": 0xC9A92A, "pressedFace": 0xECDFAA, "glyph": 0x171303,
            "selectedFace": 0x171303, "accentFace": 0xE8D240, "accentGlyph": 0x171505, "disabledAccentFace": 0xECDFAA, "popupFace": 0xC9A92A,
            "plainReturnFace": 0xE8D240, "plainReturnGlyph": 0x171505,
        ],
        .green: [
            "keyFace": 0x346D52, "trackpadKeyFace": 0x346D52, "selectedGlyph": 0x346D52, "pressedFace": 0x224736, "glyph": 0xF7FFFB,
            "selectedFace": 0xF7FFFB, "accentFace": 0x6DC081, "accentGlyph": 0x0C170F, "disabledAccentFace": 0x50966A, "popupFace": 0x346D52,
            "plainReturnFace": 0x6DC081, "plainReturnGlyph": 0x0C170F,
        ],
        .blue: [
            "keyFace": 0x44519C, "trackpadKeyFace": 0x44519C, "selectedGlyph": 0x44519C, "pressedFace": 0x29315F, "glyph": 0xF7F8FF,
            "selectedFace": 0xF7F8FF, "accentFace": 0x8F9CD3, "accentGlyph": 0x0F1017, "disabledAccentFace": 0x6A76B8, "popupFace": 0x44519C,
            "plainReturnFace": 0x8F9CD3, "plainReturnGlyph": 0x0F1017,
        ],
        .violet: [
            "keyFace": 0x735774, "trackpadKeyFace": 0x735774, "selectedGlyph": 0x735774, "pressedFace": 0x4A384B, "glyph": 0xFFF7FF,
            "selectedFace": 0xFFF7FF, "accentFace": 0xBB9EB1, "accentGlyph": 0x171316, "disabledAccentFace": 0x977A92, "popupFace": 0x735774,
            "plainReturnFace": 0xBB9EB1, "plainReturnGlyph": 0x171316,
        ],
    ]

    func testPaintedThemesHaveABrighterReturnKeyThanTheirKeysInEveryField() {
        for theme in Self.paintedTones.keys {
            let palette = KeyboardPalette(theme: theme, appearance: .light)
            XCTAssertGreaterThan(luminance(palette.accentFace.rgb), luminance(palette.keyFace.rgb), "\(theme)")
            XCTAssertEqual(palette.plainReturnFace, palette.accentFace, "\(theme)")
            XCTAssertEqual(palette.plainReturnGlyph, palette.accentGlyph, "\(theme)")
        }
    }

    func testADisabledReturnKeysSymbolShowsAsMuchAsTheStandardOnes() {
        XCTAssertEqual(KeyboardPalette.disabledGlyphOpacity, 0.5)
        func symbolContrast(_ palette: KeyboardPalette) -> Double {
            XCTAssertEqual(palette.disabledAccentFace.alpha, 1)
            let key = palette.disabledAccentFace.rgb
            return contrast(palette.accentGlyph.fading(to: KeyboardPalette.disabledGlyphOpacity).composited(over: key), key)
        }
        let standardLeast = KeyboardAppearance.allCases.map { symbolContrast(KeyboardPalette(theme: .standard, appearance: $0)) }.min()!
        for theme in addedThemes {
            let shown = symbolContrast(KeyboardPalette(theme: theme, appearance: .light))
            print("THEME \(theme) disabled return key symbol: \(twoDecimals(shown)), standard least \(twoDecimals(standardLeast))")
            XCTAssertGreaterThanOrEqual(shown, standardLeast, "\(theme)")
        }
    }

    func testThePlainBackdropsAreThoseMeasuredOverAWhiteAppInLightAndABlackOneInDark() throws {
        let measured = try Reference.surfacesOverBackdrops()
        for (appearance, appColour) in [(KeyboardAppearance.light, UInt32(0xFFFFFF)), (.dark, 0x000000)] {
            let backdrops = Set(measured.filter { $0.appearance == appearance && $0.appColour == appColour }.map(\.background))
            XCTAssertEqual(backdrops, [appearance.plainBackdrop.rgb], "\(appearance)")
            XCTAssertEqual(appearance.plainBackdrop.alpha, 1)
        }
    }

    func testAddedThemesKeepToOneFamilyOfHues() {
        for theme in addedThemes {
            guard let family = hueFamily(of: theme) else { return XCTFail("\(theme) has no family of hues") }
            let keyColours = Set(colourRoles(of: KeyboardPalette(theme: theme, appearance: .light)).filter { Self.keyRoles.contains($0.key) }.values)
            for colour in keyColours {
                guard let hue = hueInDegrees(of: colour.rgb) else {
                    XCTFail("\(theme) \(hex(colour.rgb)) is a grey")
                    continue
                }
                XCTAssertTrue(family.contains(hue), "\(theme) \(hex(colour.rgb)) at \(twoDecimals(hue))° is outside \(family)")
            }
        }
    }

    /// Over the backdrop where iOS's own contrast is least, the standard theme's least over every measured backdrop is
    /// no lower, to the 3 % that the fits' 1 to 3/255 differences from iOS move these ratios.
    func testTheStandardThemeKeepsTheLeastContrastIOSHas() throws {
        let measured = try Reference.surfacesOverBackdrops()
        let marks = try Reference.measuredLanguageMarks(Reference.phone)
        for appearance in KeyboardAppearance.allCases {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            let ours = try leastTextContrasts(of: palette, over: Reference.measuredBackdrops(appearance))
            let samples = measured.filter { $0.appearance == appearance }
            func least(_ surface: Reference.MeasuredSurface, _ measure: (Reference.SurfaceOverBackdrop) -> Double) -> Double {
                samples.filter { $0.surface == surface }.map(measure).min()!
            }
            let iOS: [TextContrast: Double] = [
                .letterOnKey: least(.keyFace) { contrast(palette.glyph.rgb, $0.surfaceColour) },
                .symbolOnHeldFunctionKey: least(.pressedFace) { contrast(palette.glyph.rgb, $0.surfaceColour) },
                .suggestionOnBand: least(.suggestionText) { contrast($0.surfaceColour, $0.background) },
                .languageMarkOnSpaceBar: marks.filter { $0.appearance == appearance }.map { contrast($0.mark, $0.face) }.min()!,
            ]
            for (name, least) in iOS.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                print("CONTRAST standard \(appearance) \(name.rawValue): \(twoDecimals(ours[name]!)), iOS \(twoDecimals(least))")
                XCTAssertGreaterThanOrEqual(ours[name]!, least * 0.97, "\(appearance) \(name.rawValue)")
            }
        }
    }

    func testAddedThemesKeepTextReadable() throws {
        let standardLeast = try KeyboardAppearance.allCases.map { appearance in
            try leastTextContrasts(of: KeyboardPalette(theme: .standard, appearance: appearance), over: Reference.measuredBackdrops(appearance))
        }
        for (appearance, contrasts) in zip(KeyboardAppearance.allCases, standardLeast) {
            for contrast in contrasts.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                print("THEME standard \(appearance) least \(contrast.key.rawValue): \(twoDecimals(contrast.value))")
            }
        }
        func standardLeastOfBoth(_ name: TextContrast) -> Double { standardLeast.map { $0[name]! }.min()! }
        XCTAssertLessThan(standardLeastOfBoth(.hintOnKey), 4.5, "the added themes' hints may stay below 4.5 only while the default's do")
        let iOSLeastMarkContrast = try Reference.measuredLanguageMarks(Reference.phone).map { contrast($0.mark, $0.face) }.min()!
        print("THEME iOS least language mark on space bar: \(twoDecimals(iOSLeastMarkContrast))")
        func leastForAddedThemes(_ name: TextContrast) -> Double {
            switch name {
            case .hintOnKey: return 3
            case .languageMarkOnSpaceBar: return iOSLeastMarkContrast
            case .languageMarkOnHeldSpaceBar: return standardLeastOfBoth(.languageMarkOnHeldSpaceBar)
            case .letterOnKey, .symbolOnHeldFunctionKey, .returnKeySymbol, .suggestionOnBand, .likeliestSlideWord, .letterOnPopup,
                .selectedAlternativeLetter, .plainReturnKeySymbol:
                return 4.5
            }
        }
        for theme in addedThemes {
            for appearance in KeyboardAppearance.allCases {
                let contrasts = try leastTextContrasts(of: KeyboardPalette(theme: theme, appearance: appearance), over: Reference.measuredBackdrops(appearance))
                for contrast in contrasts.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                    print("THEME \(theme) \(appearance) \(contrast.key.rawValue): \(twoDecimals(contrast.value))")
                    XCTAssertGreaterThanOrEqual(contrast.value, leastForAddedThemes(contrast.key), "\(theme) \(appearance) \(contrast.key.rawValue)")
                }
            }
        }
    }

    func testAddedThemesKeepPressedKeysPopupsAndSelectionsApartAsMuchAsTheStandardOne() throws {
        let standardLeast = try KeyboardAppearance.allCases.map { appearance in
            try least(separations, of: KeyboardPalette(theme: .standard, appearance: appearance), over: Reference.measuredBackdrops(appearance))
        }
        for theme in addedThemes {
            for appearance in KeyboardAppearance.allCases {
                for (name, separation) in try least(separations, of: KeyboardPalette(theme: theme, appearance: appearance), over: Reference.measuredBackdrops(appearance)) {
                    let standard = standardLeast.map { $0[name]! }.min()!
                    print("THEME \(theme) \(appearance) \(name): \(twoDecimals(separation)), standard least \(twoDecimals(standard))")
                    XCTAssertGreaterThanOrEqual(separation, standard, "\(theme) \(appearance) \(name)")
                }
            }
        }
    }

    // MARK: Colour arithmetic

    private func hueFamily(of theme: KeyboardTheme) -> HueRange? {
        switch theme {
        case .standard: return nil
        case .brown: return HueRange(from: 15, to: 40)
        case .darkRed: return HueRange(from: 343, to: 3)
        case .teal: return HueRange(from: 160, to: 180)
        case .pink: return HueRange(from: 320, to: 335)
        case .carrot: return HueRange(from: 18, to: 30)
        case .red: return HueRange(from: 350, to: 360)
        case .orange: return HueRange(from: 20, to: 36)
        case .yellow: return HueRange(from: 45, to: 56)
        case .green: return HueRange(from: 130, to: 155)
        case .blue: return HueRange(from: 225, to: 236)
        case .violet: return HueRange(from: 294, to: 323)
        }
    }

    private func leastTextContrasts(of palette: KeyboardPalette, over backdrops: [UInt32]) -> [TextContrast: Double] {
        least(textContrasts, of: palette, over: backdrops)
    }

    private func least<Name: Hashable>(
        _ measure: (KeyboardPalette, UInt32) -> [Name: Double], of palette: KeyboardPalette, over backdrops: [UInt32]
    ) -> [Name: Double] {
        backdrops.map { measure(palette, $0) }.reduce([:]) { least, contrasts in least.merging(contrasts, uniquingKeysWith: min) }
    }

    private func textContrasts(of palette: KeyboardPalette, over backdrop: UInt32) -> [TextContrast: Double] {
        let key = palette.shown(palette.keyFace, over: backdrop)
        let heldKey = palette.shown(palette.pressedFace, over: backdrop)
        let returnKey = palette.shown(palette.accentFace, over: backdrop)
        let highlight = palette.shown(palette.swipeHighlight, over: backdrop)
        let popup = palette.shown(palette.popupFace, over: backdrop)
        let plainReturnKey = palette.shown(palette.plainReturnFace, over: backdrop)
        let selectedAlternative = palette.selectedFace.composited(over: popup)
        return [
            .letterOnKey: contrast(palette.glyph.composited(over: key), key),
            .symbolOnHeldFunctionKey: contrast(palette.glyph.composited(over: heldKey), heldKey),
            .hintOnKey: contrast(palette.glyph.fading(to: KeyboardPalette.hintOpacity).composited(over: key), key),
            .languageMarkOnSpaceBar: contrast(palette.languageMark.composited(over: key), key),
            .languageMarkOnHeldSpaceBar: contrast(palette.languageMark.composited(over: heldKey), heldKey),
            .returnKeySymbol: contrast(palette.accentGlyph.composited(over: returnKey), returnKey),
            .suggestionOnBand: contrast(palette.suggestionText.composited(over: backdrop), backdrop),
            .likeliestSlideWord: contrast(palette.swipeLikeliestText.composited(over: highlight), highlight),
            .plainReturnKeySymbol: contrast(palette.plainReturnGlyph.composited(over: plainReturnKey), plainReturnKey),
            .letterOnPopup: contrast(palette.glyph.composited(over: popup), popup),
            .selectedAlternativeLetter: contrast(palette.selectedGlyph.composited(over: selectedAlternative), selectedAlternative),
        ]
    }

    private func separations(of palette: KeyboardPalette, over backdrop: UInt32) -> [String: Double] {
        let key = palette.shown(palette.keyFace, over: backdrop)
        let popup = palette.shown(palette.popupFace, over: backdrop)
        return [
            "pressed key from resting key": contrast(palette.shown(palette.pressedFace, over: backdrop), key),
            "popup from background": contrast(popup, backdrop),
            "selected alternative from menu": contrast(palette.selectedFace.composited(over: popup), popup),
        ]
    }
}

private enum TextContrast: String {
    case letterOnKey = "letter on key"
    case symbolOnHeldFunctionKey = "symbol on held function key"
    case hintOnKey = "hint on key"
    case languageMarkOnSpaceBar = "language mark on space bar"
    case languageMarkOnHeldSpaceBar = "language mark on held space bar"
    case returnKeySymbol = "return key symbol"
    case suggestionOnBand = "suggestion on band"
    case likeliestSlideWord = "likeliest slide word"
    case letterOnPopup = "letter on popup"
    case plainReturnKeySymbol = "plain return key symbol"
    case selectedAlternativeLetter = "selected alternative's letter"
}

private struct HueRange: CustomStringConvertible {
    let from: Double
    let to: Double

    func contains(_ hue: Double) -> Bool {
        from <= to ? (from...to).contains(hue) : hue >= from || hue <= to
    }

    var description: String { "\(from)° to \(to)°" }
}

private func colourRoles(of palette: KeyboardPalette) -> [String: KeyboardColour] {
    Dictionary(uniqueKeysWithValues: Mirror(reflecting: palette).children.compactMap { child in
        (child.value as? KeyboardColour).map { (child.label!, $0) }
    })
}

private func distinctColours(of palette: KeyboardPalette) -> Set<KeyboardColour> {
    Set(colourRoles(of: palette).values)
}

/// Nil for a grey, which has no hue.
private func hueInDegrees(of rgb: UInt32) -> Double? {
    let rgbChannels = channels(rgb)
    let (red, green, blue) = (rgbChannels[0], rgbChannels[1], rgbChannels[2])
    let highest = rgbChannels.max()!, chroma = highest - rgbChannels.min()!
    guard chroma > 0 else { return nil }
    let sector: Double
    switch highest {
    case red: sector = ((green - blue) / chroma).truncatingRemainder(dividingBy: 6)
    case green: sector = (blue - red) / chroma + 2
    default: sector = (red - green) / chroma + 4
    }
    return (sector * 60 + 360).truncatingRemainder(dividingBy: 360)
}
