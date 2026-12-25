import XCTest
@testable import HayatarKeyboardCore

/// The placement rules reproduce what iOS draws, given iOS's own rows.
final class ReferenceLayoutTests: XCTestCase {
    private func keys(_ count: Int) -> [KeySpecification] {
        (0..<count).map { KeySpecification(role: .character("\($0)"), face: .blank) }
    }
    private let edge = KeySpecification(role: .shift, face: .blank)
    private func english(returnKeyTenths: Double) -> [KeyboardRow] {
        [.centered(keys(10)), .centered(keys(9)),
         .flanked(leading: edge, center: keys(7), trailing: edge),
         .shared([(edge, .tenths(returnKeyTenths)), (edge, .remainder), (edge, .tenths(returnKeyTenths))])]
    }

    func testEnglishPortraitBoxesMatchIOS() throws {
        let measured = try Reference.measuredKeys(Reference.phone, keyboard: "english", state: "keyboardType.default")
        let placed = KeyboardRow.place(english(returnKeyTenths: 2.5), page: .letters, width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait)
        XCTAssertEqual(placed.count, measured.count)
        let offset = measured[0].drawn.y - placed[0].drawn.y
        for (key, reference) in zip(placed, measured) {
            assertSameBox(key.drawn, reference.drawn, verticalOffset: offset, reference.name)
        }
    }

    func testEnglishLandscapeBoxesMatchIOS() throws {
        let measured = try Reference.measuredKeys(Reference.phoneLandscape, keyboard: "english", state: "keyboardType.default")
        let placed = KeyboardRow.place(english(returnKeyTenths: 2), page: .letters, width: 874, sideInset: 72.5, scale: 3, metrics: .phoneLandscape)
        XCTAssertEqual(placed.count, measured.count)
        let offset = measured[0].drawn.y - placed[0].drawn.y
        for (key, reference) in zip(placed, measured) {
            assertSameBox(key.drawn, reference.drawn, verticalOffset: offset, reference.name)
        }
    }

    func testRowsOfElevenKeysMatchIOSArmenianAcross() throws {
        let measured = try Reference.measuredKeys(Reference.phone, keyboard: "armenian", state: "keyboardType.default")
        let placed = KeyboardRow.place(
            [.centered(keys(11)), .centered(keys(11))],
            page: .letters, width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait)
        for (key, reference) in zip(placed, measured) {
            XCTAssertEqual(key.drawn.x, reference.drawn.x, accuracy: pixelTolerance, reference.name)
            XCTAssertEqual(key.drawn.width, reference.drawn.width, accuracy: pixelTolerance, reference.name)
        }
    }

    func testEmailBottomRowMatchesIOS() throws {
        let measured = try Reference.measuredKeys(Reference.phone, keyboard: "armenian", state: "realWorld.signInEmail").suffix(5)
        let placed = KeyboardRow.place(
            [.shared([(edge, .tenths(2.5)), (edge, .remainder), (edge, .tenths(1.25)), (edge, .tenths(1.25)), (edge, .tenths(2.5))])],
            page: .letters, width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait)
        for (key, reference) in zip(placed, measured) {
            XCTAssertEqual(key.drawn.x, reference.drawn.x, accuracy: pixelTolerance, reference.name)
            XCTAssertEqual(key.drawn.width, reference.drawn.width, accuracy: pixelTolerance, reference.name)
        }
    }

    func testReturnKeyColourMatchesIOSForEveryKind() throws {
        let palette = KeyboardPalette(theme: .standard, appearance: .light)
        for kind in ReturnKeyKind.allCases {
            let returnKey = try XCTUnwrap(
                Reference.measuredKeys(Reference.phone, keyboard: "armenian", state: "returnKey.\(kind.rawValue)").last)
            let isAccent = kind.style == .accent
            let shown = palette.shown(isAccent ? palette.accentFace : palette.keyFace, over: try XCTUnwrap(returnKey.background))
            let tolerance = isAccent ? 0 : Reference.MeasuredSurface.keyFace.fitError(.light, over: 0xFFFFFF)
            XCTAssertLessThanOrEqual(channelDifference(shown, try XCTUnwrap(returnKey.face)), tolerance, kind.rawValue)
        }
    }

    /// Measured over one backdrop each, so opaque.
    func testDisabledReturnKeyMatchesIOS() throws {
        for (folder, appearance) in [("light", KeyboardAppearance.light), ("dark", .dark)] {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            let returnKey = try XCTUnwrap(Reference.measuredKeys(
                Reference.phone, keyboard: "armenian", state: "returnKeyEnablement.sendEmpty", appearance: folder).last)
            XCTAssertEqual(palette.disabledAccentFace.alpha, 1)
            XCTAssertEqual(palette.shown(palette.disabledAccentFace, over: try XCTUnwrap(returnKey.background)), returnKey.face, folder)
        }
    }

    /// The same two palettes give iOS's keys over a white app and over a black one: the metrics folder is the system's
    /// appearance, and the `appearance.*` states are fields that ask for a light or a dark keyboard.
    func testPaletteAndRadiusMatchIOS() throws {
        let cases: [(folder: String, state: String, appearance: KeyboardAppearance, appColour: UInt32)] = [
            ("light", "keyboardType.default", .light, 0xFFFFFF), ("dark", "appearance.light", .light, 0x000000),
            ("dark", "keyboardType.default", .dark, 0x000000), ("light", "appearance.dark", .dark, 0xFFFFFF),
        ]
        for (folder, state, appearance, appColour) in cases {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            let first = try XCTUnwrap(Reference.measuredKeys(
                Reference.phone, keyboard: "armenian", state: state, appearance: folder).first)
            let background = try XCTUnwrap(first.background)
            let face = palette.shown(palette.keyFace, over: background)
            print("PALETTE \(folder) \(state): background \(hex(background)), key \(hex(face)) against iOS \(hex(first.face!))")
            XCTAssertEqual(palette.background.composited(over: background), background, "\(folder) \(state)")
            XCTAssertLessThanOrEqual(
                channelDifference(face, try XCTUnwrap(first.face)), Reference.MeasuredSurface.keyFace.fitError(appearance, over: appColour),
                "\(folder) \(state)")
            XCTAssertEqual(first.glyph, palette.glyph.rgb)
            XCTAssertEqual(palette.glyph.alpha, 1)
            XCTAssertEqual(first.cornerRadius, KeyMetrics.phonePortrait.cornerRadius, accuracy: 0.11)
        }
    }

    func testSurfacesMatchIOSOverEveryMeasuredBackdrop() throws {
        let measured = try Reference.surfacesOverBackdrops()
        XCTAssertEqual(Set(measured.map(\.appColour)).count, 8)
        XCTAssertEqual(Set(measured.map(\.surface)), Set(Reference.MeasuredSurface.allCases))
        for sample in measured {
            let palette = KeyboardPalette(theme: .standard, appearance: sample.appearance)
            let shown = palette.shown(palette[keyPath: sample.surface.role], over: sample.background)
            let difference = channelDifference(shown, sample.surfaceColour)
            let place = "\(sample.appearance) \(sample.surface) over an app of \(hex(sample.appColour))"
            print("SURFACE \(place): \(hex(shown)) against iOS \(hex(sample.surfaceColour)), \(difference)/255")
            XCTAssertLessThanOrEqual(difference, sample.surface.fitError(sample.appearance, over: sample.appColour), place)
        }
    }
}

private extension Reference.MeasuredSurface {
    /// The worst channel difference from iOS, in 1/255 steps, of the palette's colour over a white or a black app, and
    /// over the coloured ones, where the light key's alpha cannot follow iOS's brightening.
    func fitError(_ appearance: KeyboardAppearance, over appColour: UInt32) -> Int {
        let isPlainApp = appColour == 0xFFFFFF || appColour == 0x000000
        switch (self, appearance) {
        case (.keyFace, .light): return isPlainApp ? 4 : 14
        case (.keyFace, .dark): return isPlainApp ? 0 : 4
        case (.pressedFace, .light): return 2
        case (.pressedFace, .dark): return 1
        case (.trackpadKeyFace, .light): return isPlainApp ? 5 : 8
        case (.trackpadKeyFace, .dark): return isPlainApp ? 1 : 3
        case (.suggestionText, .light), (.suggestionDivider, _): return 1
        case (.suggestionText, .dark): return 0
        }
    }
}
