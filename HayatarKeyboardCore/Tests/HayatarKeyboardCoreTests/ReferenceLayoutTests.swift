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
        for kind in ReturnKeyKind.allCases {
            let returnKey = try XCTUnwrap(
                Reference.measuredKeys(Reference.phone, keyboard: "armenian", state: "returnKey.\(kind.rawValue)").last)
            let expected = kind.style == .accent ? KeyboardPalette.light.accentFace : KeyboardPalette.light.keyFace
            XCTAssertEqual(returnKey.face, expected, kind.rawValue)
        }
    }

    func testPaletteAndRadiusMatchIOS() throws {
        for (appearance, palette) in [("light", KeyboardPalette.light), ("dark", KeyboardPalette.dark)] {
            let first = try XCTUnwrap(Reference.measuredKeys(
                Reference.phone, keyboard: "armenian", state: "keyboardType.default", appearance: appearance).first)
            XCTAssertEqual(first.background, palette.background)
            XCTAssertEqual(first.face, palette.keyFace)
            XCTAssertEqual(first.glyph, palette.glyph)
            XCTAssertEqual(first.cornerRadius, KeyMetrics.phonePortrait.cornerRadius, accuracy: 0.11)
        }
    }
}
