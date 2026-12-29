import XCTest
@testable import HayatarKeyboardCore

private extension Typist {
    /// A typist in a field that capitalises nothing unless the test asks, with swipe typing on.
    init(swipingAfter before: String, after: String = "", selected: String = "", field: FieldTraits = FieldTraits(autocapitalization: .none)) {
        self.init(Reference.InputState(field: field, document: DocumentContext(beforeCaret: before, selected: selected, afterCaret: after)))
        session.configuration.isSwipeTypingEnabled = true
    }

    static let slideStart = FingerPoint(x: 100, y: 150)

    /// Presses «ա» and moves right in steps of 5 pt, 10 ms apart; returns every move's outcome.
    @discardableResult
    mutating func slide(by travel: Double, from start: FingerPoint = Typist.slideStart) -> [KeyOutcome] {
        send(.pressed(.character("ա"), at: start))
        return (1...Int(travel / 5)).map { step in
            time += 0.01
            return send(.dragged(to: FingerPoint(x: start.x + Double(step) * 5, y: start.y)))
        }
    }

    /// Lifts the sliding finger and returns what the session asks to have read.
    mutating func liftFromSlide(_ event: KeyEvent = .released(.character("ա"))) -> SwipeRequest? {
        time += 0.01
        return send(event).swipeRequest
    }

    @discardableResult
    mutating func answer(_ request: SwipeRequest, _ words: [String]) -> KeyOutcome {
        time += 0.005
        return receive(SwipeAnswer(to: request, candidates: words, yevSpelling: .ligature))
    }

    @discardableResult
    mutating func receive(_ answer: SwipeAnswer) -> KeyOutcome {
        let outcome = session.receive(answer, context: document)
        document = document.applying(outcome.edits)
        return outcome
    }

    /// A whole slide that the dictionary reads as `words`.
    @discardableResult
    mutating func slideWord(_ words: String...) -> KeyOutcome {
        slide(by: 200)
        let request = liftFromSlide()!
        let outcome = answer(request, words)
        time += 1
        return outcome
    }
}

final class SwipeTypingTests: XCTestCase {
    // MARK: When a touch becomes a slide

    func testAFingerThatMovesLittleStillTapsItsKey() {
        var typist = Typist(swipingAfter: "")
        let moves = typist.slide(by: SwipeMetrics.travelThatStartsASwipe - 5)
        XCTAssertTrue(moves.allSatisfy { $0.swipeRequest == nil })
        XCTAssertEqual(typist.session.state.surface, .keys)
        XCTAssertEqual(typist.send(.released(.character("ա"))).edits, [.insert("ա")])
    }

    func testAFingerThatSlipsOntoTheNextKeyTypesThatKey() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 30)
        typist.send(.slidOnto(.character("ս")))
        typist.send(.dragged(to: FingerPoint(x: 140, y: 150)))
        XCTAssertEqual(typist.send(.released(.character("ս"))).edits, [.insert("ս")])
        XCTAssertEqual(typist.document.text, "ս")
    }

    func testTheSlideStartsAtTheMeasuredTravelAndAsksForCandidatesAtOnce() throws {
        var typist = Typist(swipingAfter: "")
        let moves = typist.slide(by: SwipeMetrics.travelThatStartsASwipe)
        XCTAssertTrue(moves.dropLast().allSatisfy { $0.swipeRequest == nil })
        let request = try XCTUnwrap(moves.last?.swipeRequest)
        XCTAssertEqual(request.purpose, .preview)
        XCTAssertEqual(request.path.first, SwipePoint(x: 100, y: 150, time: 0))
        XCTAssertEqual(request.path.last?.x, 100 + SwipeMetrics.travelThatStartsASwipe)
        XCTAssertEqual(request.path.count, Int(SwipeMetrics.travelThatStartsASwipe / 5) + 1)
        XCTAssertEqual(typist.session.state.surface, .swipe)
        XCTAssertTrue(typist.session.followsFingerTravel)
        XCTAssertEqual(moves.flatMap(\.edits), [])
    }

    func testTravelCountsFromThePressInAnyDirection() {
        var typist = Typist(swipingAfter: "")
        typist.send(.pressed(.character("ա"), at: FingerPoint(x: 100, y: 150)))
        typist.send(.dragged(to: FingerPoint(x: 100, y: 110)))
        XCTAssertEqual(typist.session.state.surface, .keys)
        typist.send(.dragged(to: FingerPoint(x: 70, y: 110)))
        XCTAssertEqual(typist.session.state.surface, .swipe)
    }

    func testAFingerThatCameBackNearItsPressIsStillSliding() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 60)
        typist.send(.dragged(to: Typist.slideStart))
        XCTAssertEqual(typist.session.state.surface, .swipe)
    }

    func testASlideCanPassOverKeysThatTypeNothingAndOffTheKeysBeforeItStarts() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 20)
        typist.send(.slidOnto(.shift))
        typist.send(.dragged(to: FingerPoint(x: 130, y: 150)))
        typist.send(.cancelled)
        typist.send(.dragged(to: FingerPoint(x: 160, y: 150)))
        XCTAssertEqual(typist.session.state.surface, .swipe)
    }

    func testAFingerThatSlippedOntoAKeyThatTypesNothingTypesNothing() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 20)
        typist.send(.slidOnto(.shift))
        XCTAssertTrue(typist.session.followsFingerTravel)
        XCTAssertEqual(typist.send(.released(.shift)).edits, [])
        XCTAssertFalse(typist.session.followsFingerTravel)
        XCTAssertEqual(typist.session.shift, .off)
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.document.text, "բ")
    }

    func testNoSlideWhenSwipeTypingIsOff() {
        var typist = Typist(swipingAfter: "")
        typist.session.configuration.isSwipeTypingEnabled = false
        typist.send(.pressed(.character("ա"), at: .zero))
        XCTAssertFalse(typist.session.followsFingerTravel)
        let outcome = typist.send(.dragged(to: FingerPoint(x: 200, y: 0)))
        XCTAssertNil(outcome.swipeRequest)
        XCTAssertEqual(typist.session.state.surface, .keys)
        typist.send(.slidOnto(.character("ս")))
        XCTAssertEqual(typist.send(.released(.character("ս"))).edits, [.insert("ս")])
    }

    func testNoSlideStartsOnAKeyThatIsNotALetterOrOnAnotherPage() {
        var typist = Typist(swipingAfter: "")
        typist.send(.pressed(.character(","), at: .zero))
        XCTAssertFalse(typist.session.followsFingerTravel)
        typist.send(.released(.character(",")))
        typist.tap(.pageSwitch(.numbers))
        typist.send(.pressed(.character("1"), at: .zero))
        XCTAssertFalse(typist.session.followsFingerTravel)
        typist.send(.pressed(.character("֎"), at: .zero))
        XCTAssertFalse(typist.session.followsFingerTravel)
    }

    // MARK: The band while the finger moves

    func testCandidatesAreAskedForAgainAsThePathGrows() {
        var typist = Typist(swipingAfter: "")
        let moves = typist.slide(by: SwipeMetrics.travelThatStartsASwipe + 45)
        let requests = moves.compactMap(\.swipeRequest)
        XCTAssertEqual(requests.count, 4)
        XCTAssertTrue(requests.allSatisfy { $0.purpose == .preview })
        XCTAssertEqual(Set(requests.map(\.id)).count, 4)
        XCTAssertTrue(zip(requests, requests.dropFirst()).allSatisfy { $0.path.count < $1.path.count })
    }

    func testTheLikeliestCandidateShowsInTheMiddleWhileTheFingerMoves() throws {
        var typist = Typist(swipingAfter: "")
        let request = try XCTUnwrap(typist.slide(by: 50).compactMap(\.swipeRequest).last)
        let outcome = typist.answer(request, ["բառ", "բար", "բան", "բակ"])
        XCTAssertEqual(outcome.band, .show(.swipeCandidates(left: "բար", likeliest: "բառ", right: "բան")))
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(typist.session.state.surface, .swipe)
        XCTAssertEqual(typist.answer(request, ["բառ"]).band, .show(.swipeCandidates(left: nil, likeliest: "բառ", right: nil)))
    }

    func testAnAnswerToAnEarlierPartOfThePathIsIgnored() throws {
        var typist = Typist(swipingAfter: "")
        let requests = typist.slide(by: 80).compactMap(\.swipeRequest)
        XCTAssertEqual(requests.count, 3)
        XCTAssertNil(typist.answer(requests[0], ["հին"]).band)
        XCTAssertEqual(typist.answer(requests[2], ["նոր"]).band, .show(.swipeCandidates(left: nil, likeliest: "նոր", right: nil)))
    }

    func testAnAnswerToAnEarlierSessionsRequestIsIgnored() throws {
        var earlier = Typist(swipingAfter: "")
        earlier.slide(by: 200)
        let earlierWord = try XCTUnwrap(earlier.liftFromSlide())
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let word = try XCTUnwrap(typist.liftFromSlide())
        let late = typist.answer(earlierWord, ["հին"])
        XCTAssertEqual(late.edits, [])
        XCTAssertNil(late.band)
        XCTAssertEqual(typist.answer(word, ["նոր"]).edits, [.insert("նոր")])
    }

    func testAPathThatSpellsNothingYetLeavesTheBandAsItIs() throws {
        var typist = Typist(swipingAfter: "")
        let request = try XCTUnwrap(typist.slide(by: 50).compactMap(\.swipeRequest).last)
        XCTAssertNil(typist.answer(request, []).band)
    }

    func testAPreviewThatArrivesAfterTheLiftIsIgnored() throws {
        var typist = Typist(swipingAfter: "")
        let preview = try XCTUnwrap(typist.slide(by: 50).compactMap(\.swipeRequest).last)
        let word = try XCTUnwrap(typist.liftFromSlide())
        let late = typist.answer(preview, ["հին"])
        XCTAssertNil(late.band)
        XCTAssertEqual(late.edits, [])
        XCTAssertEqual(typist.answer(word, ["բառ"]).edits, [.insert("բառ")])
    }

    // MARK: What a slide writes

    func testLiftingAsksForTheWordAndTheAnswerIsWritten() throws {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        do {
            let lift = typist.send(.released(.character("ա")))
            let request = try XCTUnwrap(lift.swipeRequest)
            XCTAssertEqual(request.purpose, .word)
            XCTAssertEqual(request.path.count, 41)
            XCTAssertEqual(lift.edits, [])
            XCTAssertEqual(typist.session.state.surface, .keys)
            XCTAssertFalse(typist.session.followsFingerTravel)
            let outcome = typist.answer(request, ["բառ", "բար", "բան", "բակ", "բահ"])
            XCTAssertEqual(outcome.edits, [.insert("բառ")])
            XCTAssertEqual(outcome.band, .show(.suggestions(["բար", "բան", "բակ"].map { Suggestion(text: $0, replacing: "բառ", showsQuotes: false) })))
        }
        XCTAssertEqual(typist.document.text, "բառ")
    }

    func testASpaceComesBeforeTheWordWhereIOSPutsOne() {
        let expected: [(before: String, written: String)] = [
            ("", "բառ"), (" ", " բառ"), ("ողջ", "ողջ բառ"), ("ողջ ", "ողջ բառ"), ("թիվ 12", "թիվ 12 բառ"),
            ("ասաց \"", "ասաց \"բառ"), ("ասաց «", "ասաց «բառ"), ("(", "(բառ"), ("տող\n", "տող\nբառ"),
            ("վերջ։", "վերջ։ բառ"), ("վերջ,", "վերջ, բառ"), ("«մեջ»", "«մեջ» բառ"), ("\"մեջ\"", "\"մեջ\" բառ"), ("կես-", "կես-բառ"), ("կես֊", "կես֊բառ"),
        ]
        for (before, written) in expected {
            var typist = Typist(swipingAfter: before)
            typist.slideWord("բառ")
            XCTAssertEqual(typist.document.beforeCaret, written, "after \(before.debugDescription)")
        }
    }

    func testOneSlideAfterAnotherWritesWordsApart() {
        var typist = Typist(swipingAfter: " ")
        typist.slideWord("մի")
        typist.slideWord("բառ")
        typist.slideWord("ևս")
        XCTAssertEqual(typist.document.text, " մի բառ ևս")
    }

    func testALetterTappedAfterASlidWordStartsANewWord() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.character("ա"))
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.document.text, "բառ աբ")
    }

    func testThatLetterTakesItsSpaceEvenAfterShiftOrAnotherPage() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.shift)
        typist.tap(.character("ա"))
        typist.slideWord("բառ")
        typist.tap(.pageSwitch(.numbers))
        typist.tap(.character("1"))
        XCTAssertEqual(typist.document.text, "բառ Ա բառ 1")
    }

    func testAMarkTappedAfterASlidWordJoinsIt() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.character("։"))
        typist.slideWord("բառ")
        typist.tap(.character("՞"))
        typist.slideWord("բառ")
        typist.tap(.character("»"))
        XCTAssertEqual(typist.document.text, "բառ։ բառ՞ բառ»")
    }

    func testAnOpeningMarkTappedAfterASlidWordIsPartedFromIt() {
        // As recorded on iOS: « put “he) put (he».
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.character("«"))
        typist.slideWord("բառ")
        typist.tap(.character("("))
        XCTAssertEqual(typist.document.text, "բառ «բառ (")
    }

    func testAHeldAlternativeAfterASlidWordStartsANewWordToo() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.send(.pressed(.character("ե")))
        typist.send(.alternativeChosen("և"))
        XCTAssertEqual(typist.document.text, "բառ և")
    }

    func testTheSpaceBarAfterASlidWordTypesOneSpace() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.space)
        typist.tap(.character("ա"))
        typist.tap(.space)
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "բառ ա բառ")
    }

    func testAWordSlidBeforeOtherTextIsPartedFromItAndTheCaretStaysAtItsEnd() {
        var typist = Typist(swipingAfter: "", after: "ողջ աշխարհ")
        XCTAssertEqual(typist.slideWord("բառ").edits, [.insert("բառ "), .moveCaret(by: -1)])
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "բառ", afterCaret: " ողջ աշխարհ"))

        var inside = Typist(swipingAfter: "ող", after: "ջ")
        inside.slideWord("բառ")
        XCTAssertEqual(inside.document, DocumentContext(beforeCaret: "ող բառ", afterCaret: " ջ"))

        var beforeSpace = Typist(swipingAfter: "ողջ ", after: " աշխարհ")
        beforeSpace.slideWord("բառ")
        XCTAssertEqual(beforeSpace.document, DocumentContext(beforeCaret: "ողջ բառ", afterCaret: " աշխարհ"))
    }

    func testASlideReplacesTheSelection() {
        var typist = Typist(swipingAfter: "ողջ ", after: " կրկին", selected: "աշխարհ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ողջ բառ", afterCaret: " կրկին"))
    }

    func testAPathThatSpellsNothingWritesNothingAndEmptiesTheBand() throws {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        let outcome = typist.answer(request, [])
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(outcome.band, .suggest(SuggestionQuery(typist.document)))
        typist.tap(.character("ա"))
        XCTAssertEqual(typist.document.text, "ողջա")
    }

    // MARK: Delete after a slide

    func testTheFirstDeleteTakesTheWholeSlidWordAndTheNextOneCharacter() {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slideWord("բառ")
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ողջ ")
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ողջ")
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ող")
    }

    func testOnlyTheLastSlidWordIsTakenWhole() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("մի")
        typist.slideWord("բառ")
        typist.tap(.delete)
        typist.tap(.delete)
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "մ")
    }

    func testDeleteAfterSomethingElseWasTypedTakesOneCharacter() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        typist.tap(.character("ա"))
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "բառ ")
        typist.tap(.delete)
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "բա")
    }

    func testDeleteTakesOneLetterOfAWordSlidBeforeOtherText() {
        var typist = Typist(swipingAfter: "", after: "ողջ")
        typist.slideWord("բառ")
        typist.tap(.delete)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "բա", afterCaret: " ողջ"))
    }

    func testAHeldDeleteGoesOnByCharactersAfterTheSlidWord() {
        var typist = Typist(swipingAfter: "ողջ աշխարհ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.send(.pressed(.delete)).edits, [.deleteBackward(3)])
        typist.time += TypingTiming.deleteRepeatDelay
        XCTAssertEqual(typist.send(.timerFired).edits, [.deleteBackward(1)])
        XCTAssertEqual(typist.document.text, "ողջ աշխարհ")
    }

    func testASlideAfterDeletingASlidWordNeedsNoSecondSpace() {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slideWord("բառ")
        typist.tap(.delete)
        typist.slideWord("բան")
        XCTAssertEqual(typist.document.text, "ողջ բան")
    }

    // MARK: Capitals

    func testASlideAtTheStartOfASentenceIsCapitalised() {
        var typist = Typist(swipingAfter: "", field: FieldTraits())
        XCTAssertEqual(typist.session.shift, .once)
        let outcome = typist.slideWord("բառ", "բար")
        XCTAssertEqual(outcome.band, .show(.suggestions([Suggestion(text: "Բար", replacing: "Բառ", showsQuotes: false)])))
        XCTAssertEqual(typist.session.shift, .off)
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "Բառ բառ")
    }

    func testASlideRightAfterASentenceEndIsCapitalisedThoughTheSpaceIsStillToCome() {
        var typist = Typist(swipingAfter: "Վերջ։", field: FieldTraits())
        XCTAssertEqual(typist.session.shift, .off)
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "Վերջ։ Բառ")
    }

    func testShiftCapitalisesOneSlidWord() {
        var typist = Typist(swipingAfter: "")
        typist.tap(.shift)
        typist.slideWord("բառ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "Բառ բառ")
    }

    func testShiftSwitchedOffAtASentenceStartLeavesTheWordLowercase() {
        var typist = Typist(swipingAfter: "", field: FieldTraits())
        typist.tap(.shift)
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "բառ")
    }

    func testCapsLockCapitalisesEveryLetterOfEverySlidWord() {
        var typist = Typist(swipingAfter: "")
        typist.tap(.shift, pauseAfter: 0.1)
        typist.tap(.shift)
        XCTAssertEqual(typist.session.shift, .locked)
        typist.slideWord("բառ", "բար")
        let outcome = typist.slideWord("արև", "բար")
        XCTAssertEqual(typist.document.text, "ԲԱՌ ԱՐԵՒ")
        XCTAssertEqual(outcome.band, .show(.suggestions([Suggestion(text: "ԲԱՐ", replacing: "ԱՐԵՒ", showsQuotes: false)])))
        XCTAssertEqual(typist.session.shift, .locked)
    }

    func testAFieldOfCapitalsGetsEveryLetterCapital() {
        var typist = Typist(swipingAfter: "", field: FieldTraits(autocapitalization: .allCharacters))
        typist.slideWord("բառ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "ԲԱՌ ԲԱՌ")
    }

    func testAFieldThatCapitalisesWordsGetsOnlyTheFirstSlidWordCapital() {
        // As recorded on iOS: the second slide wrote «her», not «Her».
        var typist = Typist(swipingAfter: "", field: FieldTraits(autocapitalization: .words))
        typist.slideWord("բառ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "Բառ բառ")
    }

    func testAFieldThatWantsNoCapitalsGetsNone() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ")
        var afterSentence = Typist(swipingAfter: "Վերջ։ ")
        afterSentence.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "բառ")
        XCTAssertEqual(afterSentence.document.text, "Վերջ։ բառ")
    }

    func testNoCapitalsWhenAutocapitalizationIsSwitchedOff() {
        var typist = Typist(swipingAfter: "", field: FieldTraits())
        typist.session.configuration.isAutocapitalizationEnabled = false
        typist.session.contextChanged(DocumentContext(beforeCaret: "Վերջ։ "))
        typist.document = DocumentContext(beforeCaret: "Վերջ։ ")
        typist.slideWord("բառ")
        XCTAssertEqual(typist.document.text, "Վերջ։ բառ")
    }

    func testAWordTheDictionaryCapitalisesKeepsItsCapital() {
        var typist = Typist(swipingAfter: "դեպի")
        typist.slideWord("Հայաստան")
        XCTAssertEqual(typist.document.text, "դեպի Հայաստան")
    }

    // MARK: The alternatives

    func testChoosingAnAlternativeReplacesTheSlidWordAndAddsASpace() throws {
        var typist = Typist(swipingAfter: "ողջ")
        guard case .show(.suggestions(let alternatives))? = typist.slideWord("բառ", "բար", "բան").band else { return XCTFail("no alternatives") }
        typist.send(.suggestionChosen(alternatives[1]))
        XCTAssertEqual(typist.document.text, "ողջ բան ")
        typist.tap(.character("ա"))
        XCTAssertEqual(typist.document.text, "ողջ բան ա")
    }

    func testDeleteAfterChoosingAnAlternativeTakesTheWordAndItsSpace() throws {
        // As recorded on iOS: « pit » became « » with one delete.
        var typist = Typist(swipingAfter: "ողջ")
        guard case .show(.suggestions(let alternatives))? = typist.slideWord("բառ", "բար").band else { return XCTFail("no alternatives") }
        typist.send(.suggestionChosen(alternatives[0]))
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ողջ ")
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ողջ")
    }

    func testAnAlternativeIsNotOfferedTwiceOrAsTheWordItself() {
        var typist = Typist(swipingAfter: "")
        let outcome = typist.slideWord("բառ", "բառ", "բար", "բար", "բան")
        XCTAssertEqual(outcome.band, .show(.suggestions(["բար", "բան"].map { Suggestion(text: $0, replacing: "բառ", showsQuotes: false) })))
    }

    func testTheBandStaysWithTheSlideUntilSomethingElseIsTyped() throws {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ", "բար")
        XCTAssertNil(typist.session.contextChanged(typist.document))
        XCTAssertNil(typist.session.contextChanged(DocumentContext(beforeCaret: "բառ", afterCaret: " ")), "the field reports the text differently")
        typist.send(.pressed(.shift))
        XCTAssertNil(typist.send(.released(.shift)).band)
        typist.send(.pressed(.character("ա")))
        XCTAssertEqual(typist.send(.released(.character("ա"))).band, .suggest(SuggestionQuery(DocumentContext(beforeCaret: "բառ Ա"))))
    }

    func testTheBandLeavesTheSlideWhenTheCaretLeavesItsWord() {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slideWord("բառ", "բար")
        let moved = DocumentContext(beforeCaret: "ող", afterCaret: "ջ բառ")
        XCTAssertEqual(typist.session.contextChanged(moved), .suggest(SuggestionQuery(moved)))
        typist.document = DocumentContext(beforeCaret: "ողջ բառ")
        typist.session.contextChanged(typist.document)
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ողջ բա")
    }

    func testAWordSlidInBeforeOtherTextKeepsItsAlternativesInTheBand() {
        var typist = Typist(swipingAfter: "", after: "ողջ")
        let outcome = typist.slideWord("բառ", "բար")
        XCTAssertEqual(outcome.band, .show(.suggestions([Suggestion(text: "բար", replacing: "բառ", showsQuotes: false)])))
        XCTAssertNil(typist.session.contextChanged(DocumentContext(beforeCaret: "բառ", afterCaret: " ողջ ")))
    }

    func testEveryOtherEditAsksForTheWordBeingTyped() {
        var typist = Typist(swipingAfter: "բա")
        typist.send(.pressed(.character("ռ")))
        XCTAssertEqual(typist.send(.released(.character("ռ"))).band, .suggest(SuggestionQuery(DocumentContext(beforeCaret: "բառ"))))
        typist.send(.pressed(.space))
        XCTAssertEqual(typist.send(.released(.space)).band, .suggest(nil))
        XCTAssertEqual(typist.session.contextChanged(DocumentContext(beforeCaret: "բա")), .suggest(SuggestionQuery(DocumentContext(beforeCaret: "բա"))))
        XCTAssertNil(typist.session.contextChanged(DocumentContext(beforeCaret: "բա")))
    }

    func testAnAlternativeThatDiffersOnlyByItsCapitalIsNotOffered() {
        var typist = Typist(swipingAfter: "", field: FieldTraits())
        let outcome = typist.slideWord("բառ", "Բառ", "բար")
        XCTAssertEqual(outcome.band, .show(.suggestions([Suggestion(text: "Բար", replacing: "Բառ", showsQuotes: false)])))
    }

    func testASlidWordKeepsTheBandThroughAHoldOfTheSpaceBar() {
        var typist = Typist(swipingAfter: "")
        typist.slideWord("բառ", "բար")
        typist.send(.pressed(.space))
        typist.time += TypingTiming.caretModeHoldDelay
        typist.send(.timerFired)
        typist.time += 0.05
        XCTAssertNil(typist.send(.released(.space)).band)
        typist.time += TypingTiming.caretModeStayAfterStillLift
        let keysReturn = typist.send(.timerFired)
        XCTAssertEqual(typist.session.state.surface, .keys)
        XCTAssertNil(keysReturn.band)
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "")
    }

    func testTheBandCatchesUpWhenTheCaretWasMovedOffASlidWord() {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slideWord("բառ", "բար")
        typist.send(.pressed(.space))
        typist.time += TypingTiming.caretModeHoldDelay
        typist.send(.timerFired)
        typist.time += 10
        XCTAssertNil(typist.send(.dragged(to: FingerPoint(x: -3 * CaretModeMetrics.pointsPerCharacter, y: 0))).band)
        typist.time += 0.05
        let lift = typist.send(.released(.space))
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "ողջ ", afterCaret: "բառ"))
        XCTAssertEqual(lift.band, .suggest(nil))
    }

    func testAnAnswerLeavesAHeldKeyAlone() throws {
        var typist = Typist(swipingAfter: "ողջ աշխարհ")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        typist.send(.pressed(.space))
        let outcome = typist.answer(request, ["բառ"])
        XCTAssertEqual(outcome.edits, [.insert(" բառ")])
        XCTAssertNil(outcome.timerAfter)
        typist.time += TypingTiming.caretModeHoldDelay
        typist.send(.timerFired)
        XCTAssertEqual(typist.session.state.surface, .caretTrackpad)
    }

    func testYevIsWrittenAsTheSettingAsks() throws {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        let answer = SwipeAnswer(to: request, candidates: ["արև", "արևելք"], yevSpelling: .twoLetters)
        XCTAssertEqual(answer.words, ["արեւ", "արեւելք"])
        typist.receive(answer)
        XCTAssertEqual(typist.document.text, "արեւ")
    }

    // MARK: Slides that end otherwise

    func testAnAnswerThatArrivesAfterSomethingElseWasTypedIsDropped() throws {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        typist.tap(.character("բ"))
        let outcome = typist.answer(request, ["բառ"])
        XCTAssertEqual(outcome.edits, [])
        XCTAssertNil(outcome.band)
        XCTAssertEqual(typist.document.text, "բ")

    }

    func testAnAnswerThatArrivesAfterTheTextChangedUnderTheKeyboardIsDropped() throws {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        typist.document = DocumentContext(beforeCaret: "ող")
        let outcome = typist.answer(request, ["բառ"])
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(outcome.band, .suggest(SuggestionQuery(typist.document)))
    }

    func testAnAnswerAfterTheFieldReportedAChangeIsDropped() throws {
        var typist = Typist(swipingAfter: "ողջ")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        typist.session.contextChanged(DocumentContext(beforeCaret: ""))
        typist.session.contextChanged(typist.document)
        XCTAssertEqual(typist.answer(request, ["բառ"]).edits, [])
    }

    func testASecondFingerEndsTheSlideAndItsLetterFollowsTheWord() throws {
        // The shell reports the first finger lifted when a second comes down.
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let request = try XCTUnwrap(typist.liftFromSlide())
        typist.send(.pressed(.character("բ"), at: FingerPoint(x: 40, y: 150)))
        XCTAssertEqual(typist.answer(request, ["բառ"]).edits, [.insert("բառ")])
        typist.send(.released(.character("բ")))
        XCTAssertEqual(typist.document.text, "բառ բ")
    }

    func testASecondSlideBegunBeforeTheFirstWasReadStillGetsBothWords() throws {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let first = try XCTUnwrap(typist.liftFromSlide())
        typist.slide(by: 60)
        XCTAssertEqual(typist.answer(first, ["մի"]).edits, [.insert("մի")])
        XCTAssertEqual(typist.session.state.surface, .swipe)
        let second = try XCTUnwrap(typist.liftFromSlide())
        typist.answer(second, ["բառ"])
        XCTAssertEqual(typist.document.text, "մի բառ")
    }

    func testASlideThatEndsInTheBandIsWrittenAndOneThatEndsAboveTheKeyboardIsNot() throws {
        var inBand = Typist(swipingAfter: "")
        inBand.slide(by: 60)
        inBand.send(.dragged(to: FingerPoint(x: 160, y: 20)))
        let request = try XCTUnwrap(inBand.liftFromSlide(.liftedOffTheKeys))
        XCTAssertEqual(request.path.last?.y, 20)
        inBand.answer(request, ["բառ"])
        XCTAssertEqual(inBand.document.text, "բառ")

        var above = Typist(swipingAfter: "")
        above.slide(by: 60)
        let leaving = above.send(.dragged(to: FingerPoint(x: 160, y: -30)))
        XCTAssertEqual(above.session.state.surface, .swipe)
        XCTAssertNil(leaving.band)
        let lift = above.send(.liftedOffTheKeys)
        XCTAssertNil(lift.swipeRequest)
        XCTAssertEqual(lift.band, .suggest(nil))
        XCTAssertEqual(above.session.state.surface, .keys)

    }

    func testASlideThatEndsOnTheKeyboardsTopEdgeIsWritten() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 60)
        typist.send(.dragged(to: FingerPoint(x: 160, y: 0)))
        XCTAssertNotNil(typist.liftFromSlide(.liftedOffTheKeys))
    }

    func testACancelledSlideWritesNothing() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 200)
        let outcome = typist.send(.cancelled)
        XCTAssertNil(outcome.swipeRequest)
        XCTAssertEqual(outcome.band, .suggest(nil))
        XCTAssertEqual(typist.session.state.surface, .keys)
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.document.text, "բ")
    }

    func testAFingerLiftedOffTheKeysWithoutASlideTypesNothing() {
        var typist = Typist(swipingAfter: "")
        typist.slide(by: 20)
        typist.send(.cancelled)
        XCTAssertEqual(typist.send(.liftedOffTheKeys).edits, [])
        XCTAssertEqual(typist.document.text, "")
    }

    // MARK: The pieces

    func testThePathDropsStepsTooSmallToMatter() {
        var path = SwipePath(from: .zero, at: 0)
        path.extend(to: FingerPoint(x: 0.2, y: 0.2), at: 0.01)
        path.extend(to: FingerPoint(x: 3, y: 4), at: 0.02)
        path.extend(to: FingerPoint(x: 3, y: 4), at: 0.03)
        XCTAssertEqual(path.points, [SwipePoint(x: 0, y: 0, time: 0), SwipePoint(x: 3, y: 4, time: 0.02)])

        XCTAssertFalse(path.isASwipe)
    }

    func testTheKeysOfASlideAreTheLettersWithTheirCellCentres() throws {
        let layout = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait, settings: Fixture.settings(.phonetic),
            state: Fixture.state(page: .letters, shift: .once), showsNextKeyboardKey: false))
        let keys = layout.swipeKeys
        XCTAssertEqual(keys.map(\.letter).joined(), LetterLayout.phonetic.letterRows(vyunKey: .letter).joined().joined())
        let first = try XCTUnwrap(keys.first)
        XCTAssertEqual(first.letter, "է")
        XCTAssertEqual(first.x, 3.5 + 39.5 / 2, accuracy: 0.001)
        XCTAssertEqual(first.y, 51 + 27, accuracy: 0.001)
        XCTAssertEqual(layout.key(atX: first.x, y: first.y)?.role, .character("է"))

        let western = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait, settings: Fixture.settings(.western),
            state: Fixture.state(page: .letters, shift: .off), showsNextKeyboardKey: false))
        XCTAssertFalse(western.swipeKeys.contains { ["«", "»", "-", "՛", "՜", "՞", "՚"].contains($0.letter) })

        let numbers = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait, settings: Fixture.settings(.phonetic),
            state: Fixture.state(page: .numbers, shift: .off), showsNextKeyboardKey: false))
        XCTAssertEqual(numbers.swipeKeys, [])
    }

    func testTheDigraphKeySlidesAsVyunInEveryLayout() {
        for letterLayout in LetterLayout.allCases {
            func swipeKeys(_ vyunKey: VyunKey) -> [SwipeKey] {
                KeyboardLayout(LayoutRequest(
                    width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
                    settings: Fixture.settings(letterLayout, vyunKey: vyunKey), state: Fixture.state(),
                    showsNextKeyboardKey: false)).swipeKeys
            }
            XCTAssertTrue(swipeKeys(.letter).contains { $0.letter == "ւ" }, "\(letterLayout)")
            XCTAssertEqual(swipeKeys(.digraph), swipeKeys(.letter), "\(letterLayout)")
        }
    }

    func testASlideCanStartOnTheDigraphKeyAndAPressThatStaysTypesItsText() {
        var typist = Typist(swipingAfter: "")
        typist.send(.pressed(.character("ու"), at: Typist.slideStart))
        XCTAssertTrue(typist.session.followsFingerTravel)
        XCTAssertEqual(typist.send(.released(.character("ու"))).edits, [.insert("ու")])

        typist.send(.pressed(.character("ու"), at: Typist.slideStart))
        typist.send(.dragged(to: FingerPoint(x: Typist.slideStart.x + SwipeMetrics.travelThatStartsASwipe, y: Typist.slideStart.y)))
        XCTAssertEqual(typist.session.state.surface, .swipe)
    }
}
