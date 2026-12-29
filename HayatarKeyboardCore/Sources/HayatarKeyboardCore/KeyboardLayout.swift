import Foundation

public struct LayoutRequest: Hashable, Sendable {
    public var width: Double
    /// Room kept clear on each side, as beside the sensor housing in landscape.
    public var sideInset: Double
    public var scale: Double
    public var metrics: KeyMetrics
    public var settings: KeyboardSettings
    public var state: KeyboardState
    public var showsNextKeyboardKey: Bool
    public var form: KeyboardForm

    public init(
        width: Double, sideInset: Double, scale: Double, metrics: KeyMetrics,
        settings: KeyboardSettings, state: KeyboardState, showsNextKeyboardKey: Bool, form: KeyboardForm = .phone
    ) {
        self.width = width
        self.sideInset = sideInset
        self.scale = scale
        self.metrics = metrics
        self.settings = settings
        self.state = state
        self.showsNextKeyboardKey = showsNextKeyboardKey
        self.form = form
    }
}

/// The keyboard iOS would show in this place: a phone's, the phone's keyboard an iPad floats, or an iPad's across its screen.
public enum KeyboardForm: Hashable, Sendable {
    case phone
    case floating
    case pad

    /// iOS floats a keyboard 320 pt wide on an iPad; the narrowest across a screen is a split view's.
    public static let narrowestPadWidth = 500.0

    public init(onPad: Bool, keyboardWidth: Double) {
        if !onPad {
            self = .phone
        } else {
            self = keyboardWidth >= Self.narrowestPadWidth ? .pad : .floating
        }
    }
}

public struct KeyboardLayout: Hashable, Sendable {
    public let keys: [PlacedKey]
    public let languageMark: LanguageMark?
    public let surface: KeyboardSurface
    public let width: Double
    public let height: Double
    public let glyphSizes: GlyphSizes
    private let tapAttribution: TapAttribution

    public init(_ request: LayoutRequest) {
        let rows = KeyboardRow.rows(for: request)
        keys = KeyboardRow.place(
            rows, page: request.state.page, width: request.width, sideInset: request.sideInset,
            scale: request.scale, metrics: request.metrics)
        languageMark = LanguageMark(over: keys, request: request)
        surface = request.state.surface
        tapAttribution = TapAttribution(cells: keys.map(\.cell))
        width = request.width
        height = request.metrics.suggestionBandHeight + Double(rows.count) * request.metrics.rowHeight
        glyphSizes = request.metrics.glyphSizes
    }

    /// `bonuses` are those of `tapBonuses(favouring:)` for this layout, or nil to go by position alone.
    public func key(atX x: Double, y: Double, bonuses: [Double]? = nil) -> PlacedKey? {
        tapAttribution.indexOfCell(atX: x, y: y, bonuses: bonuses).map { keys[$0] }
    }

    /// How much each key is favoured when a tap falls between keys, from the share of each letter being typed
    /// next. Only the letters of the letters page are weighed, around their own average, so a likely letter
    /// gains from an unlikely neighbour and the other keys keep their place. Nil when nothing would be weighed.
    public func tapBonuses(favouring odds: [String: Double]) -> [Double]? {
        var logarithms: [Double?] = keys.map { key in
            guard key.id.page == .letters, case .character(let letter) = key.role, let share = odds[letter], share > 0 else { return nil }
            return log(share)
        }
        let weighed = logarithms.compactMap { $0 }
        guard weighed.count > 1 else { return nil }
        let average = weighed.reduce(0, +) / Double(weighed.count)
        let limit = LikelyLetterWeighting.largestBoundaryShift * tapAttribution.narrowestCellWidth
        for index in logarithms.indices {
            logarithms[index] = logarithms[index].map { min(max(2 * LikelyLetterWeighting.touchVariance * ($0 - average), -limit), limit) }
        }
        return logarithms.map { $0 ?? 0 }
    }

    public func key(_ id: KeyID) -> PlacedKey? {
        keys.first { $0.id == id }
    }
}

/// Measured against iOS English (reference/keyboard/…/english/tap-attribution): a spread of about 8 pt explains
/// its boundaries best, and its largest shift was 9 pt.
public enum LikelyLetterWeighting {
    /// The spread of a finger around the key it means, squared, in points.
    public static let touchVariance = 60.0
    /// The furthest a boundary between two letters may move from its place, in points.
    public static let largestBoundaryShift = 8.0
}

/// A half pixel goes up, as on iOS, also when the sums that led to it left it a hair under the half.
func snappedToPixels(_ value: Double, scale: Double) -> Double { (value * scale + 0.5 + 1e-9).rounded(.down) / scale }

struct KeySpecification {
    var role: KeyRole
    var face: KeyFace
    var style: KeyStyle = .standard
    var isEnabled = true
    var heldAlternatives: [String] = []
    var hint: String?
}

enum RowShare {
    case tenths(Double)
    case remainder
}

enum KeyboardRow {
    /// Keys of one width, centered: a column of the grid, or without one no wider than a tenth of the row.
    case centered([KeySpecification], grid: LetterGrid? = nil)
    /// Centered keys between one key at each edge of the row.
    case flanked(leading: KeySpecification, center: [KeySpecification], trailing: KeySpecification, grid: LetterGrid? = nil)
    /// A share without a key stays empty.
    case shared([(key: KeySpecification?, share: RowShare)])

    static let columnsOfStandardRow = 10.0

    static func place(
        _ rows: [KeyboardRow], page: KeyboardPage, width: Double, sideInset: Double, scale: Double, metrics: KeyMetrics
    ) -> [PlacedKey] {
        let rowLeft = sideInset + metrics.rowSideInset
        let rowWidth = width - 2 * rowLeft
        let rowRight = rowLeft + rowWidth
        let standardCell = rowWidth / columnsOfStandardRow
        func snapped(_ value: Double) -> Double { snappedToPixels(value, scale: scale) }

        var placedKeys: [PlacedKey] = []
        for (rowIndex, row) in rows.enumerated() {
            var cells: [(key: KeySpecification, left: Double, right: Double)] = []
            func appendRun(_ keys: [KeySpecification], from start: Double, cell: Double) {
                for (index, key) in keys.enumerated() {
                    let left = start + Double(index) * cell
                    cells.append((key, left, left + cell))
                }
            }
            switch row {
            case .centered(let keys, let grid):
                let cell = grid.map { rowWidth / $0.columnCount } ?? min(standardCell, rowWidth / Double(keys.count))
                appendRun(keys, from: rowLeft + (rowWidth - Double(keys.count) * cell) / 2, cell: cell)
            case .flanked(let leading, let center, let trailing, let grid):
                let cell = grid.map { rowWidth / $0.columnCount } ?? min(standardCell, rowWidth / Double(center.count + 2))
                let centerLeft = rowLeft + (rowWidth - Double(center.count) * cell) / 2
                let flank = min(grid.map { $0.flankWidthInColumns * cell } ?? metrics.flankShareOfRow * rowWidth, centerLeft - rowLeft)
                cells.append((leading, rowLeft, rowLeft + flank))
                appendRun(center, from: centerLeft, cell: cell)
                cells.append((trailing, rowRight - flank, rowRight))
            case .shared(let entries):
                var fixedTenths = 0.0
                var remainderCount = 0.0
                for entry in entries {
                    switch entry.share {
                    case .tenths(let tenths): fixedTenths += tenths
                    case .remainder: remainderCount += 1
                    }
                }
                var left = rowLeft
                for entry in entries {
                    let tenths: Double
                    switch entry.share {
                    case .tenths(let fixed): tenths = fixed
                    case .remainder: tenths = (columnsOfStandardRow - fixedTenths) / remainderCount
                    }
                    let right = left + tenths * standardCell
                    if let key = entry.key { cells.append((key, left, right)) }
                    left = right
                }
            }
            let rowTop = metrics.suggestionBandHeight + Double(rowIndex) * metrics.rowHeight
            for (column, cell) in cells.enumerated() {
                let drawnLeft = snapped(cell.left + metrics.keySideInset)
                let drawnRight = snapped(cell.right - metrics.keySideInset)
                let drawnTop = snapped(rowTop + metrics.keyTopInset)
                placedKeys.append(PlacedKey(
                    id: KeyID(page: page, row: rowIndex, column: column),
                    role: cell.key.role,
                    face: cell.key.face,
                    style: cell.key.style,
                    isEnabled: cell.key.isEnabled,
                    heldAlternatives: cell.key.heldAlternatives,
                    hint: cell.key.hint,
                    drawn: KeyRectangle(
                        x: drawnLeft, y: drawnTop, width: drawnRight - drawnLeft,
                        height: snapped(rowTop + metrics.keyTopInset + metrics.keyHeight) - drawnTop),
                    cell: KeyRectangle(x: cell.left, y: rowTop, width: cell.right - cell.left, height: metrics.rowHeight)))
            }
        }
        return placedKeys
    }
}

extension KeyboardRow {
    static func rows(for request: LayoutRequest) -> [KeyboardRow] {
        let state = request.state, settings = request.settings
        let characterRows: [[KeySpecification]]
        let leading: KeySpecification
        let grid: LetterGrid?
        switch state.page {
        case .letters:
            switch (request.form, settings.letterLayout.padArrangement) {
            case (.pad, .iosArmenian): return iosArmenianPadRows(for: request)
            case (.pad, .asOnAPhone), (.phone, _), (.floating, _): break
            }
            grid = settings.letterLayout.sharedGrid
            characterRows = letterKeys(for: request)
            leading = shiftKey(state.shift)
        case .numbers, .symbols:
            let isNumbers = state.page == .numbers
            grid = nil
            characterRows = (isNumbers ? SecondaryPages.numbers : SecondaryPages.symbols).map { row in
                row.map { characterKey($0, heldAlternatives: SecondaryPages.heldAlternatives(for: $0), state: state) }
            }
            leading = isNumbers
                ? KeySpecification(role: .pageSwitch(.symbols), face: .text("#+="))
                : numbersPageKey
        }
        var rows = characterRows.dropLast().map { KeyboardRow.centered($0, grid: grid) }
        rows.append(.flanked(leading: leading, center: characterRows[characterRows.count - 1], trailing: deleteKey, grid: grid))
        rows.append(bottomRow(for: request))
        return rows
    }

    private static let deleteKey = KeySpecification(role: .delete, face: .symbol(.delete))
    private static let spaceKey = KeySpecification(role: .space, face: .blank)
    private static let emojiKey = KeySpecification(role: .emojiPanel, face: .symbol(.emoji))
    private static let nextKeyboardKey = KeySpecification(role: .nextKeyboard, face: .symbol(.nextKeyboard))
    private static let numbersPageKey = KeySpecification(role: .pageSwitch(.numbers), face: .text("123"))

    private static func characterKey(_ text: String, heldAlternatives: [String], state: KeyboardState) -> KeySpecification {
        KeySpecification(
            role: .character(text), face: .text(state.shift.typedText(text, on: state.page)),
            heldAlternatives: heldAlternatives.map { state.shift.typedText($0, on: state.page) })
    }

    private static func letterKeys(for request: LayoutRequest) -> [[KeySpecification]] {
        let letterLayout = request.settings.letterLayout
        return letterLayout.letterRows(vyunKey: request.settings.vyunKey).map { row in
            row.map { letter in
                var key = characterKey(letter, heldAlternatives: letterLayout.heldAlternatives(forLetter: letter), state: request.state)
                key.hint = request.settings.showsHints ? letterLayout.hint(forLetter: letter) : nil
                return key
            }
        }
    }

    private static func commaKey(for request: LayoutRequest) -> KeySpecification {
        characterKey(request.settings.commaKey, heldAlternatives: request.settings.commaAlternatives, state: request.state)
    }

    private static func colonKey(for request: LayoutRequest) -> KeySpecification? {
        request.settings.colonKey.map { characterKey($0, heldAlternatives: request.settings.colonAlternatives, state: request.state) }
    }

    private static func emailKeys(for request: LayoutRequest) -> [KeySpecification] {
        ["@", "."].map { characterKey($0, heldAlternatives: [], state: request.state) }
    }

    private static func shiftKey(_ shift: ShiftState) -> KeySpecification {
        let symbol: KeySymbol
        switch shift {
        case .off: symbol = .shift
        case .once: symbol = .shiftOnce
        case .locked: symbol = .capsLock
        }
        return KeySpecification(role: .shift, face: .symbol(symbol))
    }

    private static func returnKey(_ state: KeyboardState) -> KeySpecification {
        KeySpecification(
            role: .returnKey, face: .symbol(state.returnKey.symbol), style: state.returnKey.style, isEnabled: state.isReturnEnabled)
    }

    private static func bottomRow(for request: LayoutRequest) -> KeyboardRow {
        let state = request.state
        let pageSwitch = state.page == .letters
            ? numbersPageKey : KeySpecification(role: .pageSwitch(.letters), face: .text("ԱԲԳ"))
        var spaceWithEmojiKey: [(key: KeySpecification?, share: RowShare)] = [(spaceKey, .remainder)]
        if request.settings.showsEmojiKey {
            spaceWithEmojiKey.insert((emojiKey, .tenths(1)), at: 0)
        }
        var entries: [(key: KeySpecification?, share: RowShare)] = []
        if request.showsNextKeyboardKey {
            entries.append((pageSwitch, .tenths(1.25)))
            entries.append((nextKeyboardKey, .tenths(1.25)))
        } else {
            entries.append((pageSwitch, .tenths(1.5)))
        }
        if state.keyboardKind == .emailAddress {
            entries += spaceWithEmojiKey
            entries += emailKeys(for: request).map { ($0, .tenths(1)) }
        } else {
            entries.append((commaKey(for: request), .tenths(1)))
            entries += spaceWithEmojiKey
            if let colonKey = colonKey(for: request) {
                entries.append((colonKey, .tenths(1)))
            }
        }
        entries.append((returnKey(state), .tenths(request.metrics.returnKeyTenths)))
        return .shared(entries)
    }

    /// Widths iOS Armenian gives its keys across an iPad up to 11 inches, in letter keys: the first row holds 12.25.
    private enum IOSArmenianPadWidth {
        static let firstRow = 12.25
        static let secondRowLead = 0.25
        static let thirdRowLead = 0.5
        static let shift = 1.625
        static let pageKey = 1.375
        static let emojiOrNextKeyboardKey = 1.08
    }

    private static func iosArmenianPadRows(for request: LayoutRequest) -> [KeyboardRow] {
        typealias Width = IOSArmenianPadWidth
        typealias Entry = (key: KeySpecification?, share: RowShare)
        func letterKeysWide(_ width: Double) -> RowShare { .tenths(width * columnsOfStandardRow / Width.firstRow) }
        func letterWide(_ keys: [KeySpecification]) -> [Entry] { keys.map { ($0, letterKeysWide(1)) } }
        let letters = letterKeys(for: request).map(letterWide)
        let shift = shiftKey(request.state.shift)

        var fourthRow: [Entry] = [(shift, letterKeysWide(Width.shift))] + letters[3] + letterWide([commaKey(for: request)])
        if let colonKey = colonKey(for: request) {
            fourthRow += letterWide([colonKey])
        }
        fourthRow.append((shift, .remainder))

        var bottomRow: [Entry] = []
        if request.settings.showsEmojiKey {
            bottomRow.append((emojiKey, letterKeysWide(Width.emojiOrNextKeyboardKey)))
        }
        bottomRow.append((numbersPageKey, letterKeysWide(Width.pageKey)))
        if request.showsNextKeyboardKey {
            bottomRow.append((nextKeyboardKey, letterKeysWide(Width.emojiOrNextKeyboardKey)))
        }
        bottomRow.append((spaceKey, .remainder))
        if request.state.keyboardKind == .emailAddress {
            bottomRow += letterWide(emailKeys(for: request))
        }
        bottomRow.append((numbersPageKey, letterKeysWide(Width.pageKey)))

        return [
            .shared(letters[0] + [(deleteKey, .remainder)]),
            .shared([(nil, letterKeysWide(Width.secondRowLead))] + letters[1]),
            .shared([(nil, letterKeysWide(Width.thirdRowLead))] + letters[2] + [(returnKey(request.state), .remainder)]),
            .shared(fourthRow),
            .shared(bottomRow),
        ]
    }
}
