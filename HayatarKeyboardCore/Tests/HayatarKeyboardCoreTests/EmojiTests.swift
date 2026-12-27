import XCTest
@testable import HayatarKeyboardCore

private let shippedTable = Reference.repository.appendingPathComponent("HayatarKeyboard/Emoji/emoji-hy.tsv")

private func catalog(_ rows: [String]) -> EmojiCatalog {
    EmojiCatalog(table: rows.joined(separator: "\n"))
}

private let smallCatalog = catalog([
    "❤️\t0.6\tsmileysAndPeople\t\tկարմիր սիրտ\tկարմիր|սիրտ",
    "😍\t0.6\tsmileysAndPeople\t\tժպտացող դեմք սիրտ-աչքերով\tաչք|դեմք|ժպիտ|սեր",
    "🥰\t11.0\tsmileysAndPeople\t\tժպտացող դեմք սրտիկներով\tսիրահարված|սիրտ",
    "💌\t0.6\tsmileysAndPeople\t\tսիրային նամակ\tնամակ|սեր|սիրտ",
    "👋\t0.6\tsmileysAndPeople\t👋🏻 👋🏼 👋🏽 👋🏾 👋🏿\tթափահարող ձեռք\tթափահարել|ձեռք",
    "🔶\t0.6\tsymbols\t\tնարնջագույն մեծ շեղանկյուն\tերկրաչափական|ձեւավոր",
    "🇦🇲\t2.0\tflags\t\tդրոշ․ Հայաստան\tդրոշ",
    "🫩\t16.0\tsmileysAndPeople\t\tպարկերով աչքերով դեմք\tհոգնած",
])

final class EmojiCatalogTests: XCTestCase {
    func testShippedTableReadsWhole() throws {
        let table = try String(contentsOf: shippedTable, encoding: .utf8)
        let catalog = EmojiCatalog(table: table)
        XCTAssertEqual(catalog.emoji.count, table.split(separator: "\n").count)
        XCTAssertGreaterThan(catalog.emoji.count, 1900)
        XCTAssertEqual(Set(catalog.emoji.map(\.text)).count, catalog.emoji.count)
        for category in EmojiCategory.allCases {
            XCTAssertFalse(catalog.emoji(in: category).isEmpty, "\(category)")
        }
        XCTAssertTrue(catalog.emoji.allSatisfy { !$0.name.isEmpty })
        XCTAssertEqual(catalog.emoji.first?.text, "😀")
        XCTAssertEqual(catalog.emoji(writtenAs: "👋")?.skinTones, ["👋🏻", "👋🏼", "👋🏽", "👋🏾", "👋🏿"])
    }

    func testRowsThatAreNotEmojiAreLeftOut() {
        XCTAssertEqual(catalog(["", "😀\t1.0\tsmileysAndPeople\t\tդեմք\t", "😀\t1.0\tunknown\t\tդեմք\t", "broken"]).emoji.map(\.text), ["😀"])
    }

    func testAFormInASkinToneIsItsPlainEmoji() {
        XCTAssertEqual(smallCatalog.emoji(writtenAs: "👋🏽")?.text, "👋")
        XCTAssertEqual(smallCatalog.emoji(writtenAs: "👋")?.text, "👋")
        XCTAssertNil(smallCatalog.emoji(writtenAs: "ա"))
    }

    func testNewestOfEachVersionComesNewestFirstAndLimitsTheCatalog() throws {
        XCTAssertEqual(smallCatalog.newestOfEachVersion.map(\.text), ["🫩", "🥰", "🇦🇲", "❤️"])
        let limited = smallCatalog.limited(to: try XCTUnwrap(EmojiVersion("11.0")))
        XCTAssertEqual(limited.emoji.count, smallCatalog.emoji.count - 1)
        XCTAssertNil(limited.emoji(writtenAs: "🫩"))
    }

    func testVersionsCompareByNumberNotByText() throws {
        XCTAssertLessThan(try XCTUnwrap(EmojiVersion("2.0")), try XCTUnwrap(EmojiVersion("11.0")))
        XCTAssertLessThan(try XCTUnwrap(EmojiVersion("15.0")), try XCTUnwrap(EmojiVersion("15.1")))
        XCTAssertNil(EmojiVersion("15"))
    }
}

final class EmojiSearchTests: XCTestCase {
    private let search = EmojiSearch(smallCatalog)

    private func found(_ query: String) -> [String] {
        search.emoji(matching: query).map(\.text)
    }

    func testTheStartOfAWordFindsAnEmoji() {
        XCTAssertEqual(found("թափ"), ["👋"])
        XCTAssertEqual(found("ձեռ"), ["👋"])
    }

    func testTheMiddleOfAWordFindsNothing() {
        XCTAssertEqual(found("ահարող"), [])
    }

    func testNameComesBeforeKeywordAndAWholeWordBeforeItsStart() {
        // «սիրտ»: whole in two names, whole as a keyword of two more.
        XCTAssertEqual(found("սիրտ"), ["❤️", "😍", "🥰", "💌"])
        // «սիր»: starts a word of three names, and only a keyword of 🥰.
        XCTAssertEqual(found("սիր"), ["❤️", "😍", "💌", "🥰"])
    }

    func testEveryWordOfTheQueryMustMatch() {
        XCTAssertEqual(found("ժպտացող"), ["😍", "🥰"])
        XCTAssertEqual(found("ժպտացող աչք"), ["😍"])
        XCTAssertEqual(found("ժպտացող ձեռք"), [])
    }

    func testOnlyTheLastWordMayBeTheStartOfOne() {
        XCTAssertEqual(found("ժպտացող դեմ"), ["😍", "🥰"])
        XCTAssertEqual(found("ժպտ դեմք"), [])
        XCTAssertEqual(found("ժպտացող "), ["😍", "🥰"])
    }

    func testCapitalsAndPunctuationDoNotMatter() {
        XCTAssertEqual(found("Հայ"), ["🇦🇲"])
        XCTAssertEqual(found("«դրոշ»"), ["🇦🇲"])
        XCTAssertEqual(found("սիրտ-աչք"), ["😍"])
    }

    func testEitherSpellingOfYevFindsTheWord() {
        XCTAssertEqual(found("ձևավոր"), ["🔶"])
        XCTAssertEqual(found("ձեւավոր"), ["🔶"])
        XCTAssertEqual(found("ՁԵՒ"), ["🔶"])
    }

    func testNothingTypedOrNothingMatchingFindsNothing() {
        XCTAssertEqual(found(""), [])
        XCTAssertEqual(found("  "), [])
        XCTAssertEqual(found("ֆֆֆ"), [])
    }

    func testShippedTableFindsWhatItsWordsName() throws {
        let shipped = EmojiSearch(EmojiCatalog(table: try String(contentsOf: shippedTable, encoding: .utf8)))
        XCTAssertEqual(shipped.emoji(matching: "հայաստան").first?.text, "🇦🇲")
        XCTAssertTrue(shipped.emoji(matching: "կատ").contains { $0.text == "🐈" })
        XCTAssertTrue(shipped.emoji(matching: "կարմիր սիրտ").contains { $0.text == "❤️" })
    }
}

final class EmojiHabitsTests: XCTestCase {
    private let wave = smallCatalog.emoji(writtenAs: "👋")!
    private let heart = smallCatalog.emoji(writtenAs: "❤️")!

    func testForgettingTheRecentKeepsTheSkinTones() {
        var habits = EmojiHabits()
        habits.record("👋🏽", of: wave)
        habits.record("❤️", of: heart)
        habits.forgetRecent()
        XCTAssertEqual(habits.recent, [])
        XCTAssertEqual(habits.form(of: wave), "👋🏽")
        habits.record("❤️", of: heart)
        XCTAssertEqual(habits.recent, ["❤️"])
    }

    func testTheLatestComesFirstAndOnce() {
        var habits = EmojiHabits()
        habits.record("❤️", of: heart)
        habits.record("👋", of: wave)
        habits.record("❤️", of: heart)
        XCTAssertEqual(habits.recent, ["❤️", "👋"])
    }

    func testOnlySoManyAreKept() {
        var habits = EmojiHabits()
        for number in 0..<(EmojiHabits.recentCapacity + 5) {
            let emoji = Emoji(text: "\(number)", version: wave.version, category: .symbols, skinTones: [], name: "", keywords: [])
            habits.record(emoji.text, of: emoji)
        }
        XCTAssertEqual(habits.recent.count, EmojiHabits.recentCapacity)
        XCTAssertEqual(habits.recent.first, "\(EmojiHabits.recentCapacity + 4)")
    }

    func testAChosenSkinToneIsWhatTheEmojiWritesNext() {
        var habits = EmojiHabits()
        XCTAssertEqual(habits.form(of: wave), "👋")
        habits.record("👋🏽", of: wave)
        XCTAssertEqual(habits.form(of: wave), "👋🏽")
        XCTAssertEqual(habits.form(of: heart), "❤️")
        habits.record("👋", of: wave)
        XCTAssertEqual(habits.form(of: wave), "👋")
    }

    func testAToneTheEmojiNoLongerHasIsNotWritten() throws {
        var habits = EmojiHabits()
        habits.record("👋🏽", of: wave)
        let withoutTones = Emoji(text: "👋", version: wave.version, category: wave.category, skinTones: [], name: "", keywords: [])
        XCTAssertEqual(habits.form(of: withoutTones), "👋")
    }

    func testHabitsSurviveBeingStored() throws {
        var habits = EmojiHabits()
        habits.record("👋🏽", of: wave)
        habits.record("❤️", of: heart)
        let restored = try JSONDecoder().decode(EmojiHabits.self, from: JSONEncoder().encode(habits))
        XCTAssertEqual(restored, habits)
        XCTAssertEqual(restored.form(of: wave), "👋🏽")
    }
}

final class EmojiKeyLayoutTests: XCTestCase {
    private func bottomRow(showsEmojiKey: Bool, keyboardKind: FieldKeyboardKind = .standard, showsNextKeyboardKey: Bool = false) -> [PlacedKey] {
        var settings = Fixture.settings()
        settings.showsEmojiKey = showsEmojiKey
        var state = Fixture.state()
        state.keyboardKind = keyboardKind
        let layout = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait, settings: settings, state: state,
            showsNextKeyboardKey: showsNextKeyboardKey))
        let lastRow = layout.keys.map(\.id.row).max()
        return layout.keys.filter { $0.id.row == lastRow }
    }

    func testTheEmojiKeySitsRightBeforeTheSpaceBar() throws {
        let row = bottomRow(showsEmojiKey: true)
        XCTAssertEqual(row.map(\.role), [.pageSwitch(.numbers), .character(","), .emojiPanel, .space, .character("։"), .returnKey])
        let emoji = try XCTUnwrap(row.first { $0.role == .emojiPanel })
        let space = try XCTUnwrap(row.first { $0.role == .space })
        XCTAssertEqual(emoji.face, .symbol(.emoji))
        XCTAssertEqual(emoji.cell.maxX, space.cell.x, accuracy: 0.001)
        XCTAssertEqual(emoji.cell.width, 39.5, accuracy: 0.001)
        XCTAssertEqual(space.cell.width, 3 * 39.5, accuracy: 0.001)
    }

    func testTheRowIsAsBeforeWithoutIt() {
        XCTAssertEqual(bottomRow(showsEmojiKey: false).map(\.role), [.pageSwitch(.numbers), .character(","), .space, .character("։"), .returnKey])
    }

    func testAnEmailFieldAndANextKeyboardKeyKeepIt() {
        XCTAssertEqual(
            bottomRow(showsEmojiKey: true, keyboardKind: .emailAddress).map(\.role),
            [.pageSwitch(.numbers), .emojiPanel, .space, .character("@"), .character("."), .returnKey])
        XCTAssertEqual(
            bottomRow(showsEmojiKey: true, showsNextKeyboardKey: true).map(\.role),
            [.pageSwitch(.numbers), .nextKeyboard, .character(","), .emojiPanel, .space, .character("։"), .returnKey])
    }
}

private extension Typist {
    init(before: String) {
        self.init(Reference.InputState(field: FieldTraits(), document: DocumentContext(beforeCaret: before)))
    }
}

final class EmojiTypingTests: XCTestCase {
    private func typistWithPanelOpen(before: String = "") -> Typist {
        var typist = Typist(before: before)
        typist.tap(.emojiPanel)
        return typist
    }

    private func typistSearching(before: String = "") -> Typist {
        var typist = typistWithPanelOpen(before: before)
        typist.send(.emojiSearchOpened)
        return typist
    }

    func testTheEmojiKeyOpensThePanelWhenItIsLetGo() {
        var typist = Typist(before: "ա")
        XCTAssertEqual(typist.send(.pressed(.emojiPanel)).feedback, .modifier)
        XCTAssertEqual(typist.session.state.surface, .keys)
        typist.send(.released(.emojiPanel))
        XCTAssertEqual(typist.session.state.surface, .emojiPanel)
        XCTAssertEqual(typist.document.text, "ա")
    }

    func testAFingerThatSlidOntoTheEmojiKeyOpensNothing() {
        var typist = Typist(before: "")
        typist.send(.pressed(.character(",")))
        typist.send(.slidOnto(.emojiPanel))
        typist.send(.released(.emojiPanel))
        XCTAssertEqual(typist.session.state.surface, .keys)
    }

    func testThePanelOpensFromTheNumbersAndReturnsToTheLetters() {
        var typist = Typist(before: "")
        typist.tap(.pageSwitch(.numbers))
        typist.tap(.emojiPanel)
        typist.send(.emojiPanelClosed)
        XCTAssertEqual(typist.session.state.surface, .keys)
        XCTAssertEqual(typist.session.page, .letters)
    }

    func testAChosenEmojiIsWrittenAndThePanelStays() {
        var typist = typistWithPanelOpen(before: "բարև ")
        XCTAssertEqual(typist.send(.emojiChosen("👋🏽")).feedback, .input)
        typist.send(.emojiChosen("❤️"))
        XCTAssertEqual(typist.document.text, "բարև 👋🏽❤️")
        XCTAssertEqual(typist.session.state.surface, .emojiPanel)
    }

    func testThePanelsDeleteKeyDeletesFromTheField() {
        var typist = typistWithPanelOpen(before: "ա👋🏽")
        typist.tap(.delete)
        XCTAssertEqual(typist.document.text, "ա")
        XCTAssertEqual(typist.session.state.surface, .emojiPanel)
    }

    func testSearchBringsTheKeysBackAndTheyTypeTheQuery() {
        var typist = typistSearching(before: "բարև")
        XCTAssertEqual(typist.session.state.surface, .keys)
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext())
        let outcome = typist.send(.pressed(.character("ս")))
        typist.send(.released(.character("ս")))
        typist.tap(.character("ի"))
        XCTAssertEqual(outcome.edits, [])
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "սի")
        XCTAssertEqual(typist.document.text, "բարև")
        typist.tap(.delete)
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "ս")
        XCTAssertEqual(typist.document.text, "բարև")
    }

    func testTheQueryStartsWithoutACapitalAndAsksForNoSuggestions() {
        var typist = Typist(before: "")
        XCTAssertEqual(typist.session.shift, .once)
        typist.tap(.emojiPanel)
        typist.send(.emojiSearchOpened)
        XCTAssertEqual(typist.session.shift, .off)
        XCTAssertEqual(typist.session.state.returnKey, .done)
        typist.send(.pressed(.character("ս")))
        XCTAssertNil(typist.send(.released(.character("ս"))).band)
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "ս")
    }

    func testAnEmojiChosenWhileSearchingIsWrittenIntoTheFieldAndTheQueryStays() {
        var typist = typistSearching(before: "բարև ")
        typist.tap(.character("ս"))
        XCTAssertEqual(typist.send(.emojiChosen("❤️")).edits, [.insert("❤️")])
        typist.send(.emojiChosen("💌"))
        XCTAssertEqual(typist.document.text, "բարև ❤️💌")
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "ս")
    }

    func testReturnEndsTheSearchAndTheKeysTypeIntoTheFieldAgain() {
        var typist = typistSearching(before: "")
        typist.tap(.character("ս"))
        typist.send(.emojiChosen("❤️"))
        typist.tap(.returnKey)
        XCTAssertNil(typist.session.emojiSearchQuery)
        XCTAssertEqual(typist.session.state.surface, .keys)
        XCTAssertEqual(typist.document.text, "❤️")
        typist.tap(.character("ա"))
        XCTAssertEqual(typist.document.text, "❤️ա")
    }

    func testTheFieldsCapitalReturnsWhenTheSearchEnds() {
        var typist = typistSearching(before: "")
        typist.tap(.character("ս"))
        typist.tap(.returnKey)
        XCTAssertEqual(typist.session.shift, .once)
        XCTAssertEqual(typist.session.state.returnKey, .default)
        XCTAssertEqual(typist.document.text, "")
    }

    func testTheEmojiKeyLeavesTheSearchForThePanelWhichKeepsTheQuery() {
        var typist = typistSearching(before: "ա")
        typist.tap(.character("ս"))
        typist.tap(.emojiPanel)
        XCTAssertNil(typist.session.emojiSearchQuery)
        XCTAssertEqual(typist.session.state.surface, .emojiPanel)
        XCTAssertEqual(typist.session.emojiPanelQuery?.beforeCaret, "ս")
        typist.send(.emojiChosen("❤️"))
        XCTAssertEqual(typist.document.text, "ա❤️")
        typist.send(.emojiSearchOpened)
        typist.tap(.character("ի"))
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "սի")
        XCTAssertEqual(typist.document.text, "ա❤️")
    }

    func testAQueryEndedWithReturnOrTheLettersKeyIsForgotten() {
        var typist = typistSearching()
        typist.tap(.character("ս"))
        typist.tap(.returnKey)
        typist.tap(.emojiPanel)
        XCTAssertEqual(typist.session.emojiPanelQuery, DocumentContext())
        typist.send(.emojiSearchOpened)
        typist.tap(.character("ի"))
        typist.tap(.emojiPanel)
        typist.send(.emojiPanelClosed)
        typist.tap(.emojiPanel)
        XCTAssertEqual(typist.session.emojiPanelQuery, DocumentContext())
    }

    func testTheFieldChangingUnderTheSearchLeavesTheQueryAlone() {
        var typist = typistSearching(before: "ա")
        typist.tap(.character("ս"))
        XCTAssertNil(typist.session.contextChanged(DocumentContext(beforeCaret: "ուրիշ")))
        XCTAssertEqual(typist.session.emojiSearchQuery?.beforeCaret, "ս")
        typist.document = DocumentContext(beforeCaret: "ուրիշ")
        typist.tap(.returnKey)
        XCTAssertEqual(typist.session.knownContext.beforeCaret, "ուրիշ")
    }

    func testASlideOverTheLettersTypesNoWordIntoTheQuery() {
        var typist = typistSearching()
        typist.session.configuration.isSwipeTypingEnabled = true
        typist.send(.pressed(.character("ս"), at: FingerPoint(x: 10, y: 100)))
        XCTAssertFalse(typist.session.followsFingerTravel)
    }

    func testHeldDeleteEmptiesTheQueryAndLeavesTheField() {
        var typist = typistSearching(before: "բարև")
        for letter in ["ս", "ի", "ր", "տ"] { typist.tap(.character(letter)) }
        typist.hold(.delete, seconds: 2)
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext())
        XCTAssertEqual(typist.document.text, "բարև")
    }

    func testHoldingTheSpaceBarMovesTheQuerysCaret() {
        var typist = typistSearching(before: "բարև")
        for letter in ["ս", "ի", "ր"] { typist.tap(.character(letter)) }
        let delay = typist.send(.pressed(.space)).timerAfter!
        typist.time += delay
        typist.send(.timerFired)
        XCTAssertEqual(typist.session.state.surface, .caretTrackpad)
        typist.time += 1
        let outcome = typist.send(.dragged(to: FingerPoint(x: -2 * CaretModeMetrics.pointsPerCharacter, y: 0)))
        XCTAssertEqual(outcome.edits, [])
        XCTAssertNil(outcome.band)
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext(beforeCaret: "ս", afterCaret: "իր"))
        XCTAssertNil(typist.send(.released(.space)).band)
        XCTAssertEqual(typist.document.text, "բարև")
    }

    func testTheSearchFieldsOwnEditsAreTypedOnFrom() {
        var typist = typistSearching(before: "բարև")
        for letter in ["ս", "ի", "ր"] { typist.tap(.character(letter)) }
        let outcome = typist.send(.emojiSearchQueryEdited(DocumentContext(beforeCaret: "ս", selected: "ի", afterCaret: "ր")))
        XCTAssertEqual(outcome.edits, [])
        XCTAssertNil(outcome.band)
        typist.tap(.delete)
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext(beforeCaret: "ս", afterCaret: "ր"))
        typist.tap(.character("ա"))
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext(beforeCaret: "սա", afterCaret: "ր"))
        typist.send(.emojiSearchQueryEdited(DocumentContext()))
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.session.emojiSearchQuery, DocumentContext(beforeCaret: "բ"))
        XCTAssertEqual(typist.document.text, "բարև")
    }

    func testAnEditOfTheSearchFieldMeansNothingOutsideTheSearch() {
        var typist = Typist(before: "ա")
        let outcome = typist.send(.emojiSearchQueryEdited(DocumentContext(beforeCaret: "սիր")))
        XCTAssertEqual(outcome.edits, [])
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.document.text, "աբ")
    }

    func testCapsLockOfTheFieldSurvivesTheSearch() {
        var typist = Typist(before: "")
        typist.tap(.shift, pauseAfter: 0.1)
        typist.tap(.shift)
        XCTAssertEqual(typist.session.shift, .locked)
        typist.tap(.emojiPanel)
        typist.send(.emojiSearchOpened)
        XCTAssertEqual(typist.session.shift, .off)
        typist.tap(.returnKey)
        XCTAssertEqual(typist.session.shift, .locked)
    }

    func testSearchOpensOnlyFromThePanel() {
        var typist = Typist(before: "ա")
        typist.send(.emojiSearchOpened)
        XCTAssertNil(typist.session.emojiSearchQuery)
        typist.tap(.character("բ"))
        XCTAssertEqual(typist.document.text, "աբ")
    }

    func testClosingThePanelAsksForTheSuggestionsOfTheTextAsItIsNow() {
        var typist = typistWithPanelOpen(before: "բարև")
        typist.document = DocumentContext()
        XCTAssertNil(typist.session.contextChanged(typist.document))
        XCTAssertEqual(typist.send(.emojiPanelClosed).band, .suggest(nil))
    }
}

/// The panel's colours against iOS's own, as recorded over a plain app in reference/keyboard/…/armenian/emoji.
final class EmojiPanelColourTests: XCTestCase {
    private func recordedColours(_ table: String, _ appearance: KeyboardAppearance) throws -> [String: UInt32] {
        let file = Reference.phone.appendingPathComponent("armenian/emoji/\(table)-\(appearance == .light ? "light" : "dark").tsv")
        var colours: [String: UInt32] = [:]
        for row in try Reference.rows(file).dropFirst() where row.count > 6 {
            guard let colour = UInt32(row[6].dropFirst(), radix: 16) else { continue }
            colours[row[1]] = colour
        }
        return colours
    }

    func testEveryPanelColourIsTheOneIOSDraws() throws {
        for appearance in KeyboardAppearance.allCases {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            let panel = try recordedColours("panel", appearance)
            let search = try recordedColours("search", appearance)
            let backdrop = try XCTUnwrap(panel["keyboard background (most frequent colour under the categories)"])
            let pairs: [(String, KeyboardColour, UInt32?)] = [
                ("search field", palette.emojiSearchField, panel["search field (drawn box), value: corner radius of a circular fit"]),
                ("placeholder", palette.emojiSearchPlaceholder, panel["magnifier (drawn)"]),
                ("section title", palette.emojiSectionTitle, panel["section title «FREQUENTLY USED» (drawn, visible part)"]),
                ("section icon", palette.emojiSectionIcon, panel["Flags category icon, not selected (drawn)"]),
                ("shown section icon", palette.emojiShownSectionIcon, panel["Flags category icon, selected (drawn)"]),
                ("shown section disk", palette.emojiShownSectionDisk, panel["Flags category selected backdrop (drawn)"]),
                ("bar key", palette.emojiBarKey, panel["delete glyph (drawn)"]),
                ("query", palette.emojiSearchText, search["query text «կատ» (drawn, all glyphs)"]),
                ("nothing found", palette.emojiNothingFound, search["notice «No Results» (drawn)"]),
            ]
            for (name, ours, recorded) in pairs {
                let recorded = try XCTUnwrap(recorded, "\(appearance) \(name)")
                let shown = ours.composited(over: backdrop)
                for shift in [16, 8, 0] {
                    let difference = abs(Int((shown >> UInt32(shift)) & 0xFF) - Int((recorded >> UInt32(shift)) & 0xFF))
                    XCTAssertLessThanOrEqual(difference, 2, "\(appearance) \(name): \(String(shown, radix: 16)) against iOS's \(String(recorded, radix: 16))")
                }
            }
        }
    }

    func testTheQueryReadsOnItsFieldOverEveryBackdrop() throws {
        for appearance in KeyboardAppearance.allCases {
            let palette = KeyboardPalette(theme: .standard, appearance: appearance)
            for backdrop in try Reference.measuredBackdrops(appearance) {
                let field = palette.emojiSearchField.composited(over: backdrop)
                XCTAssertGreaterThanOrEqual(contrast(palette.emojiSearchText.composited(over: field), field), 4.5, "\(appearance) over \(String(backdrop, radix: 16))")
            }
        }
    }
}
