import Foundation
import XCTest
@testable import HayatarKeyboardCore

enum Reference {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let keyboards = repository.appendingPathComponent("reference/keyboard")
    static let phone = keyboards.appendingPathComponent("iphone-18-pro-ios27.2")
    static let phoneLandscape = keyboards.appendingPathComponent("iphone-18-pro-landscape-ios27.2")

    static func rows(_ file: URL) throws -> [[String]] {
        try String(contentsOf: file, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: true)
            .filter { !$0.hasPrefix("#") }
            .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    }

    struct MeasuredKey {
        let name: String
        let drawn: KeyRectangle
        let background: UInt32?
        let face: UInt32?
        let glyph: UInt32?
        let cornerRadius: Double
    }

    static func measuredKeys(_ run: URL, keyboard: String, state: String, appearance: String = "light") throws -> [MeasuredKey] {
        let table = try rows(run.appendingPathComponent("\(keyboard)/metrics-\(appearance)/\(state).tsv"))
        let column = Dictionary(uniqueKeysWithValues: table[0].enumerated().map { ($1, $0) })
        func colour(_ row: [String], _ name: String) -> UInt32? { UInt32(row[column[name]!].dropFirst(), radix: 16) }
        func number(_ row: [String], _ name: String) -> Double { Double(row[column[name]!]) ?? 0 }
        return table.dropFirst().map { row in
            MeasuredKey(
                name: row[column["name"]!],
                drawn: KeyRectangle(
                    x: number(row, "key_x"), y: number(row, "key_y"),
                    width: number(row, "key_width"), height: number(row, "key_height")),
                background: colour(row, "background"), face: colour(row, "face"), glyph: colour(row, "glyph"),
                cornerRadius: number(row, "corner_radius"))
        }
    }

    struct InputState {
        let field: FieldTraits
        let document: DocumentContext
    }

    static func inputStates() throws -> [String: InputState] {
        var states: [String: InputState] = [:]
        for row in try rows(keyboards.appendingPathComponent("input-states.tsv")) {
            let traits = row[6]
            var field = FieldTraits()
            if traits.contains("autocapitalizationType = .words") { field.autocapitalization = .words }
            if traits.contains("autocapitalizationType = .allCharacters") { field.autocapitalization = .allCharacters }
            if traits.contains("autocapitalizationType = .none") { field.autocapitalization = .none }
            if traits.contains("keyboardType = .numbersAndPunctuation") { field.keyboardKind = .numbersAndPunctuation }
            if traits.contains("keyboardType = .emailAddress") { field.keyboardKind = .emailAddress }
            states[row[0]] = InputState(field: field, document: document(row[7]))
        }
        return states
    }

    /// `"Hello [world]│ again"`: brackets hold the selection, │ is the caret, ⏎ a line break.
    static func document(_ description: String) -> DocumentContext {
        guard description != "empty" else { return DocumentContext() }
        let text = String(description.dropFirst().dropLast()).replacingOccurrences(of: "⏎", with: "\n")
        if let open = text.firstIndex(of: "["), let close = text.lastIndex(of: "]") {
            return DocumentContext(
                beforeCaret: String(text[..<open]),
                selected: String(text[text.index(after: open)..<close]),
                afterCaret: String(text[text.index(after: close)...]))
        }
        let caret = text.firstIndex(of: "│") ?? text.endIndex
        return DocumentContext(
            beforeCaret: String(text[..<caret]),
            afterCaret: caret == text.endIndex ? "" : String(text[text.index(after: caret)...]))
    }
}

let pixelTolerance = 1.0 / 3 + 0.01

func assertSameBox(_ placed: KeyRectangle, _ measured: KeyRectangle, verticalOffset: Double, _ name: String,
                   file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(placed.x, measured.x, accuracy: pixelTolerance, "\(name) x", file: file, line: line)
    XCTAssertEqual(placed.width, measured.width, accuracy: pixelTolerance, "\(name) width", file: file, line: line)
    XCTAssertEqual(placed.y + verticalOffset, measured.y, accuracy: pixelTolerance, "\(name) y", file: file, line: line)
    XCTAssertEqual(placed.height, measured.height, accuracy: pixelTolerance, "\(name) height", file: file, line: line)
}

enum Fixture {
    /// The settings the app ships with.
    static func settings(
        _ letterLayout: LetterLayout = .phonetic, colonKey: String? = "։", vyunKey: VyunKey = .letter
    ) -> KeyboardSettings {
        KeyboardSettings(
            letterLayout: letterLayout, vyunKey: vyunKey, commaKey: ",", commaAlternatives: ",«»—՟()՚".map(String.init),
            colonKey: colonKey, colonAlternatives: "։,՞֊՛՝՜".map(String.init), showsHints: true)
    }

    static func state(page: KeyboardPage = .letters, shift: ShiftState = .off) -> KeyboardState {
        KeyboardState(page: page, shift: shift, keyboardKind: .standard, returnKey: .default, isReturnEnabled: true)
    }
}
