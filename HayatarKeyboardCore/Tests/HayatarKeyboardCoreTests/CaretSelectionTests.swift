import XCTest
@testable import HayatarKeyboardCore

private extension Typist {
    /// Holds the space bar until the keys blank, then moves to `x` and brings a second finger down.
    mutating func startSelecting(atX x: Double = 0) {
        holdSpaceUntilTheKeysBlank()
        if x != 0 {
            drag(toX: x)
        }
        send(.anotherFingerPressed)
    }
}

/// Selecting in caret mode as recorded on iOS 27.2 by `tool/measure_caret_selection.sh`.
final class CaretSelectionTests: XCTestCase {
    private let letter = CaretModeMetrics.pointsPerCharacter

    func testTravelAfterASecondFingerSelectsBackFromTheCaret() {
        var typist = Typist(before: "աբգդե", after: "զէ")
        typist.startSelecting(atX: -letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգդ", afterCaret: "եզէ"))
        XCTAssertEqual(typist.drag(toX: -3 * letter).edits, [.extendSelection(by: -2)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", selected: "գդ", afterCaret: "եզէ"))
    }

    func testTravelTowardsTheEndSelectsOnFromTheCaret() {
        var typist = Typist(before: "աբ", after: "գդեզ")
        typist.startSelecting()
        XCTAssertEqual(typist.drag(toX: 3 * letter).edits, [.extendSelection(by: 3)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", selected: "գդե", afterCaret: "զ"))
    }

    func testASecondFingerBeforeAnyTravelSelectsFromWhereTheCaretWas() {
        var typist = Typist(before: "աբգ")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", selected: "բգ"))
    }

    func testTravelBackOverTheSelectionTakesNothingOut() {
        var typist = Typist(before: "աբգդե", after: "զէը")
        typist.startSelecting()
        typist.drag(toX: -3 * letter)
        XCTAssertEqual(typist.drag(toX: -letter).edits, [])
        XCTAssertEqual(typist.drag(toX: 0).edits, [])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", selected: "գդե", afterCaret: "զէը"))
    }

    func testTravelPastWhereSelectingStartedWidensTheOtherEnd() {
        var typist = Typist(before: "աբգդե", after: "զէը")
        typist.startSelecting()
        typist.drag(toX: -3 * letter)
        XCTAssertEqual(typist.drag(toX: 2 * letter).edits, [.extendSelection(by: 2)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", selected: "գդեզէ", afterCaret: "ը"))
    }

    func testTheSelectionGrowsAgainOnlyPastTheFurthestTheCaretHasBeen() {
        var typist = Typist(before: "աբգդեզ")
        typist.startSelecting()
        typist.drag(toX: -3 * letter)
        typist.drag(toX: -letter)
        XCTAssertEqual(typist.drag(toX: -3 * letter).edits, [])
        XCTAssertEqual(typist.drag(toX: -4 * letter).edits, [.extendSelection(by: -1)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", selected: "գդեզ"))
    }

    func testASecondFingerWithoutTravelSelectsNothing() {
        var typist = Typist(before: "աբգ")
        typist.startSelecting(atX: -letter)
        let outcome = typist.lift()
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", afterCaret: "գ"))
    }

    func testFurtherFingersChangeNothing() {
        var typist = Typist(before: "աբգդեզ")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        XCTAssertEqual(typist.send(.anotherFingerPressed), KeyOutcome())
        XCTAssertEqual(typist.send(.anotherFingerPressed), KeyOutcome())
        typist.drag(toX: -3 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգ", selected: "դեզ"))
    }

    func testASecondFingerOutsideCaretModeDoesNothing() {
        var typist = Typist(before: "աբ")
        XCTAssertEqual(typist.send(.anotherFingerPressed), KeyOutcome())
        typist.send(.pressed(.space))
        XCTAssertEqual(typist.send(.anotherFingerPressed).edits, [])
        XCTAssertEqual(typist.surface, .keys)
    }

    func testTheSelectionStopsAtTheStartOfTheTextAndTurningBackCountsFromThere() {
        var typist = Typist(before: "աբ", after: "գդ")
        typist.startSelecting()
        XCTAssertEqual(typist.drag(toX: -10 * letter).edits, [.extendSelection(by: -2)])
        XCTAssertEqual(typist.drag(toX: -20 * letter).edits, [])
        XCTAssertEqual(typist.drag(toX: -17 * letter).edits, [.extendSelection(by: 1)])
        XCTAssertEqual(typist.document, DocumentContext(selected: "աբգ", afterCaret: "դ"))
    }

    func testTheSelectionStopsAtTheEndOfTheText() {
        var typist = Typist(before: "ա", after: "բգ")
        typist.startSelecting()
        XCTAssertEqual(typist.drag(toX: 10 * letter).edits, [.extendSelection(by: 2)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", selected: "բգ"))
    }

    func testTheSelectionStaysWhenTheFingerLiftsAndTheKeysReturn() {
        var typist = Typist(before: "աբգդ")
        typist.startSelecting()
        typist.drag(toX: -3 * letter)
        let outcome = typist.lift()
        XCTAssertEqual(outcome.edits, [])
        XCTAssertNil(outcome.timerAfter)
        XCTAssertEqual(typist.surface, .keys)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ա", selected: "բգդ"))
    }

    func testTypingReplacesTheSelection() {
        var typist = Typist(before: "աբգդ")
        typist.startSelecting()
        typist.drag(toX: -3 * letter)
        _ = typist.lift()
        typist.tap(.character("ե"))
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աե"))
    }

    func testDeleteTakesTheSelectionOutOfItsMarkedText() {
        var typist = Typist(before: "աբգդ", after: "ե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteMarkedSelection])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", afterCaret: "ե"))
    }

    func testDeleteTakesTheSpaceBeforeASelectedWordAsAFieldDoes() {
        var typist = Typist(before: "մեկ երկու", after: " երեք")
        typist.startSelecting()
        typist.drag(toX: -5 * letter)
        _ = typist.lift()
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteMarkedSelection, .deleteBackward(1)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "մեկ", afterCaret: " երեք"))
    }

    func testHoldingSpaceAgainTypesTheMarkedSelectionBackAndPutsTheCaretAtItsStart() {
        var typist = Typist(before: "աբգդ", after: "ե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        typist.time += 2
        let delay = typist.send(.pressed(.space)).timerAfter!
        typist.time += delay
        XCTAssertEqual(typist.send(.timerFired).edits, [.insert("գդ"), .moveCaret(by: -2)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբ", afterCaret: "գդե"))
        XCTAssertEqual(typist.drag(toX: -letter).edits, [.moveCaret(by: -1)])
    }

    func testASelectionTheFieldMadeGivesWayToACaretAtItsStartWhenTheKeysBlank() {
        var typist = Typist(before: "Hello ", after: " again", selected: "world")
        let delay = typist.send(.pressed(.space)).timerAfter!
        typist.time += delay
        XCTAssertEqual(typist.send(.timerFired).edits, [.moveCaret(by: 0)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "Hello ", afterCaret: "world again"))
    }

    func testASelectionChangedInTheFieldIsNoLongerTakenForMarkedText() {
        var typist = Typist(before: "աբգդ", after: "ե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        typist.document = DocumentContext(beforeCaret: "ա", selected: "բգդ", afterCaret: "ե")
        typist.session.contextChanged(typist.document)
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteBackward(1)])
    }

    func testTheSameTextSelectedElsewhereInTheFieldIsNotTakenForMarkedText() {
        var typist = Typist(before: "գդ աբգդ", after: "ե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        typist.document = DocumentContext(selected: "գդ", afterCaret: " աբգդե")
        typist.session.contextChanged(typist.document)
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteBackward(1)])
    }

    func testAFieldShowingMoreOfTheTextAroundTheSelectionStillHoldsItAsMarkedText() {
        var typist = Typist(before: "աբգդ", after: "ե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        typist.document = DocumentContext(beforeCaret: "Մեկ։ աբ", selected: "գդ", afterCaret: "ե զ")
        typist.session.contextChanged(typist.document)
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteMarkedSelection])
    }

    func testHeldDeleteGoesOnThroughTheTextAfterTheSelectionIsGone() {
        var typist = Typist(before: "աբգդե")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        _ = typist.lift()
        typist.time += 2
        typist.hold(.delete, seconds: 0.75)
        XCTAssertEqual(typist.document, DocumentContext())
    }

    func testAFingerThatComesDownWhileTheKeysStayBlankDropsTheSelectionForACaret() {
        var typist = Typist(before: "աբգդ")
        typist.startSelecting()
        typist.drag(toX: -letter)
        _ = typist.lift()
        XCTAssertEqual(typist.surface, .caretTrackpad)
        typist.time += 0.2
        XCTAssertEqual(typist.send(.pressed(.character("դ"))).edits, [.insert("դ"), .moveCaret(by: -1)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "աբգ", afterCaret: "դ"))
    }

    func testSelectingCountsWholeEmoji() {
        var typist = Typist(before: "Nice 👍🏽")
        typist.startSelecting()
        typist.drag(toX: -2 * letter)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "Nice", selected: " 👍🏽"))
    }

    func testExtendingASelectionKeepsToTheTextThereIs() {
        let document = DocumentContext(beforeCaret: "աբ", selected: "գ", afterCaret: "դե")
        XCTAssertEqual(document.applying([.extendSelection(by: -5)]), DocumentContext(selected: "աբգ", afterCaret: "դե"))
        XCTAssertEqual(document.applying([.extendSelection(by: 1)]), DocumentContext(beforeCaret: "աբ", selected: "գդ", afterCaret: "ե"))
        XCTAssertEqual(document.applying([.extendSelection(by: 9)]), DocumentContext(beforeCaret: "աբ", selected: "գդե"))
    }

    func testDeletingAMarkedSelectionLeavesTheSpacesAroundIt() {
        let document = DocumentContext(beforeCaret: "մեկ ", selected: "երկու", afterCaret: " երեք")
        XCTAssertEqual(document.applying([.deleteMarkedSelection]), DocumentContext(beforeCaret: "մեկ ", afterCaret: " երեք"))
        XCTAssertEqual(document.applying([.deleteBackward(1)]), DocumentContext(beforeCaret: "մեկ", afterCaret: " երեք"))
    }
}
