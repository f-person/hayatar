import XCTest
@testable import HayatarKeyboardCore

final class HayatarLayoutTests: XCTestCase {
    private func request(
        _ letterLayout: LetterLayout = .phonetic, page: KeyboardPage = .letters, shift: ShiftState = .off,
        vyunKey: VyunKey = .letter
    ) -> LayoutRequest {
        LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
            settings: Fixture.settings(letterLayout, vyunKey: vyunKey), state: Fixture.state(page: page, shift: shift),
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

    func testTextsTypedForTheCommaAndColonKeysAreCutShort() {
        let settings = KeyboardSettings(
            letterLayout: .phonetic, vyunKey: .letter, commaKey: String(repeating: ",", count: 10_000),
            commaAlternatives: Array(repeating: "«", count: 1_000), colonKey: String(repeating: "։", count: 10_000),
            colonAlternatives: Array(repeating: "՞", count: 1_000), showsHints: true, showsEmojiKey: false)
        XCTAssertEqual(settings.commaKey, ",,,,")
        XCTAssertEqual(settings.colonKey, "։։։։")
        XCTAssertEqual(settings.commaAlternatives.count, 16)
        XCTAssertEqual(settings.colonAlternatives.count, 16)
        XCTAssertEqual(Fixture.settings().commaAlternatives.count, 8)
        let flags = KeyboardSettings(
            letterLayout: .phonetic, vyunKey: .letter, commaKey: "🇦🇲🇦🇲🇦🇲🇦🇲🇦🇲", commaAlternatives: [], colonKey: nil,
            colonAlternatives: [], showsHints: true, showsEmojiKey: false)
        XCTAssertEqual(flags.commaKey, "🇦🇲🇦🇲🇦🇲🇦🇲")
        XCTAssertNil(flags.colonKey)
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

    func testTheKeysStartBelowABandOfAnyHeight() {
        var request = request()
        request.metrics = .phonePortrait.withBand(height: 24)
        let layout = KeyboardLayout(request)
        XCTAssertEqual(layout.height, 24 + 5 * 54)
        XCTAssertEqual(layout.keys[0].drawn.y, 25, accuracy: pixelTolerance)
        XCTAssertEqual(layout.key(atX: 20, y: 24 - 5)?.id, layout.keys[0].id)
    }

    func testCompactKeysAreAsTallAsIOSArmenianKeys() throws {
        for (isLandscape, run) in [(false, Reference.phone), (true, Reference.phoneLandscape)] {
            let armenian = try Reference.measuredKeys(run, keyboard: "armenian", state: "keyboardType.default")
            let metrics = KeyMetrics.phone(on: isLandscape ? Fixture.screenOnItsSide : Fixture.screen, keySize: .compact)
            var request = request()
            request.metrics = metrics
            let rows = rows(KeyboardLayout(request))
            let measuredTops = Set(armenian.map(\.drawn.y)).sorted()
            XCTAssertEqual(rows.count, measuredTops.count)
            for (row, measuredTop) in zip(rows, measuredTops) {
                XCTAssertEqual(row[0].drawn.y - rows[0][0].drawn.y, measuredTop - measuredTops[0], accuracy: 2 * pixelTolerance)
                XCTAssertEqual(row[0].drawn.height, armenian[0].drawn.height, accuracy: pixelTolerance)
            }
        }
    }

    func testStandardKeysStayTheDefaultSize() {
        XCTAssertEqual(KeyMetrics.phone(on: Fixture.screen, keySize: .standard), .phonePortrait)
        XCTAssertEqual(KeyMetrics.phone(on: Fixture.screenOnItsSide, keySize: .standard), .phoneLandscape)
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
        let vyunMenus: [ShiftState: [String]] = [
            .once: ["Ւ", "Ու", "Եւ", "Աւ", "Իւ", "Ըւ"], .locked: ["Ւ", "ՈՒ", "ԵՒ", "ԱՒ", "ԻՒ", "ԸՒ"],
        ]
        for (shift, vyunMenu) in vyunMenus {
            let capitals = KeyboardLayout(request(shift: shift))
            XCTAssertEqual(key("ե", in: capitals)?.heldAlternatives, [shift == .once ? "Եւ" : "ԵՒ"])
            XCTAssertEqual(key("ւ", in: capitals)?.heldAlternatives, vyunMenu)
        }
        XCTAssertEqual(key("ժ", in: KeyboardLayout(request(.western)))?.heldAlternatives, ["և"])
        XCTAssertEqual(key("ղ", in: KeyboardLayout(request(.typewriter)))?.heldAlternatives, ["և"])
    }

    /// The owner, 2026-12-29: "in uppercase «և» isn't «Եւ» but should be."
    func testTheYevKeyShowsAndTypesItsTwoLetterCapitalUnderShiftAndCapsLock() {
        XCTAssertEqual(ShiftState.off.typedText("և", on: .letters), "և")
        XCTAssertEqual(ShiftState.once.typedText("և", on: .letters), "Եւ")
        XCTAssertEqual(ShiftState.locked.typedText("և", on: .letters), "ԵՒ")
        XCTAssertEqual(ShiftState.once.typedText("ևս", on: .letters), "Եւս", "a slid word that starts a sentence")
        XCTAssertEqual(ShiftState.locked.typedText("արև", on: .letters), "ԱՐԵՒ")
        XCTAssertEqual(ShiftState.once.typedText("ու", on: .letters), "Ու")
        XCTAssertEqual(ShiftState.locked.typedText("ու", on: .letters), "ՈՒ")
        XCTAssertEqual(ShiftState.once.typedText("և", on: .numbers), "և")
        XCTAssertEqual(ShiftState.once.typedText("", on: .letters), "")
        for (shift, face) in [(ShiftState.off, "և"), (.once, "Եւ"), (.locked, "ԵՒ")] {
            let yevKey = key("և", in: KeyboardLayout(request(.iosArmenian, shift: shift)))
            XCTAssertEqual(yevKey?.face, .text(face))
            XCTAssertEqual(yevKey?.role, .character("և"))
        }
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
        XCTAssertEqual(key("ե", in: layout)?.heldAlternatives, ["Եւ"])
        request.settings.showsHints = true
        request.state.page = .numbers
        XCTAssertTrue(KeyboardLayout(request).keys.allSatisfy { $0.hint == nil })
    }

    func testTheDigraphKeyTakesThePlaceOfVyunInEveryLayout() {
        for letterLayout in LetterLayout.allCases {
            let letterKeys = KeyboardLayout(request(letterLayout)).keys
            let digraphKeys = KeyboardLayout(request(letterLayout, vyunKey: .digraph)).keys
            XCTAssertTrue(letterKeys.contains { $0.role == .character("ւ") }, "\(letterLayout)")
            XCTAssertFalse(digraphKeys.contains { $0.role == .character("ւ") }, "\(letterLayout)")
            XCTAssertEqual(digraphKeys.count, letterKeys.count, "\(letterLayout)")
            for (letterKey, digraphKey) in zip(letterKeys, digraphKeys) {
                XCTAssertEqual(digraphKey.id, letterKey.id, "\(letterLayout)")
                XCTAssertEqual(digraphKey.cell, letterKey.cell, "\(letterLayout)")
                XCTAssertEqual(
                    digraphKey.role, letterKey.role == .character("ւ") ? .character("ու") : letterKey.role, "\(letterLayout)")
            }
        }
    }

    func testTheDigraphKeyFollowsShiftAndOffersVyunSecond() {
        let lowercase = key("ու", in: KeyboardLayout(request(vyunKey: .digraph)))
        XCTAssertEqual(lowercase?.face, .text("ու"))
        XCTAssertEqual(lowercase?.heldAlternatives, ["ու", "ւ", "եւ", "աւ", "իւ", "ըւ"])
        XCTAssertNil(lowercase?.hint)
        let capitals: [ShiftState: (face: String, menu: [String])] = [
            .once: ("Ու", ["Ու", "Ւ", "Եւ", "Աւ", "Իւ", "Ըւ"]), .locked: ("ՈՒ", ["ՈՒ", "Ւ", "ԵՒ", "ԱՒ", "ԻՒ", "ԸՒ"]),
        ]
        for (shift, expected) in capitals {
            let capital = key("ու", in: KeyboardLayout(request(shift: shift, vyunKey: .digraph)))
            XCTAssertEqual(capital?.face, .text(expected.face), "\(shift)")
            XCTAssertEqual(capital?.heldAlternatives, expected.menu, "\(shift)")
            XCTAssertNil(capital?.hint)
        }
        XCTAssertEqual(key("ւ", in: KeyboardLayout(request()))?.heldAlternatives, ["ւ", "ու", "եւ", "աւ", "իւ", "ըւ"])
    }

    func testAColonKeyThatIsAlsoALetterKeepsTheColonsAlternatives() {
        var request = request(.western)
        request.settings.colonKey = "՞"
        let keys = KeyboardLayout(request).keys.filter { $0.role == .character("՞") }
        XCTAssertEqual(keys.map(\.heldAlternatives), [["7"], request.settings.colonAlternatives])
    }
}
