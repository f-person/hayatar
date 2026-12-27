import XCTest
@testable import HayatarKeyboardCore

extension KeyEvent {
    /// A press where the test does not care where on the keyboard the finger is.
    static func pressed(_ role: KeyRole) -> KeyEvent { .pressed(role, at: .zero) }
}

struct Typist {
    var session: TypingSession
    var document: DocumentContext
    var time = 0.0

    init(_ state: Reference.InputState) {
        document = state.document
        session = TypingSession(field: state.field, context: state.document)
    }

    @discardableResult
    mutating func send(_ event: KeyEvent) -> KeyOutcome {
        let outcome = session.handle(event, at: time, context: document)
        document = document.applying(outcome.edits)
        return outcome
    }

    mutating func tap(_ role: KeyRole, pauseAfter: Double = 1) {
        send(.pressed(role))
        time += 0.05
        send(.released(role))
        time += pauseAfter
    }

    mutating func hold(_ role: KeyRole, seconds: Double) {
        let start = time
        var timerAfter = send(.pressed(role)).timerAfter
        while let delay = timerAfter, time + delay < start + seconds - 1e-9 {
            time += delay
            timerAfter = send(.timerFired).timerAfter
        }
        time = start + seconds
        send(.released(role))
        time += 0.5
    }

    func role(named name: String) -> KeyRole {
        switch name {
        case "space": return .space
        case "shift": return .shift
        case "delete": return .delete
        case "return": return .returnKey
        case "more": return .pageSwitch(session.page == .letters ? .numbers : .letters)
        default: return .character(name.lowercased())
        }
    }

    /// Steps as tool/keyboard_scenarios.tsv writes them.
    mutating func perform(_ step: String) {
        let parts = step.split(separator: ":", maxSplits: 2).map(String.init)
        switch parts[0] {
        case "observe": break
        case "tap": tap(role(named: parts[1]))
        case "doubletap":
            tap(role(named: parts[1]), pauseAfter: 0.1)
            tap(role(named: parts[1]))
        case "hold": hold(role(named: parts[1]), seconds: Double(parts[2])!)
        case "type": parts[1].forEach { tap(role(named: String($0))) }
        case "wait": time += Double(parts[1])!
        default: XCTFail("unknown step \(step)")
        }
    }

    var pageName: String {
        guard session.page == .letters else { return "other" }
        return session.shift == .off ? "lowercase" : "uppercase"
    }
}

extension Typist {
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

final class TypingScenarioTests: XCTestCase {
    /// Where the new keyboard is meant to differ from what was recorded on iOS: step, page, text.
    private let intendedResults: [String: [(page: String, text: String)]] = [
        "capsLockStaysUntilShift": [("uppercase", ""), ("uppercase", "ԱԲ"), ("lowercase", "ԱԲ"), ("lowercase", "ԱԲգ")],
    ]

    func testEveryRecordedScenarioEndsAsOnIOS() throws {
        let states = try Reference.inputStates()
        let scenarios = try Reference.rows(Reference.repository.appendingPathComponent("tool/keyboard_scenarios.tsv"))
        XCTAssertEqual(scenarios.count, 19)
        for scenario in scenarios {
            let name = scenario[0]
            var typist = Typist(try XCTUnwrap(states[scenario[1]], scenario[1]))
            let recorded = try Reference.rows(Reference.phone.appendingPathComponent("armenian/\(name)/steps.tsv"))
            let steps = scenario[2].split(separator: " ").map(String.init)
            XCTAssertEqual(steps.count, recorded.count, name)
            for (index, step) in steps.enumerated() {
                typist.perform(step)
                let expectedPage = intendedResults[name]?[index].page ?? recorded[index][2]
                let expectedText = intendedResults[name]?[index].text
                    ?? (recorded[index].count > 3 ? recorded[index][3] : "").replacingOccurrences(of: "\\n", with: "\n")
                XCTAssertEqual(typist.pageName, expectedPage, "\(name) after \(step)")
                if expectedText.hasSuffix("...") {
                    XCTAssertTrue(typist.document.text.hasPrefix(expectedText.dropLast(3)), "\(name) after \(step)")
                } else {
                    XCTAssertEqual(typist.document.text, expectedText, "\(name) after \(step)")
                }
            }
        }
    }

    func testAFieldOpensWithCapitalsWhereIOSShowsThem() throws {
        var checked = 0
        for (id, state) in try Reference.inputStates() where id.hasPrefix("autocapitalization.") || id.hasPrefix("documentContext.") {
            let firstKey = try XCTUnwrap(Reference.measuredKeys(Reference.phone, keyboard: "armenian", state: id).first).name
            let session = TypingSession(field: state.field, context: state.document)
            XCTAssertEqual(session.shift != .off, firstKey == firstKey.uppercased(), id)
            checked += 1
        }
        XCTAssertGreaterThan(checked, 25)
    }
}

final class TypingRuleTests: XCTestCase {
    private func typist(_ before: String = "", field: FieldTraits = FieldTraits()) -> Typist {
        Typist(Reference.InputState(field: field, document: DocumentContext(beforeCaret: before)))
    }

    func testSecondSpaceEndsASentenceOnlyAfterAWord() {
        for (before, expected) in [("Բարի", "Բարի։ "), ("Բարի։", "Բարի։  "), ("ա,", "ա,  "), ("բառ՝", "բառ՝  "), ("(ա)", "(ա)։ "), ("", "  ")] {
            var typist = typist(before)
            typist.perform("doubletap:space")
            XCTAssertEqual(typist.document.text, expected)
        }
    }

    func testAThirdQuickSpaceAddsASpace() {
        var typist = typist("Բարի")
        typist.tap(.space, pauseAfter: 0.1)
        typist.tap(.space, pauseAfter: 0.1)
        typist.tap(.space)
        XCTAssertEqual(typist.document.text, "Բարի։  ")
    }

    func testALetterBetweenTwoSpacesKeepsBothSpaces() {
        var typist = typist("ա")
        typist.tap(.space, pauseAfter: 0.05)
        typist.send(.pressed(.shift))
        typist.tap(.space)
        XCTAssertEqual(typist.document.text, "ա  ")
    }

    func testCapsLockOutlastsSpacesAndEndsWithShift() {
        var typist = typist(field: FieldTraits(autocapitalization: .none))
        typist.perform("doubletap:shift")
        XCTAssertEqual(typist.session.shift, .locked)
        typist.perform("type:ա")
        typist.perform("tap:space")
        typist.perform("type:բ")
        XCTAssertEqual(typist.document.text, "Ա Բ")
        typist.perform("tap:shift")
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testTwoSlowShiftTapsTurnShiftOffAgain() {
        var typist = typist(field: FieldTraits(autocapitalization: .none))
        typist.perform("tap:shift")
        typist.perform("tap:shift")
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testShiftSetByHandSurvivesAnUnchangedContextReport() {
        var typist = typist("ա", field: FieldTraits())
        typist.perform("tap:shift")
        typist.session.contextChanged(typist.document)
        XCTAssertEqual(typist.session.shift, .once)
        typist.session.contextChanged(DocumentContext(beforeCaret: "ա. "))
        XCTAssertEqual(typist.session.shift, .once)
        typist.session.contextChanged(DocumentContext(beforeCaret: "ա. բ"))
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testHeldDeleteGoesLetterByLetterThenWordByWord() {
        var typist = typist(String(repeating: "բառ ", count: 20))
        var outcome = typist.send(.pressed(.delete))
        XCTAssertEqual(outcome.timerAfter, TypingTiming.deleteRepeatDelay)
        for _ in 0..<TypingTiming.characterRepeatsBeforeWords {
            outcome = typist.send(.timerFired)
            XCTAssertEqual(outcome.edits, [.deleteBackward(1)])
        }
        XCTAssertEqual(typist.document.text.count, 80 - 21)
        outcome = typist.send(.timerFired)
        XCTAssertEqual(outcome.timerAfter, TypingTiming.wordRepeatInterval)
        XCTAssertEqual(typist.document.text, String(repeating: "բառ ", count: 14))
        typist.send(.released(.delete))
        XCTAssertEqual(typist.send(.timerFired).edits, [])
    }

    func testDeleteStillAsksWhenNothingIsKnownBeforeTheCaret() {
        var typist = typist()
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteBackward(1)])
    }

    func testDeleteRemovesAnEmojiWhole() {
        var typist = typist("Nice 👍🏽")
        typist.perform("tap:delete")
        XCTAssertEqual(typist.document.text, "Nice ")
    }

    func testReturnIsRefusedWhileAnEmptyFieldDisablesIt() {
        var typist = typist(field: FieldTraits(returnKey: .send, enablesReturnKeyAutomatically: true))
        XCTAssertFalse(typist.session.state.isReturnEnabled)
        typist.perform("tap:return")
        XCTAssertEqual(typist.document.text, "")
        typist.perform("type:ա")
        XCTAssertTrue(typist.session.state.isReturnEnabled)
    }

    func testAChosenAlternativeIsInsertedAsGiven() {
        var typist = typist()
        typist.send(.pressed(.character("ւ")))
        typist.send(.alternativeChosen("Ու"))
        XCTAssertEqual(typist.document.text, "Ու")
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testAReleaseAfterAChosenAlternativeAddsNothing() {
        var typist = typist()
        typist.send(.pressed(.character("ւ")))
        typist.send(.alternativeChosen("ու"))
        typist.send(.released(.character("ւ")))
        XCTAssertEqual(typist.document.text, "ու")
    }

    func testTheDigraphKeyTypesItsTextAndShiftCapitalisesItsFirstLetterOnce() {
        var typist = typist(field: FieldTraits(autocapitalization: .none))
        typist.tap(.character("ու"))
        typist.tap(.shift)
        typist.tap(.character("ու"))
        XCTAssertEqual(typist.session.shift, .off)
        typist.tap(.character("ու"))
        XCTAssertEqual(typist.document.text, "ուՈւու")
    }

    func testCapsLockCapitalisesBothLettersOfTheDigraphKey() {
        var typist = typist(field: FieldTraits(autocapitalization: .none))
        typist.perform("doubletap:shift")
        typist.tap(.character("ու"))
        typist.tap(.character("ու"))
        XCTAssertEqual(typist.session.shift, .locked)
        XCTAssertEqual(typist.document.text, "ՈՒՈՒ")
    }

    func testOverlappingTouchesTypeInTheOrderTheyWentDown() {
        var typist = typist()
        typist.send(.pressed(.character("ա")))
        typist.send(.pressed(.character("բ")))
        typist.send(.released(.character("ա")))
        typist.send(.released(.character("բ")))
        XCTAssertEqual(typist.document.text, "Աբ")
    }

    func testALetterHeldAcrossAnotherKeysReleaseIsStillTyped() {
        var typist = typist("ա")
        typist.send(.pressed(.shift))
        typist.send(.pressed(.character("բ")))
        typist.send(.released(.shift))
        typist.send(.released(.character("բ")))
        XCTAssertEqual(typist.document.text, "աԲ")
    }

    func testAShortenedContextReportKeepsTheSecondSpaceEndingTheSentence() {
        var typist = typist("Շատ երկար նախադասություն")
        typist.tap(.space, pauseAfter: 0.1)
        typist.document = DocumentContext(beforeCaret: "նախադասություն ")
        typist.session.contextChanged(typist.document)
        typist.tap(.space)
        XCTAssertEqual(typist.document.text, "նախադասություն։ ")
    }

    func testASecondSpaceOverASelectionOnlyReplacesIt() {
        var typist = typist("ա")
        typist.tap(.space, pauseAfter: 0.1)
        typist.document = DocumentContext(beforeCaret: "ա ", selected: "բ")
        typist.tap(.space)
        XCTAssertEqual(typist.document.text, "ա  ")
    }

    func testCapsLockOutlastsAMovedCaret() {
        var typist = typist(field: FieldTraits(autocapitalization: .none))
        typist.perform("doubletap:shift")
        typist.session.contextChanged(DocumentContext(beforeCaret: "ա բ"))
        XCTAssertEqual(typist.session.shift, .locked)
    }

    func testAFingerThatSlidesTypesTheKeyItLiftsFrom() {
        var typist = typist("ա")
        typist.send(.pressed(.character("բ")))
        XCTAssertNil(typist.send(.slidOnto(.character("գ"))).feedback)
        typist.send(.released(.character("գ")))
        XCTAssertEqual(typist.document.text, "ագ")
    }

    func testSlidingOntoDeleteOrShiftDoesNothing() {
        var typist = typist("ա")
        typist.send(.pressed(.character("բ")))
        XCTAssertEqual(typist.send(.slidOnto(.delete)), KeyOutcome())
        typist.send(.released(.delete))
        typist.send(.pressed(.character("բ")))
        typist.send(.slidOnto(.shift))
        typist.send(.released(.shift))
        XCTAssertEqual(typist.document.text, "ա")
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testSlidingOntoSpaceTypesASpace() {
        var typist = typist("ա")
        typist.send(.pressed(.character("բ")))
        typist.send(.slidOnto(.space))
        typist.send(.released(.space))
        XCTAssertEqual(typist.document.text, "ա ")
    }

    func testACancelledKeyInsertsNothing() {
        var typist = typist()
        typist.send(.pressed(.character("ա")))
        typist.send(.cancelled)
        XCTAssertEqual(typist.document.text, "")
    }

    func testAutocapitalizationCanBeSwitchedOff() {
        let session = TypingSession(
            configuration: TypingConfiguration(isAutocapitalizationEnabled: false), field: FieldTraits(), context: DocumentContext())
        XCTAssertEqual(session.shift, .off)
    }

    func testNextKeyboardKeyAsksForTheSwitch() {
        var typist = typist()
        typist.send(.pressed(.nextKeyboard))
        XCTAssertTrue(typist.send(.released(.nextKeyboard)).switchesToNextKeyboard)
    }
}

final class DocumentContextTests: XCTestCase {
    func testDeletingASelectedWordBetweenSpacesTakesOneSpace() {
        let context = DocumentContext(beforeCaret: "Hello ", selected: "world", afterCaret: " again")
        XCTAssertEqual(context.applying([.deleteBackward(1)]).text, "Hello again")
    }

    func testDeletingAnyOtherSelectionRemovesOnlyTheSelection() {
        XCTAssertEqual(DocumentContext(beforeCaret: "Hello ", selected: "wor", afterCaret: "ld").applying([.deleteBackward(1)]).text, "Hello ld")
        XCTAssertEqual(DocumentContext(selected: "Hello world").applying([.deleteBackward(1)]).text, "")
        XCTAssertEqual(DocumentContext(beforeCaret: "a ", selected: "b c", afterCaret: " d").applying([.deleteBackward(2)]).text, "a d")
    }

    func testTypingReplacesTheSelection() {
        let context = DocumentContext(beforeCaret: "Hello ", selected: "world", afterCaret: " again")
        XCTAssertEqual(context.applying([.insert("ա")]), DocumentContext(beforeCaret: "Hello ա", afterCaret: " again"))
    }
}
