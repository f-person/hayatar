import XCTest
@testable import HayatarKeyboardCore

final class LanguageMarkTests: XCTestCase {
    private func request(
        _ letterLayout: LetterLayout = .phonetic, page: KeyboardPage = .letters, shift: ShiftState = .off,
        keyboardKind: FieldKeyboardKind = .standard, surface: KeyboardSurface = .keys, metrics: KeyMetrics = .phonePortrait,
        showsNextKeyboardKey: Bool = false
    ) -> LayoutRequest {
        var state = Fixture.state(page: page, shift: shift)
        state.keyboardKind = keyboardKind
        state.surface = surface
        return LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: metrics, settings: Fixture.settings(letterLayout), state: state,
            showsNextKeyboardKey: showsNextKeyboardKey)
    }

    private func spaceKey(_ layout: KeyboardLayout) throws -> PlacedKey {
        try XCTUnwrap(layout.keys.first { $0.role == .space })
    }

    func testTheMarkSitsWhereIOSArmenianDrawsIt() throws {
        let runs: [(URL, [KeyMetrics])] = [
            (Reference.phone, [.phonePortrait, .phoneCompact(on: Fixture.screen)]),
            (Reference.phoneLandscape, [.phoneLandscape, .phoneCompact(on: Fixture.screenOnItsSide)]),
        ]
        for (run, metricsOfRun) in runs {
            let measured = try Reference.measuredLanguageMarks(run).filter { $0.spaceKey != nil }
            XCTAssertGreaterThanOrEqual(measured.count, 2)
            for sample in measured {
                for metrics in metricsOfRun {
                    let mark = LanguageMark(onSpaceKey: try XCTUnwrap(sample.spaceKey), metrics: metrics, scale: 3)
                    XCTAssertEqual(mark.text, "Ա")
                    assertSameBox(mark.drawn, sample.drawn, verticalOffset: 0, "\(run.lastPathComponent) \(sample.state)")
                }
            }
        }
    }

    func testTheMarksColourMatchesIOSOverEveryMeasuredFace() throws {
        let measured = try Reference.measuredLanguageMarks(Reference.phone)
        XCTAssertEqual(Set(measured.map(\.appColour)).count, 4)
        XCTAssertEqual(Set(measured.map(\.appearance)), Set(KeyboardAppearance.allCases))
        for sample in measured {
            let palette = KeyboardPalette(theme: .standard, appearance: sample.appearance)
            let shown = palette.languageMark.composited(over: sample.face)
            let place = "\(sample.appearance) \(sample.state) over an app of \(hex(sample.appColour))"
            print("LANGUAGE MARK \(place): \(hex(shown)) against iOS \(hex(sample.mark))")
            XCTAssertLessThanOrEqual(channelDifference(shown, sample.mark), 1, place)
        }
    }

    func testEveryPageShiftAndFieldShowsTheMarkInsideTheSpaceBarOverNoOtherKey() throws {
        let fieldKinds: [FieldKeyboardKind] = [.standard, .emailAddress, .numbersAndPunctuation]
        let allMetrics: [KeyMetrics] = [.phonePortrait, .phoneCompact(on: Fixture.screen), .phoneLandscape, .phoneCompact(on: Fixture.screenOnItsSide)]
        for letterLayout in LetterLayout.allCases {
            for page in [KeyboardPage.letters, .numbers, .symbols] {
                for shift in [ShiftState.off, .once, .locked] {
                    for keyboardKind in fieldKinds {
                        for (metrics, showsNextKeyboardKey) in allMetrics.flatMap({ metrics in [(metrics, false), (metrics, true)] }) {
                            let place = "\(letterLayout) \(page) \(shift) \(keyboardKind) \(metrics.keyHeight) globe \(showsNextKeyboardKey)"
                            let layout = KeyboardLayout(request(
                                letterLayout, page: page, shift: shift, keyboardKind: keyboardKind, metrics: metrics,
                                showsNextKeyboardKey: showsNextKeyboardKey))
                            let space = try spaceKey(layout)
                            let mark = try XCTUnwrap(layout.languageMark, place)
                            XCTAssertEqual(space.drawn.maxX - mark.drawn.maxX, metrics.languageMarkRightInset, accuracy: pixelTolerance, place)
                            XCTAssertEqual(space.drawn.maxY - mark.drawn.maxY, metrics.languageMarkBottomInset, accuracy: pixelTolerance, place)
                            XCTAssertTrue(space.drawn.encloses(mark.drawn), place)
                            XCTAssertTrue(KeyRectangle(x: 0, y: 0, width: layout.width, height: layout.height).encloses(mark.drawn), place)
                            for key in layout.keys where key.id != space.id {
                                XCTAssertFalse(key.drawn.overlaps(mark.drawn), "\(place) \(key.role)")
                            }
                        }
                    }
                }
            }
        }
    }

    func testATapOnTheMarkStillTypesASpace() throws {
        for page in [KeyboardPage.letters, .numbers] {
            for keyboardKind in [FieldKeyboardKind.standard, .emailAddress] {
                let layout = KeyboardLayout(request(page: page, keyboardKind: keyboardKind))
                let mark = try XCTUnwrap(layout.languageMark)
                let space = try spaceKey(layout)
                for (x, y) in [(mark.drawn.x + mark.drawn.width / 2, mark.drawn.y + mark.drawn.height / 2),
                               (mark.drawn.x, mark.drawn.y), (mark.drawn.maxX - 0.01, mark.drawn.maxY - 0.01)] {
                    XCTAssertEqual(layout.key(atX: x, y: y)?.id, space.id, "\(page) \(keyboardKind)")
                    XCTAssertTrue(space.cell.contains(x: x, y: y))
                }
            }
        }
    }

    func testCaretModeBlanksTheMarkWithTheKeysAndASlideKeepsIt() {
        XCTAssertNil(KeyboardLayout(request(surface: .caretTrackpad)).languageMark)
        XCTAssertNotNil(KeyboardLayout(request(surface: .swipe)).languageMark)
        XCTAssertEqual(
            KeyboardLayout(request(surface: .swipe)).languageMark, KeyboardLayout(request(surface: .keys)).languageMark)
    }

    func testTheMarksLowerRightCornerLiesOnWholePixels() throws {
        for scale in [2.0, 3.0] {
            for metrics in [KeyMetrics.phonePortrait, .phoneLandscape] {
                var request = request(metrics: metrics)
                request.scale = scale
                let mark = try XCTUnwrap(KeyboardLayout(request).languageMark)
                for edge in [mark.drawn.maxX, mark.drawn.maxY] {
                    XCTAssertEqual(edge * scale, (edge * scale).rounded(), accuracy: 1e-9, "\(scale) \(metrics.keyHeight)")
                }
            }
        }
    }

    func testLandscapeKeepsTheMarkInsideTheClearedSides() throws {
        var request = request(metrics: .phoneLandscape)
        request.width = 874
        request.sideInset = 72.5
        let layout = KeyboardLayout(request)
        let mark = try XCTUnwrap(layout.languageMark)
        XCTAssertTrue(try spaceKey(layout).drawn.encloses(mark.drawn))
        XCTAssertLessThan(mark.drawn.maxX, 874 - 72.5)
    }
}

private extension KeyRectangle {
    func encloses(_ other: KeyRectangle) -> Bool {
        other.x >= x && other.maxX <= maxX && other.y >= y && other.maxY <= maxY
    }

    func overlaps(_ other: KeyRectangle) -> Bool {
        other.x < maxX && x < other.maxX && other.y < maxY && y < other.maxY
    }
}
