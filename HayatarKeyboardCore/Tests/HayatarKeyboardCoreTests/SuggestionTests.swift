import XCTest
@testable import HayatarKeyboardCore

final class SuggestionTests: XCTestCase {
    private func query(_ before: String, selected: String = "") -> SuggestionQuery? {
        SuggestionQuery(DocumentContext(beforeCaret: before, selected: selected))
    }

    private func typist(_ before: String, selected: String = "", after: String = "") -> Typist {
        Typist(Reference.InputState(field: FieldTraits(), document: DocumentContext(beforeCaret: before, selected: selected, afterCaret: after)))
    }

    func testTheQueryIsTheWordBeforeTheCaret() {
        XCTAssertEqual(query("Բարի լույ")?.typed, "լույ")
        XCTAssertEqual(query("«բառ")?.typed, "բառ")
        XCTAssertEqual(query("ասա՝ ո՞վ")?.typed, "ո՞վ")
        XCTAssertNil(query("բառ "))
        XCTAssertNil(query(""))
        XCTAssertNil(query("բառ1,"))
        XCTAssertNil(query("բա", selected: "ռ"))
    }

    func testAReformedDictionaryIsAskedForYevAsTheLigature() {
        XCTAssertEqual(query("արեւ")?.lookup(in: .reformed), "արև")
        XCTAssertEqual(query("արև")?.lookup(in: .reformed), "արև")
        XCTAssertEqual(query("եւ")?.lookup(in: .reformed), "և")
    }

    func testAClassicalDictionaryIsAskedForYevAsTwoLetters() {
        XCTAssertEqual(query("նաեւ")?.lookup(in: .classical), "նաեւ")
        XCTAssertEqual(query("եւս")?.lookup(in: .classical), "եւս")
        XCTAssertEqual(query("նաև")?.lookup(in: .classical), "նաեւ")
        XCTAssertEqual(query("նաև")?.typed, "նաև")
        XCTAssertEqual(query("և")?.lookup(in: .classical), "եւ")
    }

    func testCapitalsReachTheDictionaryAsTyped() {
        for dictionaryOrthography in [Orthography.reformed, .classical] {
            for word in ["Արցախ", "ԲԱՌ", "Եւրոպա", "ԵՒՍ"] {
                XCTAssertEqual(query(word)?.lookup(in: dictionaryOrthography), word, "\(dictionaryOrthography)")
            }
        }
    }

    func testTheWordASessionAsksAboutIsLookedUpInEachDictionarysSpelling() {
        var typist = typist("նաե")
        typist.send(.pressed(.character("ւ")))
        guard case .suggest(let asked) = typist.send(.released(.character("ւ"))).band else { return XCTFail("no query") }
        XCTAssertEqual(asked?.lookup(in: .classical), "նաեւ")
        XCTAssertEqual(asked?.lookup(in: .reformed), "նաև")
    }

    func testTheTypedWordComesFirstThenTwoCandidates() throws {
        let query = try XCTUnwrap(query("բառավան"))
        let suggestions = SuggestionBar.suggestions(
            for: query, isTypedWordKnown: false, candidates: ["բառարան", "բառական", "բառափան"], yevSpelling: .ligature)
        XCTAssertEqual(suggestions.map(\.text), ["բառավան", "բառարան", "բառական"])
        XCTAssertEqual(suggestions.map(\.showsQuotes), [true, false, false])
        XCTAssertEqual(suggestions.map(\.replacing), ["բառավան", "բառավան", "բառավան"])
    }

    func testAKnownWordIsNotQuotedOrRepeated() throws {
        let query = try XCTUnwrap(query("բառ"))
        let suggestions = SuggestionBar.suggestions(
            for: query, isTypedWordKnown: true, candidates: ["բառ", "բառարան"], yevSpelling: .ligature)
        XCTAssertEqual(suggestions.map(\.text), ["բառ", "բառարան"])
        XCTAssertEqual(suggestions[0].showsQuotes, false)
    }

    func testYevIsWrittenAsTwoLettersWhenAsked() throws {
        let query = try XCTUnwrap(query("արեւ"))
        let ligature = SuggestionBar.suggestions(for: query, isTypedWordKnown: true, candidates: ["արևելք"], yevSpelling: .ligature)
        let twoLetters = SuggestionBar.suggestions(for: query, isTypedWordKnown: true, candidates: ["արև", "արևելք"], yevSpelling: .twoLetters)
        XCTAssertEqual(ligature.map(\.text), ["արեւ", "արևելք"])
        XCTAssertEqual(twoLetters.map(\.text), ["արեւ", "արեւելք"])
    }

    func testAClassicalDictionarysYevStaysTwoLettersUnderEitherSetting() throws {
        let query = try XCTUnwrap(query("արեւ"))
        for yevSpelling in [YevSpelling.ligature, .twoLetters] {
            let suggestions = SuggestionBar.suggestions(
                for: query, isTypedWordKnown: true, candidates: ["արեւ", "արեւելք", "արեւմուտք"], yevSpelling: yevSpelling)
            XCTAssertEqual(suggestions.map(\.text), ["արեւ", "արեւելք", "արեւմուտք"], "\(yevSpelling)")
        }
    }

    func testChoosingASuggestionReplacesTheWordAndAddsASpace() {
        var typist = typist("Բարի լույ", after: "!")
        let outcome = typist.send(.suggestionChosen(Suggestion(text: "լույս", replacing: "լույ", showsQuotes: false)))
        XCTAssertEqual(outcome.feedback, .input)
        XCTAssertEqual(typist.document, DocumentContext(beforeCaret: "Բարի լույս ", afterCaret: "!"))
        XCTAssertEqual(typist.session.shift, .off)
    }

    func testASuggestionForAnotherWordIsIgnored() {
        let stale = Suggestion(text: "լույս", replacing: "լույ", showsQuotes: false)
        for (before, selected) in [("Բարի լույս", ""), ("Բարի ", ""), ("", ""), ("Բարի լույ", "ս")] {
            var typist = typist(before, selected: selected)
            XCTAssertEqual(typist.send(.suggestionChosen(stale)), KeyOutcome(), "\(before)[\(selected)]")
            XCTAssertEqual(typist.document.text, before + selected)
        }
    }
}
