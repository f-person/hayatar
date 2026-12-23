import XCTest
@testable import HayatarKeyboardCore

final class HayatarLayoutTests: XCTestCase {
    private func request(
        _ letterLayout: LetterLayout = .phonetic, page: KeyboardPage = .letters, shift: ShiftState = .off
    ) -> LayoutRequest {
        LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
            settings: Fixture.settings(letterLayout), state: Fixture.state(page: page, shift: shift),
            showsNextKeyboardKey: false)
    }

    private func rows(_ layout: KeyboardLayout) -> [[PlacedKey]] {
        Dictionary(grouping: layout.keys, by: \.id.row).sorted { $0.key < $1.key }.map(\.value)
    }

    private func key(_ text: String, in layout: KeyboardLayout) -> PlacedKey? {
        layout.keys.first { $0.role == .character(text) }
    }

    func testPhoneticLettersHaveTheSizeOfIOSEnglishLetters() throws {
        let english = try Reference.measuredKeys(Reference.phone, keyboard: "english", state: "keyboardType.default")
        let layout = KeyboardLayout(request())
        XCTAssertEqual(layout.keys.count, 45)
        XCTAssertEqual(layout.height, 51 + 5 * 54)
        for (key, reference) in zip(layout.keys.prefix(10), english.prefix(10)) {
            assertSameBox(key.drawn, reference.drawn, verticalOffset: reference.drawn.y - key.drawn.y, reference.name)
        }
        let fourthRow = rows(layout)[3]
        XCTAssertEqual(fourthRow.first?.role, .shift)
        XCTAssertEqual(fourthRow.last?.role, .delete)
        XCTAssertEqual(fourthRow[0].drawn.width, fourthRow[1].drawn.width, accuracy: pixelTolerance)
    }

    func testEveryLayoutAndPageKeepsTheGapAndCoversTheWholeWidth() {
        for letterLayout in LetterLayout.allCases {
            for page in [KeyboardPage.letters, .numbers, .symbols] {
                let layout = KeyboardLayout(request(letterLayout, page: page))
                XCTAssertEqual(Set(layout.keys.map(\.id)).count, layout.keys.count)
                for row in rows(layout) {
                    XCTAssertEqual(layout.key(atX: 0, y: row[0].cell.y + 27)?.id, row.first!.id)
                    XCTAssertEqual(layout.key(atX: 401.9, y: row[0].cell.y + 27)?.id, row.last!.id)
                    for (left, right) in zip(row, row.dropFirst()) {
                        XCTAssertLessThanOrEqual(left.cell.maxX, right.cell.x + 0.001, "\(letterLayout) \(page)")
                        XCTAssertGreaterThanOrEqual(right.drawn.x - left.drawn.maxX, 6 - pixelTolerance, "\(letterLayout) \(page)")
                    }
                    for key in row {
                        XCTAssertGreaterThan(key.drawn.width, 20)
                        XCTAssertEqual(layout.key(atX: key.drawn.x + key.drawn.width / 2, y: key.drawn.y + 5)?.id, key.id)
                    }
                }
            }
        }
    }

    func testAdjacentLettersAreSixPointsApart() {
        let firstRow = rows(KeyboardLayout(request()))[0]
        for (left, right) in zip(firstRow, firstRow.dropFirst()) {
            XCTAssertEqual(right.drawn.x - left.drawn.maxX, 6, accuracy: pixelTolerance)
        }
    }

    func testATouchOutsideTheRowsFindsNoKey() {
        let layout = KeyboardLayout(request())
        XCTAssertNil(layout.key(atX: 200, y: 51 - TapAttribution.reachAboveTopRow - 0.1))
        XCTAssertEqual(layout.key(atX: 200, y: 51)?.id.row, 0)
        XCTAssertEqual(layout.key(atX: 0, y: layout.height - 0.1)?.role, .pageSwitch(.numbers))
        XCTAssertNil(layout.key(atX: 200, y: layout.height))
        XCTAssertEqual(layout.key(atX: 402, y: 70)?.id, layout.keys[9].id)
    }

    func testShiftShowsCapitalsAndItsOwnSymbol() {
        let faces: [ShiftState: KeySymbol] = [.off: .shift, .once: .shiftOnce, .locked: .capsLock]
        for (shift, symbol) in faces {
            let layout = KeyboardLayout(request(shift: shift))
            XCTAssertEqual(layout.keys[0].face, .text(shift == .off ? "է" : "Է"))
            XCTAssertEqual(layout.keys[0].role, .character("է"))
            XCTAssertEqual(layout.keys.first { $0.role == .shift }?.face, .symbol(symbol))
        }
    }

    func testNumbersPageLeadsToSymbolsAndBackToLetters() {
        let layout = KeyboardLayout(request(page: .numbers, shift: .once))
        XCTAssertEqual(layout.keys[0].face, .text("1"))
        XCTAssertNotNil(layout.keys.first { $0.role == .pageSwitch(.symbols) })
        XCTAssertNotNil(layout.keys.first { $0.role == .pageSwitch(.letters) })
        XCTAssertNil(layout.keys.first { $0.role == .shift })
        XCTAssertEqual(key("֎", in: layout)?.heldAlternatives, ["֎", "֍"])
    }

    func testBottomRowFollowsTheField() {
        func bottomRoles(_ change: (inout LayoutRequest) -> Void) -> [KeyRole] {
            var request = request()
            change(&request)
            return rows(KeyboardLayout(request)).last!.map(\.role)
        }
        XCTAssertEqual(bottomRoles { _ in },
                       [.pageSwitch(.numbers), .character(","), .space, .character("։"), .returnKey])
        XCTAssertEqual(bottomRoles { $0.settings.colonKey = nil },
                       [.pageSwitch(.numbers), .character(","), .space, .returnKey])
        XCTAssertEqual(bottomRoles { $0.showsNextKeyboardKey = true },
                       [.pageSwitch(.numbers), .nextKeyboard, .character(","), .space, .character("։"), .returnKey])
        XCTAssertEqual(bottomRoles { $0.state.keyboardKind = .emailAddress },
                       [.pageSwitch(.numbers), .space, .character("@"), .character("."), .returnKey])
    }

    func testReturnKeyShowsTheFieldsActionAndWhetherItIsEnabled() {
        var request = request()
        request.state.returnKey = .search
        request.state.isReturnEnabled = false
        let returnKey = KeyboardLayout(request).keys.last!
        XCTAssertEqual(returnKey.face, .symbol(.magnifier))
        XCTAssertEqual(returnKey.style, .accent)
        XCTAssertFalse(returnKey.isEnabled)
        XCTAssertEqual(returnKey.drawn.width, 93, accuracy: pixelTolerance)
    }

    func testWithoutSuggestionsTheBandIsThinAndTheKeysMoveUp() {
        var request = request()
        request.metrics = .phonePortrait.withoutSuggestions
        let layout = KeyboardLayout(request)
        XCTAssertEqual(layout.height, 24 + 5 * 54)
        XCTAssertEqual(layout.keys[0].cell.y, 24)
    }

    func testTheBandGivesUpWhatTheSystemDrawsAboveTheKeyboard() {
        var request = request()
        request.metrics = .phonePortrait.withBandReduced(by: 18)
        let layout = KeyboardLayout(request)
        XCTAssertEqual(layout.height, 33 + 5 * 54)
        XCTAssertEqual(layout.keys[0].drawn.y, 34, accuracy: pixelTolerance)
        XCTAssertEqual(KeyMetrics.phonePortrait.withoutSuggestions.withBandReduced(by: 30).suggestionBandHeight, 0)
    }

    func testLandscapeKeepsTheSidesClear() {
        var request = request()
        request.width = 874
        request.sideInset = 72.5
        request.metrics = .phoneLandscape
        let layout = KeyboardLayout(request)
        XCTAssertEqual(layout.keys[0].drawn.x, 79, accuracy: pixelTolerance)
        XCTAssertEqual(layout.key(atX: 0, y: 49 + 20)?.id, layout.keys[0].id)
        XCTAssertEqual(layout.height, 49 + 5 * 40)
    }

    func testHeldKeysOfferTheirAlternativesUnderTheCurrentShift() {
        let lowercase = KeyboardLayout(request())
        XCTAssertEqual(key("է", in: lowercase)?.heldAlternatives, ["1"])
        XCTAssertEqual(key("ա", in: lowercase)?.heldAlternatives, [])
        XCTAssertEqual(key(",", in: lowercase)?.heldAlternatives, [",", "«", "»", "—", "՟", "(", ")", "՚"])
        XCTAssertEqual(key("։", in: lowercase)?.heldAlternatives, ["։", ",", "՞", "֊", "՛", "՝", "՜"])
        for shift in [ShiftState.once, .locked] {
            let capitals = KeyboardLayout(request(shift: shift))
            XCTAssertEqual(key("ե", in: capitals)?.heldAlternatives, ["և"])
            XCTAssertEqual(key("ւ", in: capitals)?.heldAlternatives, ["Ւ", "Ու", "Եւ", "Աւ", "Իւ", "Ըւ"])
        }
        XCTAssertEqual(key("ժ", in: KeyboardLayout(request(.western)))?.heldAlternatives, ["և"])
        XCTAssertEqual(key("ղ", in: KeyboardLayout(request(.typewriter)))?.heldAlternatives, ["և"])
    }

    func testLettersWithOneAlternativeShowItAsAHintUnlessSwitchedOff() {
        var request = request(shift: .once)
        var layout = KeyboardLayout(request)
        XCTAssertEqual(layout.keys.prefix(10).map(\.hint), ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
        XCTAssertEqual(key("ե", in: layout)?.hint, "և")
        XCTAssertNil(key("ւ", in: layout)?.hint)
        XCTAssertNil(key(",", in: layout)?.hint)
        request.settings.showsHints = false
        layout = KeyboardLayout(request)
        XCTAssertNil(key("ե", in: layout)?.hint)
        XCTAssertEqual(key("ե", in: layout)?.heldAlternatives, ["և"])
        request.settings.showsHints = true
        request.state.page = .numbers
        XCTAssertTrue(KeyboardLayout(request).keys.allSatisfy { $0.hint == nil })
    }

    func testAColonKeyThatIsAlsoALetterKeepsTheColonsAlternatives() {
        var request = request(.western)
        request.settings.colonKey = "՞"
        let keys = KeyboardLayout(request).keys.filter { $0.role == .character("՞") }
        XCTAssertEqual(keys.map(\.heldAlternatives), [["7"], request.settings.colonAlternatives])
    }
}
