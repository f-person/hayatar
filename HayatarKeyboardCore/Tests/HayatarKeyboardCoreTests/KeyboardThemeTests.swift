import Foundation
import HayatarKeyboardCore
import XCTest

final class KeyboardThemeTests: XCTestCase {
    private let addedThemes = KeyboardTheme.allCases.filter { $0 != .standard }

    private func palettes(of theme: KeyboardTheme) -> [KeyboardPalette] {
        KeyboardAppearance.allCases.map { KeyboardPalette(theme: theme, appearance: $0) }
    }

    /// iOS's own backdrop is the standard background; letters, the return key, the slide's likeliest word and what
    /// covers the keys stay opaque, as iOS's letters and return key are.
    func testTheStandardThemeIsClearUnderItsKeysAndOpaqueWhereItCarriesText() {
        let opaqueRoles: [KeyPath<KeyboardPalette, KeyboardColour>] = [
            \.glyph, \.accentFace, \.accentGlyph, \.swipeHighlight, \.swipeLikeliestText, \.popupFace, \.popupShadow,
        ]
        for palette in palettes(of: .standard) {
            XCTAssertEqual(palette.background.alpha, 0)
            for role in opaqueRoles {
                XCTAssertEqual(palette[keyPath: role].alpha, 1, "\(role)")
            }
        }
        XCTAssertEqual(KeyboardPalette.hintOpacity, 0.55)
    }

    func testTheStandardThemeFollowsTheAppearanceAndTheOthersKeepOneLook() {
        XCTAssertEqual(Set(palettes(of: .standard)).count, KeyboardAppearance.allCases.count)
        for theme in addedThemes {
            XCTAssertEqual(Set(palettes(of: theme)).count, 1, "\(theme)")
        }
        XCTAssertEqual(Set(KeyboardTheme.allCases.map { KeyboardPalette(theme: $0, appearance: .dark) }).count, KeyboardTheme.allCases.count)
    }

    /// Their own opaque background hides iOS's backdrop, so every colour is opaque and shows the same over any app.
    func testAddedThemesAreOpaqueAndUnchanged() {
        let rolesByTone = [
            ["background", "popupShadow", "accentGlyph"],
            ["keyFace", "popupFace", "trackpadKeyFace", "suggestionDivider", "swipeHighlight"],
            ["pressedFace", "disabledAccentFace"],
            ["glyph", "suggestionText", "swipeLikeliestText", "accentFace", "swipeTrail"],
        ]
        let tones: [KeyboardTheme: [UInt32]] = [
            .brown: [0x2E1F16, 0x5A3D2B, 0x8A664E, 0xFBF3EA], .darkRed: [0x2A0A0F, 0x621923, 0x98404B, 0xFDEEEF],
        ]
        for theme in addedThemes {
            let expected = zip(rolesByTone, tones[theme]!).flatMap { roles, rgb in roles.map { ($0, KeyboardColour(rgb)) } }
            XCTAssertEqual(colourRoles(of: KeyboardPalette(theme: theme, appearance: .light)), Dictionary(uniqueKeysWithValues: expected), "\(theme)")
        }
    }

    func testAddedThemesUseNoMoreColoursThanTheStandardOne() {
        for theme in addedThemes {
            for appearance in KeyboardAppearance.allCases {
                let standardCount = distinctColours(of: KeyboardPalette(theme: .standard, appearance: appearance)).count
                let count = distinctColours(of: KeyboardPalette(theme: theme, appearance: appearance)).count
                print("THEME \(theme) \(appearance) colours: \(count), standard \(standardCount)")
                XCTAssertLessThanOrEqual(count, standardCount, "\(theme) \(appearance)")
            }
        }
    }

    func testAddedThemesKeepToOneFamilyOfHues() {
        for theme in addedThemes {
            guard let family = hueFamily(of: theme) else { return XCTFail("\(theme) has no family of hues") }
            for colour in distinctColours(of: KeyboardPalette(theme: theme, appearance: .light)) {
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
        for appearance in KeyboardAppearance.allCases {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            let ours = try leastTextContrasts(of: palette, over: Reference.measuredBackdrops(appearance))
            let samples = measured.filter { $0.appearance == appearance }
            func least(_ surface: Reference.MeasuredSurface, _ measure: (Reference.SurfaceOverBackdrop) -> Double) -> Double {
                samples.filter { $0.surface == surface }.map(measure).min()!
            }
            let iOS = [
                "letter on key": least(.keyFace) { contrast(palette.glyph.rgb, $0.surfaceColour) },
                "symbol on held function key": least(.pressedFace) { contrast(palette.glyph.rgb, $0.surfaceColour) },
                "suggestion on band": least(.suggestionText) { contrast($0.surfaceColour, $0.background) },
            ]
            for (name, least) in iOS.sorted(by: { $0.key < $1.key }) {
                print("CONTRAST standard \(appearance) \(name): \(twoDecimals(ours[name]!)), iOS \(twoDecimals(least))")
                XCTAssertGreaterThanOrEqual(ours[name]!, least * 0.97, "\(appearance) \(name)")
            }
        }
    }

    func testAddedThemesKeepTextReadable() throws {
        let standardLeast = try KeyboardAppearance.allCases.map { appearance in
            try leastTextContrasts(of: KeyboardPalette(theme: .standard, appearance: appearance), over: Reference.measuredBackdrops(appearance))
        }
        for (appearance, contrasts) in zip(KeyboardAppearance.allCases, standardLeast) {
            for contrast in contrasts.sorted(by: { $0.key < $1.key }) {
                print("THEME standard \(appearance) least \(contrast.key): \(twoDecimals(contrast.value))")
            }
        }
        XCTAssertLessThan(standardLeast.map { $0["hint on key"]! }.min()!, 4.5, "the added themes' hints may stay below 4.5 only while the default's do")
        let leastHintContrast = 3.0
        for theme in addedThemes {
            let contrasts = try leastTextContrasts(of: KeyboardPalette(theme: theme, appearance: .light), over: Reference.measuredBackdrops(.light))
            for contrast in contrasts.sorted(by: { $0.key < $1.key }) {
                print("THEME \(theme) \(contrast.key): \(twoDecimals(contrast.value))")
                let least = contrast.key == "hint on key" ? leastHintContrast : 4.5
                XCTAssertGreaterThanOrEqual(contrast.value, least, "\(theme) \(contrast.key)")
            }
        }
    }

    func testAddedThemesKeepPressedKeysPopupsAndSelectionsApartAsMuchAsTheStandardOne() throws {
        let standardLeast = try KeyboardAppearance.allCases.map { appearance in
            try least(separations, of: KeyboardPalette(theme: .standard, appearance: appearance), over: Reference.measuredBackdrops(appearance))
        }
        for theme in addedThemes {
            for (name, separation) in try least(separations, of: KeyboardPalette(theme: theme, appearance: .light), over: Reference.measuredBackdrops(.light)) {
                let standard = standardLeast.map { $0[name]! }.min()!
                print("THEME \(theme) \(name): \(twoDecimals(separation)), standard least \(twoDecimals(standard))")
                XCTAssertGreaterThanOrEqual(separation, standard, "\(theme) \(name)")
            }
        }
    }

    // MARK: Colour arithmetic

    private func hueFamily(of theme: KeyboardTheme) -> HueRange? {
        switch theme {
        case .standard: return nil
        case .brown: return HueRange(from: 15, to: 40)
        case .darkRed: return HueRange(from: 343, to: 3)
        }
    }

    private func leastTextContrasts(of palette: KeyboardPalette, over backdrops: [UInt32]) -> [String: Double] {
        least(textContrasts, of: palette, over: backdrops)
    }

    private func least(
        _ measure: (KeyboardPalette, UInt32) -> [String: Double], of palette: KeyboardPalette, over backdrops: [UInt32]
    ) -> [String: Double] {
        backdrops.map { measure(palette, $0) }.reduce([:]) { least, contrasts in least.merging(contrasts, uniquingKeysWith: min) }
    }

    private func textContrasts(of palette: KeyboardPalette, over backdrop: UInt32) -> [String: Double] {
        let key = palette.shown(palette.keyFace, over: backdrop)
        let heldKey = palette.shown(palette.pressedFace, over: backdrop)
        let returnKey = palette.shown(palette.accentFace, over: backdrop)
        let band = palette.background.composited(over: backdrop)
        let highlight = palette.shown(palette.swipeHighlight, over: backdrop)
        return [
            "letter on key": contrast(palette.glyph.composited(over: key), key),
            "symbol on held function key": contrast(palette.glyph.composited(over: heldKey), heldKey),
            "hint on key": contrast(palette.glyph.fading(to: KeyboardPalette.hintOpacity).composited(over: key), key),
            "return key symbol": contrast(palette.accentGlyph.composited(over: returnKey), returnKey),
            "suggestion on band": contrast(palette.suggestionText.composited(over: band), band),
            "likeliest slide word": contrast(palette.swipeLikeliestText.composited(over: highlight), highlight),
        ]
    }

    private func separations(of palette: KeyboardPalette, over backdrop: UInt32) -> [String: Double] {
        let key = palette.shown(palette.keyFace, over: backdrop)
        let popup = palette.shown(palette.popupFace, over: backdrop)
        return [
            "pressed key from resting key": contrast(palette.shown(palette.pressedFace, over: backdrop), key),
            "popup from background": contrast(popup, palette.background.composited(over: backdrop)),
            "selected alternative from menu": contrast(palette.accentFace.composited(over: popup), popup),
        ]
    }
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
