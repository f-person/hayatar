import Foundation
import XCTest
@testable import HayatarKeyboardCore

enum Reference {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let keyboards = repository.appendingPathComponent("reference/keyboard")
    static let phone = keyboards.appendingPathComponent("iphone-18-pro-ios27.2")
    static let phoneLandscape = keyboards.appendingPathComponent("iphone-18-pro-landscape-ios27.2")

    /// A simulator in one orientation on which iOS Armenian's keys were measured.
    struct ArmenianRun {
        let name: String
        let folder: URL
        let screen: DeviceScreen
        let pixelsPerPoint: Double
    }

    /// Every run that recorded its screen: `screen.tsv` holds width, height and pixels per point.
    static func armenianRuns() throws -> [ArmenianRun] {
        try FileManager.default.contentsOfDirectory(at: keyboards, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { folder in
                let screenFile = folder.appendingPathComponent("screen.tsv")
                let keysFile = folder.appendingPathComponent("armenian/metrics-light/keyboardType.default.tsv")
                guard FileManager.default.fileExists(atPath: screenFile.path), FileManager.default.fileExists(atPath: keysFile.path),
                      let screen = try rows(screenFile).first?.compactMap(Double.init), screen.count == 3 else { return nil }
                return ArmenianRun(
                    name: folder.lastPathComponent, folder: folder, screen: DeviceScreen(width: screen[0], height: screen[1]),
                    pixelsPerPoint: screen[2])
            }
    }

    static func rows(_ file: URL) throws -> [[String]] {
        try String(contentsOf: file, encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: true)
            .filter { !$0.hasPrefix("#") }
            .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    }

    /// A file of `rows` whose first row names the columns.
    struct Table {
        let rows: [[String]]
        private let column: [String: Int]

        init(_ file: URL) throws {
            let all = try Reference.rows(file)
            column = Dictionary(uniqueKeysWithValues: all[0].enumerated().map { ($1, $0) })
            rows = Array(all.dropFirst())
        }

        func text(_ row: [String], _ name: String) -> String { row[column[name]!] }
        func number(_ row: [String], _ name: String) -> Double { Double(text(row, name)) ?? 0 }
        /// `#RRGGBB`, or nil for an empty cell.
        func colour(_ row: [String], _ name: String) -> UInt32? { UInt32(text(row, name).dropFirst(), radix: 16) }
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
        let table = try Table(run.appendingPathComponent("\(keyboard)/metrics-\(appearance)/\(state).tsv"))
        return table.rows.map { row in
            MeasuredKey(
                name: table.text(row, "name"),
                drawn: KeyRectangle(
                    x: table.number(row, "key_x"), y: table.number(row, "key_y"),
                    width: table.number(row, "key_width"), height: table.number(row, "key_height")),
                background: table.colour(row, "background"), face: table.colour(row, "face"), glyph: table.colour(row, "glyph"),
                cornerRadius: table.number(row, "corner_radius"))
        }
    }

    /// The palette roles iOS was measured to draw over more than one backdrop.
    enum MeasuredSurface: String, CaseIterable {
        case keyFace, pressedFace, trackpadKeyFace, suggestionText, suggestionDivider

        var role: KeyPath<KeyboardPalette, KeyboardColour> {
            switch self {
            case .keyFace: return \.keyFace
            case .pressedFace: return \.pressedFace
            case .trackpadKeyFace: return \.trackpadKeyFace
            case .suggestionText: return \.suggestionText
            case .suggestionDivider: return \.suggestionDivider
            }
        }
    }

    /// An iOS surface over the keyboard background iOS drew where the app was filled with `appColour`.
    struct SurfaceOverBackdrop {
        let appearance: KeyboardAppearance
        let appColour: UInt32
        let surface: MeasuredSurface
        let background: UInt32
        let surfaceColour: UInt32
    }

    struct UnreadableCell: Error {
        let column: String
        let text: String
    }

    static func surfacesOverBackdrops() throws -> [SurfaceOverBackdrop] {
        let table = try Table(phone.appendingPathComponent("over-backdrops.tsv"))
        return try table.rows.map { row in
            func colour(_ name: String) throws -> UInt32 {
                guard let colour = table.colour(row, name) else { throw UnreadableCell(column: name, text: table.text(row, name)) }
                return colour
            }
            let appearance = try Reference.appearance(table.text(row, "appearance"))
            guard let surface = MeasuredSurface(rawValue: table.text(row, "surface")) else {
                throw UnreadableCell(column: "surface", text: table.text(row, "surface"))
            }
            return SurfaceOverBackdrop(
                appearance: appearance, appColour: try colour("behind"), surface: surface, background: try colour("background"),
                surfaceColour: try colour("colour"))
        }
    }

    static func appearance(_ text: String) throws -> KeyboardAppearance {
        switch text {
        case "light": return .light
        case "dark": return .dark
        default: throw UnreadableCell(column: "appearance", text: text)
        }
    }

    /// iOS Armenian's «Ա» in the space bar's corner, in one capture.
    struct MeasuredLanguageMark {
        let appearance: KeyboardAppearance
        let appColour: UInt32
        let state: String
        let face: UInt32
        let mark: UInt32
        let drawn: KeyRectangle
        /// From the key measurements of the same capture, which exist over a white app in light and a black one in dark.
        let spaceKey: KeyRectangle?
    }

    static func measuredLanguageMarks(_ run: URL) throws -> [MeasuredLanguageMark] {
        let table = try Table(run.appendingPathComponent("armenian/language-mark.tsv"))
        return try table.rows.map { row in
            func colour(_ name: String) throws -> UInt32 {
                guard let colour = table.colour(row, name) else { throw UnreadableCell(column: name, text: table.text(row, name)) }
                return colour
            }
            let appColour = try colour("behind")
            let state = table.text(row, "state")
            let metricsFolder: String? = appColour == 0xFFFFFF ? "light" : appColour == 0x000000 ? "dark" : nil
            let spaceKey = try metricsFolder.flatMap { folder in
                try measuredKeys(run, keyboard: "armenian", state: state, appearance: folder).first { $0.name == "space" }?.drawn
            }
            return MeasuredLanguageMark(
                appearance: try appearance(table.text(row, "appearance")), appColour: appColour, state: state,
                face: try colour("face"), mark: try colour("mark"),
                drawn: KeyRectangle(
                    x: table.number(row, "mark_x"), y: table.number(row, "mark_y"),
                    width: table.number(row, "mark_width"), height: table.number(row, "mark_height")),
                spaceKey: spaceKey)
        }
    }

    /// Every keyboard background iOS was measured to draw in the appearance, over plain and coloured apps.
    static func measuredBackdrops(_ appearance: KeyboardAppearance) throws -> [UInt32] {
        Array(Set(try surfacesOverBackdrops().filter { $0.appearance == appearance }.map(\.background))).sorted()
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
                   accuracy tolerance: Double = pixelTolerance, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(placed.x, measured.x, accuracy: tolerance, "\(name) x", file: file, line: line)
    XCTAssertEqual(placed.width, measured.width, accuracy: tolerance, "\(name) width", file: file, line: line)
    XCTAssertEqual(placed.y + verticalOffset, measured.y, accuracy: tolerance, "\(name) y", file: file, line: line)
    XCTAssertEqual(placed.height, measured.height, accuracy: tolerance, "\(name) height", file: file, line: line)
}

enum Fixture {
    /// The iPhone 18 Pro's, which most of the reference was measured on.
    static let screen = DeviceScreen(width: 402, height: 874)
    static let screenOnItsSide = DeviceScreen(width: 874, height: 402)

    /// The settings the app ships with.
    static func settings(
        _ letterLayout: LetterLayout = .phonetic, colonKey: String? = "։", vyunKey: VyunKey = .letter
    ) -> KeyboardSettings {
        KeyboardSettings(
            letterLayout: letterLayout, vyunKey: vyunKey, commaKey: ",", commaAlternatives: ",«»—՟()՚".map(String.init),
            colonKey: colonKey, colonAlternatives: "։,՞֊՛՝՜".map(String.init), showsHints: true, showsEmojiKey: false)
    }

    static func state(page: KeyboardPage = .letters, shift: ShiftState = .off) -> KeyboardState {
        KeyboardState(page: page, shift: shift, keyboardKind: .standard, returnKey: .default, isReturnEnabled: true)
    }
}
