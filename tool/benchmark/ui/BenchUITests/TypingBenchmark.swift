import XCTest

/// Types a text on the real Armenian keyboard, optionally taking words from the suggestion bar.
/// Configuration arrives as environment variables (xcodebuild forwards `TEST_RUNNER_<NAME>` as `<NAME>`).
/// Every action prints a `BENCH,` line that the runner script collects.
final class TypingBenchmark: XCTestCase {
    private enum Page { case lowercase, uppercase, numeric }

    private struct KeyboardElement {
        let type: XCUIElement.ElementType
        let label: String
        let frame: CGRect
    }

    private struct LayoutAnchors {
        let characterAfterShift: String
        let itsRightNeighbour: String
        let keyWithYevCallout: String
    }

    private let layouts: [String: LayoutAnchors] = [
        "phonetic": LayoutAnchors(characterAfterShift: "զ", itsRightNeighbour: "ղ", keyWithYevCallout: "ե"),
        "western": LayoutAnchors(characterAfterShift: "զ", itsRightNeighbour: "ց", keyWithYevCallout: "ժ"),
        "typewriter": LayoutAnchors(characterAfterShift: "ժ", itsRightNeighbour: "դ", keyWithYevCallout: "ղ"),
    ]

    private let spaceLabel = "բացատ"
    private let numericSwitchLabel = "123"
    private let alphabeticSwitchLabel = "ԱԲԳ"
    private let wordDelimiters = Set("!.?,;:()[]{}<> \n")

    private var app: XCUIApplication!
    private var keyboardRoot: XCUIApplication!
    private var anchors: LayoutAnchors!
    private var screen = CGRect.zero
    private var keyCentersByPage: [Page: [String: CGPoint]] = [:]
    private var page = Page.lowercase
    private var isPageUncertain = true
    private var keystrokeCount = 0
    private var pickCount = 0
    private var unsupportedCharacters: [Character] = []

    override func setUp() {
        continueAfterFailure = false
    }

    func testTypeText() throws {
        let environment = ProcessInfo.processInfo.environment
        let textPath = try XCTUnwrap(environment["BENCH_TEXT"], "BENCH_TEXT is not set")
        var text = try String(contentsOfFile: textPath, encoding: .utf8).trimmingCharacters(in: .newlines)
        if let limit = environment["BENCH_MAX_CHARACTERS"].flatMap(Int.init), limit > 0 { text = String(text.prefix(limit)) }
        let picksSuggestions = environment["BENCH_MODE"] == "pick"
        anchors = try XCTUnwrap(layouts[environment["BENCH_LAYOUT"] ?? "phonetic"], "unknown BENCH_LAYOUT")

        app = XCUIApplication()
        app.launch()
        let editor = app.textViews["editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 20))
        screen = app.frame
        try locateKeyboard()

        let characters = Array(text)
        log("start", "characters=\(characters.count),mode=\(picksSuggestions ? "pick" : "type")")
        var index = 0
        while index < characters.count {
            let character = characters[index]
            try type(character, index: index)
            index += 1
            guard picksSuggestions, character.isLetter else { continue }
            let (word, wordEnd) = intendedWord(in: characters, endingAfter: index)
            guard wordEnd > index, let suggestion = visibleSuggestion(labelled: word) else { continue }
            tap(suggestion, kind: "pick", index: index)
            pickCount += 1
            index = wordEnd
            if index < characters.count, characters[index] == " " { index += 1 }
            isPageUncertain = true
        }

        let produced = (editor.value as? String) ?? ""
        let mismatch = zip(produced, text).enumerated().first { $0.element.0 != $0.element.1 }?.offset
        log("done", "keystrokes=\(keystrokeCount),picks=\(pickCount),unsupported=\(unsupportedCharacters.count),"
            + "produced_length=\(produced.count),expected_length=\(text.count),"
            + "matches=\(produced == text),first_mismatch=\(mismatch.map(String.init) ?? "none")")
        if produced != text, let mismatch {
            let start = max(0, mismatch - 12)
            log("mismatch", "expected=\(String(Array(text)[start..<min(text.count, mismatch + 12)])),"
                + "produced=\(String(Array(produced)[start..<min(produced.count, mismatch + 12)]))")
        }
    }

    // MARK: - Typing

    private func type(_ character: Character, index: Int) throws {
        let label = String(character)
        switch character {
        case " ":
            tap(try center(of: spaceLabel), kind: "space", index: index)
        case "\n":
            let space = try center(of: spaceLabel)
            tap(CGPoint(x: returnKeyX(), y: space.y), kind: "return", index: index)
            isPageUncertain = true
        case ",", "։":
            tap(try center(of: label), kind: "punctuation", index: index)
            if character == "։" { isPageUncertain = true }
        case "և":
            try show(.lowercase)
            press(try center(of: anchors.keyWithYevCallout), duration: 0.8, kind: "callout", index: index)
        case _ where character.isLetter && character.isLowercase:
            try show(.lowercase)
            tap(try center(of: label), kind: "letter", index: index)
        case _ where character.isLetter && character.isUppercase:
            try show(.uppercase)
            tap(try center(of: label), kind: "capital", index: index)
            page = .lowercase
            isPageUncertain = true
        default:
            try show(.numeric)
            guard let point = keyCentersByPage[.numeric]?[label] else {
                unsupportedCharacters.append(character)
                log("unsupported", "index=\(index)")
                try show(.lowercase)
                return
            }
            tap(point, kind: "symbol", index: index)
            isPageUncertain = true
        }
    }

    private func show(_ wanted: Page) throws {
        if isPageUncertain || keyCentersByPage[page] == nil { try scanKeyboard() }
        guard page != wanted else { return }
        switch (page, wanted) {
        case (.numeric, _):
            tap(try center(of: alphabeticSwitchLabel), kind: "switch", index: -1)
            try scanKeyboard()
            if page != wanted { try show(wanted) }
        case (_, .numeric):
            tap(try center(of: numericSwitchLabel), kind: "switch", index: -1)
            try scanKeyboard()
        default:
            tap(try shiftKeyCenter(), kind: "shift", index: -1)
            try scanKeyboard()
        }
        XCTAssertEqual(page, wanted, "keyboard did not reach the wanted page")
    }

    private func shiftKeyCenter() throws -> CGPoint {
        let centers = keyCentersByPage[.lowercase] ?? keyCentersByPage[.uppercase] ?? [:]
        let first = centers[anchors.characterAfterShift] ?? centers[anchors.characterAfterShift.uppercased()]
        let second = centers[anchors.itsRightNeighbour] ?? centers[anchors.itsRightNeighbour.uppercased()]
        let firstKey = try XCTUnwrap(first, "shift neighbour not found"), secondKey = try XCTUnwrap(second)
        return CGPoint(x: firstKey.x - (secondKey.x - firstKey.x), y: firstKey.y)
    }

    private func returnKeyX() -> CGFloat {
        screen.width * 0.9
    }

    private func center(of label: String) throws -> CGPoint {
        if keyCentersByPage[page] == nil { try scanKeyboard() }
        if let point = keyCentersByPage[page]?[label] { return point }
        try scanKeyboard()
        return try XCTUnwrap(keyCentersByPage[page]?[label], "no key labelled \(label) on the current page")
    }

    // MARK: - Reading the keyboard

    private func locateKeyboard() throws {
        let candidates = [app!, XCUIApplication(bundleIdentifier: "com.apple.springboard")]
        let deadline = Date().addingTimeInterval(20)
        repeat {
            for candidate in candidates where elements(in: candidate).contains(where: { $0.label == spaceLabel }) {
                keyboardRoot = candidate
                log("keyboard", "root=\(candidate === app ? "host" : "springboard")")
                try scanKeyboard()
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        } while Date() < deadline
        let labels = elements(in: app).map(\.label).filter { !$0.isEmpty }.prefix(60).joined(separator: "|")
        XCTFail("Armenian keyboard not found. Labels visible in the host app: \(labels)")
    }

    private func scanKeyboard() throws {
        let found = elements(in: keyboardRoot)
        let texts = found.filter { $0.type == .staticText && $0.frame.midY > screen.height * 0.45 }
        var centers: [String: CGPoint] = [:]
        // Hint characters are small texts in a key's corner; the key's own label is the larger frame.
        for element in texts.sorted(by: { $0.frame.height < $1.frame.height }) {
            centers[element.label] = CGPoint(x: element.frame.midX, y: element.frame.midY)
        }
        if centers["#+="] != nil {
            page = .numeric
        } else if centers[anchors.characterAfterShift.uppercased()] != nil {
            page = .uppercase
        } else if centers[anchors.characterAfterShift] != nil {
            page = .lowercase
        } else {
            XCTFail("could not recognise the keyboard page; labels: \(centers.keys.sorted().joined(separator: "|"))")
        }
        keyCentersByPage[page] = centers
        isPageUncertain = false
    }

    private func visibleSuggestion(labelled word: String) -> CGPoint? {
        let match = elements(in: keyboardRoot).first {
            $0.type == .button && $0.label == word && screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        }
        return match.map { CGPoint(x: $0.frame.midX, y: $0.frame.midY) }
    }

    private func elements(in application: XCUIApplication) -> [KeyboardElement] {
        guard let snapshot = try? application.snapshot() else { return [] }
        var result: [KeyboardElement] = []
        var pending: [XCUIElementSnapshot] = [snapshot]
        while let current = pending.popLast() {
            if !current.label.isEmpty {
                result.append(KeyboardElement(type: current.elementType, label: current.label, frame: current.frame))
            }
            pending.append(contentsOf: current.children)
        }
        return result
    }

    private func intendedWord(in characters: [Character], endingAfter index: Int) -> (String, Int) {
        var start = index
        while start > 0, !wordDelimiters.contains(characters[start - 1]) { start -= 1 }
        var end = index
        while end < characters.count, !wordDelimiters.contains(characters[end]) { end += 1 }
        while end > index, !characters[end - 1].isLetter { end -= 1 }
        return (String(characters[start..<end]), end)
    }

    // MARK: - Gestures and log

    private func tap(_ point: CGPoint, kind: String, index: Int) {
        let started = Date().timeIntervalSince1970
        coordinate(point).tap()
        keystrokeCount += 1
        log("key", "\(index),\(kind),\(String(format: "%.3f", started)),\(String(format: "%.3f", Date().timeIntervalSince1970))")
    }

    private func press(_ point: CGPoint, duration: TimeInterval, kind: String, index: Int) {
        let started = Date().timeIntervalSince1970
        coordinate(point).press(forDuration: duration)
        keystrokeCount += 1
        log("key", "\(index),\(kind),\(String(format: "%.3f", started)),\(String(format: "%.3f", Date().timeIntervalSince1970))")
    }

    private func coordinate(_ point: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y))
    }

    private func log(_ event: String, _ fields: String) {
        print("BENCH,\(event),\(fields)")
    }
}
