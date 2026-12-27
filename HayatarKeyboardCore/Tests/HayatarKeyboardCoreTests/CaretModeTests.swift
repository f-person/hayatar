import XCTest
@testable import HayatarKeyboardCore

private extension Typist {
    init(before: String, after: String = "", selected: String = "", field: FieldTraits = FieldTraits()) {
        self.init(Reference.InputState(field: field, document: DocumentContext(beforeCaret: before, selected: selected, afterCaret: after)))
    }

    /// Presses the space bar and lets the timer it asked for run out.
    mutating func holdSpaceUntilTheKeysBlank() {
        let delay = send(.pressed(.space)).timerAfter!
        time += delay
        send(.timerFired)
    }

    /// Moves the finger to `x` points right of where it went down, slowly enough to move the caret point for point.
    @discardableResult
    mutating func drag(toX x: Double, y: Double = 0, taking seconds: Double = 10) -> KeyOutcome {
        time += seconds
        return send(.dragged(to: FingerPoint(x: x, y: y)))
    }

    mutating func lift(_ role: KeyRole = .space) -> KeyOutcome {
        time += 0.05
        return send(.released(role))
    }

    var surface: KeyboardSurface { session.state.surface }
}

final class CaretModeTests: XCTestCase {
    private let letter = CaretModeMetrics.pointsPerCharacter

    func testSpaceLiftedBeforeTheDelayTypesASpace() {
        var typist = Typist(before: "ա")
        XCTAssertEqual(typist.send(.pressed(.space)).timerAfter, TypingTiming.caretModeHoldDelay)
        typist.time += TypingTiming.caretModeHoldDelay - 0.01
        XCTAssertEqual(typist.lift().edits, [.insert(" ")])
        XCTAssertEqual(typist.surface, .keys)
    }

    func testHeldSpaceBlanksTheKeysAndLiftingWithoutMovingTypesNothing() {
        var typist = Typist(before: "ա")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.surface, .caretTrackpad)
        let outcome = typist.lift()
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(typist.document.text, "ա")
    }

    func testKeysStayBlankForAMomentAfterAStillLift() {
        var typist = Typist(before: "ա")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.lift().timerAfter, TypingTiming.caretModeStayAfterStillLift)
        XCTAssertEqual(typist.surface, .caretTrackpad)
        typist.time += TypingTiming.caretModeStayAfterStillLift
        typist.send(.timerFired)
        XCTAssertEqual(typist.surface, .keys)
    }

    func testKeysReturnAtOnceAfterTheFingerMoved() {
        var typist = Typist(before: "աբգդ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: -3 * letter)
        let outcome = typist.lift()
        XCTAssertNil(outcome.timerAfter)
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(typist.surface, .keys)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", afterCaret: "բգդ"))
    }

    func testKeysStayBlankAfterAFingerThatBarelyMoved() {
        var typist = Typist(before: "աբգ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: -3)
        typist.drag(toX: 0, y: -3)
        XCTAssertEqual(typist.lift().timerAfter, TypingTiming.caretModeStayAfterStillLift)
        XCTAssertEqual(typist.surface, .caretTrackpad)
    }

    func testKeysReturnAtOnceAfterVerticalTravelToo() {
        var typist = Typist(before: "աբգ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: 0, y: -60)
        XCTAssertNil(typist.lift().timerAfter)
        XCTAssertEqual(typist.surface, .keys)
    }

    func testSlowTravelMovesTheCaretOneLetterPerLetterWidth() {
        var typist = Typist(before: "աբգդ", after: "եզ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.drag(toX: -3 * letter).edits, [.moveCaret(by: -3)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", afterCaret: "բգդեզ"))
        XCTAssertEqual(typist.drag(toX: 2 * letter).edits, [.moveCaret(by: 5)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգդեզ"))
    }

    func testTheCaretStepsWhenTheFingerIsHalfALetterOn() {
        var typist = Typist(before: "աբգ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.drag(toX: -0.4 * letter).edits, [])
        XCTAssertEqual(typist.drag(toX: -0.6 * letter).edits, [.moveCaret(by: -1)])
        XCTAssertEqual(typist.drag(toX: -1.4 * letter).edits, [])
    }

    func testTravelBeforeTheKeysBlankIsNotCounted() {
        var typist = Typist(before: "աբգդ")
        typist.send(.pressed(.space))
        typist.time += 0.2
        let drifting = typist.send(.dragged(to: FingerPoint(x: -5, y: 0)))
        XCTAssertEqual(drifting.timerAfter!, TypingTiming.caretModeHoldDelay - 0.2, accuracy: 1e-9)
        typist.time += drifting.timerAfter!
        typist.send(.timerFired)
        XCTAssertEqual(typist.surface, .caretTrackpad)
        XCTAssertEqual(typist.drag(toX: -5 - 2 * letter).edits, [.moveCaret(by: -2)])
    }

    func testAFingerFarFromItsPressWhenTheDelayPassesTypesASpace() {
        var typist = Typist(before: "ա")
        typist.send(.pressed(.space))
        typist.time += 0.2
        let sliding = typist.send(.dragged(to: FingerPoint(x: CaretModeMetrics.travelAllowedBeforeStart + 1, y: 0)))
        typist.time += sliding.timerAfter!
        typist.send(.timerFired)
        XCTAssertEqual(typist.surface, .keys)
        typist.time += 1
        XCTAssertEqual(typist.lift().edits, [.insert(" ")])
    }

    func testAFingerExactlyAtTheAllowedTravelStillBlanksTheKeys() {
        var typist = Typist(before: "ա")
        typist.send(.pressed(.space))
        typist.time += 0.2
        let sliding = typist.send(.dragged(to: FingerPoint(x: 0, y: -CaretModeMetrics.travelAllowedBeforeStart)))
        typist.time += sliding.timerAfter!
        typist.send(.timerFired)
        XCTAssertEqual(typist.surface, .caretTrackpad)
    }

    func testAFingerThatCameBackBeforeTheDelayBlanksTheKeys() {
        var typist = Typist(before: "ա")
        typist.send(.pressed(.space))
        typist.time += 0.1
        typist.send(.dragged(to: FingerPoint(x: 30, y: 0)))
        typist.time += 0.1
        let back = typist.send(.dragged(to: FingerPoint(x: 4, y: 0)))
        typist.time += back.timerAfter!
        typist.send(.timerFired)
        XCTAssertEqual(typist.surface, .caretTrackpad)
    }

    func testADragAfterTheDelayHasPassedAsksForNoTimer() {
        var typist = Typist(before: "ա")
        typist.send(.pressed(.space))
        typist.time += TypingTiming.caretModeHoldDelay + 0.01
        XCTAssertNil(typist.send(.dragged(to: FingerPoint(x: 1, y: 0))).timerAfter)
    }

    func testVerticalTravelMovesNothing() {
        var typist = Typist(before: "առաջին\nերկրորդ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.drag(toX: 0, y: -60).edits, [])
        XCTAssertEqual(typist.drag(toX: -letter, y: -300).edits, [.moveCaret(by: -1)])
    }

    func testFastTravelMovesTheCaretFurtherThanTheFinger() {
        var slow = Typist(before: String(repeating: "ա", count: 40))
        slow.holdSpaceUntilTheKeysBlank()
        slow.drag(toX: -62, taking: 2)
        var fast = Typist(before: String(repeating: "ա", count: 40))
        fast.holdSpaceUntilTheKeysBlank()
        fast.drag(toX: -62, taking: 0.25)
        XCTAssertEqual(slow.document.afterCaret.count, 8)
        XCTAssertEqual(fast.document.afterCaret.count, 13)
    }

    func testGainFollowsTheSpeedsMeasuredOnIOS() {
        XCTAssertEqual(CaretModeMetrics.gain(atSpeed: 30), 1)
        XCTAssertEqual(CaretModeMetrics.gain(atSpeed: 90), 1)
        XCTAssertEqual(CaretModeMetrics.gain(atSpeed: 180), 1.55, accuracy: 1e-9)
        XCTAssertEqual(CaretModeMetrics.gain(atSpeed: 210), 1.625, accuracy: 1e-9)
        XCTAssertEqual(CaretModeMetrics.gain(atSpeed: 5000), 2.4)
    }

    func testMovingPastTheStartStopsThereAndTurningBackMovesAtOnce() {
        var typist = Typist(before: "աբ", after: "գ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: -10 * letter)
        XCTAssertEqual(typist.document, DocumentContext(afterCaret: "աբգ"))
        typist.drag(toX: -9 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", afterCaret: "բգ"))
    }

    func testMovingPastTheEndStopsThereAndTurningBackMovesAtOnce() {
        var typist = Typist(before: "ա", after: "բգ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: 10 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգ"))
        typist.drag(toX: 9 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", afterCaret: "գ"))
    }

    func testTheCaretIsStillAskedToMoveWhereTheFieldShowsNoTextBeforeIt() {
        var typist = Typist(before: "", after: "երկրորդ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.drag(toX: -2 * letter).edits, [.moveCaret(by: -2)])
    }

    func testASecondFingerIsIgnoredWhileTheCaretMoves() {
        var typist = Typist(before: "աբգ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.send(.pressed(.character("դ"))), KeyOutcome())
        XCTAssertEqual(typist.send(.pressed(.delete)), KeyOutcome())
        XCTAssertEqual(typist.surface, .caretTrackpad)
        XCTAssertEqual(typist.drag(toX: -letter).edits, [.moveCaret(by: -1)])
        XCTAssertEqual(typist.document.text, "աբգ")
    }

    func testAFingerThatComesDownWhileTheKeysStayBlankMovesTheCaretAndTypesNothing() {
        var typist = Typist(before: "աբգդեզէ")
        typist.holdSpaceUntilTheKeysBlank()
        _ = typist.lift()
        typist.time += 0.2
        XCTAssertEqual(typist.send(.pressed(.character("դ"))), KeyOutcome())
        XCTAssertEqual(typist.surface, .caretTrackpad)
        XCTAssertTrue(typist.session.followsFingerTravel)
        XCTAssertEqual(typist.drag(toX: -3 * letter).edits, [.moveCaret(by: -3)])
        XCTAssertEqual(typist.lift(.character("դ")).edits, [])
        XCTAssertEqual(typist.surface, .keys)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգդ", afterCaret: "եզէ"))
    }

    func testATapWhileTheKeysStayBlankKeepsThemBlankThatMuchLonger() {
        var typist = Typist(before: "ա")
        typist.holdSpaceUntilTheKeysBlank()
        _ = typist.lift()
        typist.time += 0.2
        typist.send(.pressed(.character("դ")))
        XCTAssertEqual(typist.lift(.character("դ")).timerAfter, TypingTiming.caretModeStayAfterStillLift)
        XCTAssertEqual(typist.document.text, "ա")
    }

    func testKeysTypeAgainOnceTheyAreBack() {
        var typist = Typist(before: "ա", field: FieldTraits(autocapitalization: .none))
        typist.holdSpaceUntilTheKeysBlank()
        _ = typist.lift()
        typist.time += TypingTiming.caretModeStayAfterStillLift
        typist.send(.timerFired)
        typist.perform("type:բ")
        XCTAssertEqual(typist.document.text, "աբ")
    }

    func testDoubleSpaceRuleDoesNotFireAfterCaretMode() {
        var typist = Typist(before: "Բարի")
        typist.tap(.space, pauseAfter: 0.05)
        typist.holdSpaceUntilTheKeysBlank()
        _ = typist.lift()
        typist.send(.timerFired)
        XCTAssertLessThan(typist.time, 0.05 + TypingTiming.sentenceEndDoubleTapInterval)
        typist.tap(.space)
        XCTAssertEqual(typist.document.text, "Բարի  ")
    }

    func testDoubleSpaceStillEndsASentenceAfterTheCaretWasMoved() {
        var typist = Typist(before: "Բարի", after: " օր")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: 3 * letter)
        _ = typist.lift()
        typist.perform("doubletap:space")
        XCTAssertEqual(typist.document.text, "Բարի օր։ ")
    }

    func testSlidingOntoSpaceAndLiftingStillTypesASpace() {
        var typist = Typist(before: "ա", field: FieldTraits(autocapitalization: .none))
        typist.send(.pressed(.character("բ")))
        typist.send(.slidOnto(.space))
        XCTAssertEqual(typist.lift().edits, [.insert(" ")])
    }

    func testSlidingOffSpaceBeforeTheDelayCallsCaretModeOff() {
        var typist = Typist(before: "ա", field: FieldTraits(autocapitalization: .none))
        typist.send(.pressed(.space))
        XCTAssertNil(typist.send(.slidOnto(.character("բ"))).timerAfter)
        XCTAssertFalse(typist.session.followsFingerTravel)
        XCTAssertEqual(typist.send(.timerFired), KeyOutcome())
        XCTAssertEqual(typist.surface, .keys)
    }

    func testCancelledTouchEndsCaretModeAsALiftDoes() {
        var typist = Typist(before: "աբգդ")
        typist.holdSpaceUntilTheKeysBlank()
        typist.drag(toX: -3 * letter)
        XCTAssertEqual(typist.send(.cancelled).edits, [])
        XCTAssertEqual(typist.surface, .keys)
        XCTAssertEqual(typist.document.text, "աբգդ")
    }

    func testMovingTheCaretBehindASentenceEndBringsCapitals() {
        var typist = Typist(before: "Բարև։ ", after: "ձեզ")
        typist.holdSpaceUntilTheKeysBlank()
        XCTAssertEqual(typist.session.shift, .once)
        typist.drag(toX: 2 * letter)
        XCTAssertEqual(typist.session.shift, .off)
        typist.drag(toX: 0)
        XCTAssertEqual(typist.session.shift, .once)
    }

    func testCaretMoveStartsFromTheStartOfASelection() {
        let document = DocumentContext(beforeCaret: "Hello ", selected: "world", afterCaret: " again")
        XCTAssertEqual(document.applying([.moveCaret(by: -2)]), DocumentContext(beforeCaret: "Hell", afterCaret: "o world again"))
        XCTAssertEqual(document.applying([.moveCaret(by: 2)]), DocumentContext(beforeCaret: "Hello wo", afterCaret: "rld again"))
    }

    func testCaretMovesAreCountedInUTF16UnitsForTheField() {
        let document = DocumentContext(beforeCaret: "Nice 👍🏽", afterCaret: "👍🏽ա")
        XCTAssertEqual(document.utf16Offset(forCaretMoveBy: -1), -4)
        XCTAssertEqual(document.utf16Offset(forCaretMoveBy: -2), -5)
        XCTAssertEqual(document.utf16Offset(forCaretMoveBy: 2), 5)
        XCTAssertEqual(document.utf16Offset(forCaretMoveBy: -9), -12)
        XCTAssertEqual(document.utf16Offset(forCaretMoveBy: 4), 7)
        let selecting = DocumentContext(beforeCaret: "ա", selected: "բ", afterCaret: "👍🏽")
        XCTAssertEqual(selecting.utf16Offset(forCaretMoveBy: 1), 0)
        XCTAssertEqual(selecting.utf16Offset(forCaretMoveBy: 2), 4)
        XCTAssertEqual(selecting.utf16Offset(forCaretMoveBy: -1), -2)
    }

    func testHeldDeleteStillRepeatsThroughTheSharedTimer() {
        var typist = Typist(before: "աբգ")
        XCTAssertFalse(typist.session.followsFingerTravel)
        typist.perform("hold:delete:0.75")
        XCTAssertEqual(typist.document.text, "")
    }
}
