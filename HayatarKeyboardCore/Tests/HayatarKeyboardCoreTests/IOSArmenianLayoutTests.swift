import XCTest
@testable import HayatarKeyboardCore

/// The iOS Armenian letter layout at compact size against iOS Armenian's own keys, on every measured phone.
final class IOSArmenianLayoutTests: XCTestCase {
    private func phoneRuns() throws -> [Reference.ArmenianRun] {
        try Reference.armenianRuns().filter { min($0.screen.width, $0.screen.height) < 500 }
    }

    private func compactSpacing(on screen: DeviceScreen, keyboardWidth: Double, form: KeyboardForm = .phone) -> KeySpacing {
        KeySpacing(of: form, keyboardWidth: keyboardWidth, on: screen, keySize: .compact, safeAreaSideInset: 0)
    }

    /// As wide as the screen, which upright it is; on its side the rows start by the screen whatever the width.
    private func layout(on run: Reference.ArmenianRun) -> KeyboardLayout {
        let spacing = compactSpacing(on: run.screen, keyboardWidth: run.screen.width)
        return KeyboardLayout(LayoutRequest(
            width: run.screen.width, sideInset: spacing.sideInset, scale: run.pixelsPerPoint.rounded(.up), metrics: spacing.metrics,
            settings: Fixture.settings(.iosArmenian), state: Fixture.state(shift: .once),
            showsNextKeyboardKey: false))
    }

    /// A screenshot shows whole pixels; the iPhone 13 mini's is scaled down from the 3 pixels a point iOS draws at.
    private func accuracy(on run: Reference.ArmenianRun) -> Double {
        run.pixelsPerPoint == run.pixelsPerPoint.rounded() ? 0.01 : 2 / run.pixelsPerPoint
    }

    /// Measured on an iPhone 17e on its side: iOS centres Hayatar's view, 694 pt wide, on the 844 pt screen.
    func testOnItsSideTheRowsStartWhereIOSArmeniansDoInsideTheNarrowerKeyboardIOSGives() throws {
        let screen = DeviceScreen(width: 844, height: 390)
        let run = try XCTUnwrap(try phoneRuns().first { $0.screen == screen })
        let measured = try Reference.measuredKeys(run.folder, keyboard: "armenian", state: "keyboardType.default")
        let spacing = compactSpacing(on: screen, keyboardWidth: 694)
        XCTAssertEqual(spacing.sideInset, -2.5)
        let layout = KeyboardLayout(LayoutRequest(
            width: 694, sideInset: spacing.sideInset, scale: 3, metrics: spacing.metrics,
            settings: Fixture.settings(.iosArmenian), state: Fixture.state(), showsNextKeyboardKey: false))
        let viewLeftOnScreen = (844.0 - 694) / 2
        for (key, reference) in zip(layout.keys.filter { $0.id.row < 4 }, measured) {
            XCTAssertEqual(key.drawn.x + viewLeftOnScreen, reference.drawn.x, accuracy: 0.01, reference.name)
            XCTAssertEqual(key.drawn.width, reference.drawn.width, accuracy: 0.01, reference.name)
        }
        XCTAssertEqual(compactSpacing(on: Fixture.screen, keyboardWidth: 402).sideInset, 0, "upright the keyboard is the screen's width")
        XCTAssertEqual(compactSpacing(on: DeviceScreen(width: 667, height: 375), keyboardWidth: 667).sideInset, 65.5)
        XCTAssertEqual(compactSpacing(on: DeviceScreen(width: 932, height: 430), keyboardWidth: 932).sideInset, 114.5)
    }

    func testEveryScreenWidthIOSRunsOnWasMeasuredBothWays() throws {
        let runs = try phoneRuns()
        XCTAssertEqual(Set(runs.filter { !$0.screen.isLandscape }.map(\.screen.width)), [375, 390, 393, 402, 414, 420, 430, 440])
        XCTAssertEqual(Set(runs.filter(\.screen.isLandscape).map(\.screen.height)), [375, 390, 393, 402, 414, 420, 430, 440])
    }

    func testLettersShiftAndDeleteAreDrawnWhereIOSArmenianDrawsThem() throws {
        for run in try phoneRuns() {
            let measured = try Reference.measuredKeys(run.folder, keyboard: "armenian", state: "keyboardType.default")
            let layout = layout(on: run)
            let placed = layout.keys.filter { $0.id.row < 4 }
            let measuredAboveBottomRow = Array(measured.prefix(placed.count))
            XCTAssertEqual(placed.count, 41, run.name)
            let offset = measured[0].drawn.y - placed[0].drawn.y
            for (key, reference) in zip(placed, measuredAboveBottomRow) {
                switch key.role {
                case .character(let letter): XCTAssertEqual(letter == "և" ? "եւ" : letter, reference.name.lowercased(), run.name)
                case .shift: XCTAssertEqual(reference.name, "shift", run.name)
                case .delete: XCTAssertEqual(reference.name, "delete", run.name)
                default: XCTFail("\(key.role) above the bottom row on \(run.name)")
                }
                assertSameBox(key.drawn, reference.drawn, verticalOffset: offset, "\(run.name) \(reference.name)", accuracy: accuracy(on: run))
            }
        }
    }

    func testTheBottomRowIsAsTallAndAsWideAsIOSArmenians() throws {
        for run in try phoneRuns() {
            let measured = try Reference.measuredKeys(run.folder, keyboard: "armenian", state: "keyboardType.default")
            let layout = layout(on: run)
            let bottomRow = layout.keys.filter { $0.id.row == 4 }
            let measuredBottomRow = measured.suffix(from: 41)
            let offset = measured[0].drawn.y - layout.keys[0].drawn.y
            let first = try XCTUnwrap(bottomRow.first), last = try XCTUnwrap(bottomRow.last)
            let measuredFirst = try XCTUnwrap(measuredBottomRow.first), measuredLast = try XCTUnwrap(measuredBottomRow.last)
            XCTAssertEqual(first.drawn.x, measuredFirst.drawn.x, accuracy: accuracy(on: run), run.name)
            XCTAssertEqual(last.drawn.maxX, measuredLast.drawn.maxX, accuracy: accuracy(on: run), run.name)
            for key in bottomRow {
                XCTAssertEqual(key.drawn.y + offset, measuredFirst.drawn.y, accuracy: accuracy(on: run), run.name)
                XCTAssertEqual(key.drawn.height, measuredFirst.drawn.height, accuracy: accuracy(on: run), run.name)
            }
            let measuredRowsHeight = measuredLast.drawn.maxY - measured[0].drawn.y
            XCTAssertEqual(layout.height - layout.keys[0].cell.y, measuredRowsHeight + (run.screen.isLandscape ? 5 : 6), accuracy: 2 * accuracy(on: run), run.name)
        }
    }

    func testHayatarsOwnKeysStayInTheBottomRow() throws {
        let run = try XCTUnwrap(try phoneRuns().first { $0.screen == Fixture.screen })
        let measured = try Reference.measuredKeys(run.folder, keyboard: "armenian", state: "keyboardType.default")
        var request = LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phone(on: run.screen, keySize: .compact),
            settings: Fixture.settings(.iosArmenian), state: Fixture.state(), showsNextKeyboardKey: true)
        request.settings.showsEmojiKey = true
        let layout = KeyboardLayout(request)
        XCTAssertEqual(
            layout.keys.filter { $0.id.row == 4 }.map(\.role),
            [.pageSwitch(.numbers), .nextKeyboard, .character(","), .emojiPanel, .space, .character("։"), .returnKey])
        XCTAssertEqual(layout.keys.first { $0.role == .character("է") }?.hint, "1")
        XCTAssertEqual(layout.keys.first { $0.role == .character("շ") }?.heldAlternatives, ["0"])
        XCTAssertNotNil(layout.languageMark)
        for (key, reference) in zip(layout.keys.filter { $0.id.row < 4 }, measured) {
            XCTAssertEqual(key.drawn.x, reference.drawn.x, accuracy: 0.01, "the extras move no letter")
        }
    }

    func testTheNumberPagesKeepHayatarsRowsOfTen() {
        let request = LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phone(on: Fixture.screen, keySize: .compact),
            settings: Fixture.settings(.iosArmenian), state: Fixture.state(page: .numbers), showsNextKeyboardKey: false)
        let phonetic = LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: request.metrics,
            settings: Fixture.settings(.phonetic), state: request.state, showsNextKeyboardKey: false)
        XCTAssertEqual(KeyboardLayout(request).keys, KeyboardLayout(phonetic).keys)
    }

    func testTheThirdRowSitsHalfAKeyOffTheRowsAroundIt() {
        let layout = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phone(on: Fixture.screen, keySize: .standard),
            settings: Fixture.settings(.iosArmenian), state: Fixture.state(), showsNextKeyboardKey: false))
        let firstOfRow = (0..<4).map { row in layout.keys.first { $0.id.row == row && $0.role != .shift }! }
        let column = firstOfRow[0].cell.width
        XCTAssertEqual(firstOfRow.map(\.cell.width), [column, column, column, column])
        XCTAssertEqual(firstOfRow[1].cell.x, firstOfRow[0].cell.x)
        XCTAssertEqual(firstOfRow[2].cell.x - firstOfRow[0].cell.x, column / 2, accuracy: 0.001)
        XCTAssertEqual(firstOfRow[3].cell.x - firstOfRow[0].cell.x, 2 * column, accuracy: 0.001)
    }

    // MARK: Across an iPad

    private func padRuns() throws -> [Reference.ArmenianRun] {
        try Reference.armenianRuns().filter { run in
            let shortSide = min(run.screen.width, run.screen.height)
            return shortSide >= 500 && shortSide < 1000
        }
    }

    private func padLayout(width: Double, colonKey: String? = "։") -> KeyboardLayout {
        KeyboardLayout(LayoutRequest(
            width: width, sideInset: 0, scale: 2, metrics: .padCompact(width: width), settings: Fixture.settings(.iosArmenian, colonKey: colonKey),
            state: Fixture.state(shift: .once), showsNextKeyboardKey: false, form: .pad))
    }

    func testEveryIPadUpToElevenInchesWasMeasuredBothWays() throws {
        XCTAssertEqual(Set(try padRuns().map(\.screen.width)), [756, 820, 834, 1158, 1180, 1210])
    }

    func testOnAnIPadTheFourUpperRowsAreDrawnWhereIOSArmenianDrawsThem() throws {
        for run in try padRuns() {
            let measured = try Reference.measuredKeys(run.folder, keyboard: "armenian", state: "keyboardType.default")
            let layout = padLayout(width: run.screen.width)
            let placed = layout.keys.filter { $0.id.row < 4 }
            XCTAssertEqual(placed.count, 45, run.name)
            let offset = measured[0].drawn.y - placed[0].drawn.y
            for (key, reference) in zip(placed, measured) {
                switch key.role {
                case .character(let text): XCTAssertEqual(text == "և" ? "եւ" : text, reference.name.lowercased(), run.name)
                case .shift: XCTAssertEqual(reference.name, "shift", run.name)
                case .delete: XCTAssertEqual(reference.name, "delete", run.name)
                case .returnKey: XCTAssertEqual(reference.name, "Return", run.name)
                default: XCTFail("\(key.role) above the bottom row on \(run.name)")
                }
                assertSameBox(key.drawn, reference.drawn, verticalOffset: offset, "\(run.name) \(reference.name)", accuracy: 0.01)
            }
            let bottomRow = layout.keys.filter { $0.id.row == 4 }
            let measuredBottomRow = Array(measured.dropFirst(45))
            XCTAssertEqual(bottomRow[0].drawn.x, measuredBottomRow[0].drawn.x, accuracy: 0.01, run.name)
            XCTAssertEqual(try XCTUnwrap(bottomRow.last).drawn.maxX, try XCTUnwrap(placed.last).drawn.maxX, accuracy: 0.01, run.name)
            for key in bottomRow {
                XCTAssertEqual(key.drawn.y + offset, measuredBottomRow[0].drawn.y, accuracy: 0.01, run.name)
                XCTAssertEqual(key.drawn.height, measuredBottomRow[0].drawn.height, accuracy: 0.01, run.name)
            }
        }
    }

    func testOnAnIPadTheCommaAndColonKeysAreHayatarsAndTheBottomRowHoldsItsOwnKeys() {
        var request = LayoutRequest(
            width: 820, sideInset: 0, scale: 2, metrics: .padCompact(width: 820), settings: Fixture.settings(.iosArmenian),
            state: Fixture.state(), showsNextKeyboardKey: true, form: .pad)
        request.settings.showsEmojiKey = true
        let layout = KeyboardLayout(request)
        let fourthRow = layout.keys.filter { $0.id.row == 3 }
        XCTAssertEqual(fourthRow.first?.role, .shift)
        XCTAssertEqual(fourthRow.last?.role, .shift)
        XCTAssertEqual(fourthRow.suffix(3).prefix(2).map(\.role), [.character(","), .character("։")])
        XCTAssertEqual(fourthRow.suffix(3).first?.heldAlternatives, Fixture.settings().commaAlternatives)
        XCTAssertEqual(
            layout.keys.filter { $0.id.row == 4 }.map(\.role),
            [.emojiPanel, .pageSwitch(.numbers), .nextKeyboard, .space, .pageSwitch(.numbers)])
        XCTAssertEqual(layout.keys.filter { $0.role == .returnKey }.map(\.id.row), [2])
        XCTAssertEqual(layout.keys.filter { $0.role == .delete }.map(\.id.row), [0])
        XCTAssertEqual(layout.keys.first { $0.role == .character("է") }?.hint, "1")
        XCTAssertNotNil(layout.languageMark)
        XCTAssertEqual(Set(layout.keys.map(\.id)).count, layout.keys.count)
    }

    func testOnAnIPadWithoutAColonKeyTheRightShiftTakesItsRoom() throws {
        let with = padLayout(width: 820).keys.filter { $0.id.row == 3 }
        let without = padLayout(width: 820, colonKey: nil).keys.filter { $0.id.row == 3 }
        XCTAssertEqual(without.count, with.count - 1)
        XCTAssertEqual(try XCTUnwrap(without.last).cell.x, try XCTUnwrap(with.last).cell.x - with[1].cell.width, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(without.last).cell.maxX, try XCTUnwrap(with.last).cell.maxX, accuracy: 0.001)
    }

    func testOnAnIPadAnEmailFieldGetsItsTwoKeysAndEveryPointOfTheRowsBelongsToAKey() {
        var request = LayoutRequest(
            width: 834, sideInset: 0, scale: 2, metrics: .padCompact(width: 834), settings: Fixture.settings(.iosArmenian),
            state: Fixture.state(), showsNextKeyboardKey: false, form: .pad)
        request.state.keyboardKind = .emailAddress
        let layout = KeyboardLayout(request)
        XCTAssertEqual(
            layout.keys.filter { $0.id.row == 4 }.map(\.role),
            [.pageSwitch(.numbers), .space, .character("@"), .character("."), .pageSwitch(.numbers)])
        for y in stride(from: layout.keys[0].cell.y, to: layout.height, by: 3) {
            for x in stride(from: 0.0, to: 834, by: 3) { XCTAssertNotNil(layout.key(atX: x, y: y), "\(x), \(y)") }
        }
    }

    func testAnIPadsFloatingKeyboardAndItsOtherLayoutsAndPagesKeepThePhonesRows() {
        func keys(_ letterLayout: LetterLayout, page: KeyboardPage, form: KeyboardForm) -> [PlacedKey] {
            KeyboardLayout(LayoutRequest(
                width: 820, sideInset: 0, scale: 2, metrics: .padCompact(width: 820), settings: Fixture.settings(letterLayout),
                state: Fixture.state(page: page), showsNextKeyboardKey: false, form: form)).keys
        }
        XCTAssertNotEqual(keys(.iosArmenian, page: .letters, form: .pad), keys(.iosArmenian, page: .letters, form: .phone))
        XCTAssertEqual(keys(.iosArmenian, page: .letters, form: .floating), keys(.iosArmenian, page: .letters, form: .phone))
        XCTAssertEqual(keys(.iosArmenian, page: .numbers, form: .pad), keys(.iosArmenian, page: .numbers, form: .phone))
        XCTAssertEqual(keys(.phonetic, page: .letters, form: .pad), keys(.phonetic, page: .letters, form: .phone))
    }

    func testOnlyAKeyboardAcrossAnIPadWithCompactKeysTakesTheIPadsSpacing() {
        let tablet = DeviceScreen(width: 820, height: 1180)
        XCTAssertEqual(KeyboardForm(onPad: true, keyboardWidth: 820), .pad)
        XCTAssertEqual(KeyboardForm(onPad: true, keyboardWidth: 500), .pad)
        XCTAssertEqual(KeyboardForm(onPad: true, keyboardWidth: 499), .floating)
        XCTAssertEqual(KeyboardForm(onPad: false, keyboardWidth: 874), .phone)
        func spacing(_ form: KeyboardForm, width: Double, on screen: DeviceScreen, _ keySize: KeySize) -> KeySpacing {
            KeySpacing(of: form, keyboardWidth: width, on: screen, keySize: keySize, safeAreaSideInset: 7)
        }
        XCTAssertEqual(spacing(.pad, width: 820, on: tablet, .compact).metrics, .padCompact(width: 820))
        XCTAssertEqual(spacing(.pad, width: 820, on: tablet, .compact).sideInset, 7)
        XCTAssertEqual(spacing(.pad, width: 820, on: tablet, .standard).metrics, .phonePortrait)
        XCTAssertEqual(spacing(.phone, width: 402, on: Fixture.screen, .compact).metrics, .phoneCompact(on: Fixture.screen))
        XCTAssertEqual(spacing(.phone, width: 402, on: Fixture.screen, .standard).sideInset, 7)
    }

    /// The regression a review found: the phone's rule for a keyboard on its side, fed an iPad's screen, put two
    /// thirds of the keys outside the view.
    func testTheKeyboardAnIPadFloatsIsAnUprightPhonesHoweverTheIPadIsHeld() {
        for tablet in [DeviceScreen(width: 820, height: 1180), DeviceScreen(width: 1180, height: 820)] {
            for keySize in KeySize.allCases {
                let spacing = KeySpacing(of: .floating, keyboardWidth: 320, on: tablet, keySize: keySize, safeAreaSideInset: 0)
                XCTAssertEqual(spacing.sideInset, 0)
                XCTAssertEqual(spacing.metrics, keySize == .compact ? .phoneCompact(on: DeviceScreen(width: 390, height: 844)) : .phonePortrait)
                let layout = KeyboardLayout(LayoutRequest(
                    width: 320, sideInset: spacing.sideInset, scale: 2, metrics: spacing.metrics, settings: Fixture.settings(.iosArmenian),
                    state: Fixture.state(), showsNextKeyboardKey: true, form: .floating))
                XCTAssertEqual(layout.keys.filter { $0.id.row == 3 }.first?.role, .shift)
                XCTAssertEqual(layout.keys.filter { $0.id.row == 3 }.last?.role, .delete, "a phone's rows")
                for key in layout.keys {
                    XCTAssertGreaterThanOrEqual(key.drawn.x, 0, "\(tablet) \(keySize)")
                    XCTAssertLessThanOrEqual(key.drawn.maxX, 320, "\(tablet) \(keySize)")
                }
            }
        }
    }

    func testCompactGlyphsAreIOSArmeniansAndStandardOnesKeepTheirSizes() {
        XCTAssertEqual(KeyMetrics.phonePortrait.glyphSizes, GlyphSizes(letter: 23, symbol: 18, label: 16))
        let onItsSide = KeyMetrics.phoneLandscape.glyphSizes
        XCTAssertEqual(onItsSide.letter, 23 * 0.82, accuracy: 0.001)
        XCTAssertEqual(onItsSide.symbol, 18 * 0.82, accuracy: 0.001)
        XCTAssertEqual(onItsSide.label, 16 * 0.82, accuracy: 0.001)
        XCTAssertEqual(GlyphSizes.ofStandardKeys(height: 37).letter, 23 * 37 / 43, accuracy: 0.001)
        for screen in [Fixture.screen, DeviceScreen(width: 440, height: 956), DeviceScreen(width: 375, height: 667)] {
            XCTAssertEqual(KeyMetrics.phoneCompact(on: screen).glyphSizes, GlyphSizes(letter: 21.7, symbol: 19, label: 17.3), "\(screen)")
        }
        XCTAssertEqual(KeyMetrics.phoneCompact(on: Fixture.screenOnItsSide).glyphSizes, GlyphSizes(letter: 16, symbol: 17.7, label: 15))
        XCTAssertEqual(KeyMetrics.padCompact(width: 820).glyphSizes, KeyMetrics.phoneCompact(on: Fixture.screen).glyphSizes)
        XCTAssertEqual(KeyMetrics.padCompact(width: 1180).glyphSizes, GlyphSizes(letter: 26.5, symbol: 21.4, label: 21))
        XCTAssertEqual(GlyphSizes(letter: 20, symbol: 10, label: 8).scaled(by: 1.5), GlyphSizes(letter: 30, symbol: 15, label: 12))
        let layout = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phoneCompact(on: Fixture.screen), settings: Fixture.settings(.iosArmenian),
            state: Fixture.state(), showsNextKeyboardKey: false))
        XCTAssertEqual(layout.glyphSizes, KeyMetrics.phoneCompact(on: Fixture.screen).glyphSizes)
    }

    func testOnAnIPadHintsFollowTheirSettingAsOnAPhone() {
        var request = LayoutRequest(
            width: 820, sideInset: 0, scale: 2, metrics: .padCompact(width: 820), settings: Fixture.settings(.iosArmenian),
            state: Fixture.state(), showsNextKeyboardKey: false, form: .pad)
        request.settings.showsHints = false
        let layout = KeyboardLayout(request)
        XCTAssertTrue(layout.keys.allSatisfy { $0.hint == nil })
        XCTAssertEqual(layout.keys.first { $0.role == .character("է") }?.heldAlternatives, ["1"])
    }

    func testAnIPadWidthNeverMeasuredTakesTheNearestMeasuredSpacing() {
        XCTAssertEqual(KeyMetrics.padCompact(width: 810), .padCompact(width: 820))
        XCTAssertEqual(KeyMetrics.padCompact(width: 600), .padCompact(width: 756))
        XCTAssertEqual(KeyMetrics.padCompact(width: 1400), .padCompact(width: 1210))
    }
}
