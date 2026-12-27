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

    public init(
        width: Double, sideInset: Double, scale: Double, metrics: KeyMetrics,
        settings: KeyboardSettings, state: KeyboardState, showsNextKeyboardKey: Bool
    ) {
        self.width = width
        self.sideInset = sideInset
        self.scale = scale
        self.metrics = metrics
        self.settings = settings
        self.state = state
        self.showsNextKeyboardKey = showsNextKeyboardKey
    }
}

public struct KeyboardLayout: Hashable, Sendable {
    public let keys: [PlacedKey]
    public let languageMark: LanguageMark?
    public let surface: KeyboardSurface
    public let width: Double
    public let height: Double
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

func snappedToPixels(_ value: Double, scale: Double) -> Double { (value * scale + 0.5).rounded(.down) / scale }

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
    /// Keys of one width, no wider than a tenth of the row, centered.
    case centered([KeySpecification])
    /// Centered keys between one key at each edge of the row.
    case flanked(leading: KeySpecification, center: [KeySpecification], trailing: KeySpecification)
    case shared([(key: KeySpecification, share: RowShare)])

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
            case .centered(let keys):
                let cell = min(standardCell, rowWidth / Double(keys.count))
                appendRun(keys, from: rowLeft + (rowWidth - Double(keys.count) * cell) / 2, cell: cell)
            case .flanked(let leading, let center, let trailing):
                let cell = min(standardCell, rowWidth / Double(center.count + 2))
                let centerLeft = rowLeft + (rowWidth - Double(center.count) * cell) / 2
                let flank = min(metrics.flankShareOfRow * rowWidth, centerLeft - rowLeft)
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
                    cells.append((entry.key, left, right))
                    left = right
                }
            }
            let rowTop = metrics.suggestionBandHeight + Double(rowIndex) * metrics.rowHeight
            for (column, cell) in cells.enumerated() {
                let drawnLeft = snapped(cell.left + metrics.keySideInset)
                let drawnRight = snapped(cell.right - metrics.keySideInset)
                placedKeys.append(PlacedKey(
                    id: KeyID(page: page, row: rowIndex, column: column),
                    role: cell.key.role,
                    face: cell.key.face,
                    style: cell.key.style,
                    isEnabled: cell.key.isEnabled,
                    heldAlternatives: cell.key.heldAlternatives,
                    hint: cell.key.hint,
                    drawn: KeyRectangle(
                        x: drawnLeft, y: snapped(rowTop + metrics.keyTopInset),
                        width: drawnRight - drawnLeft, height: metrics.keyHeight),
                    cell: KeyRectangle(x: cell.left, y: rowTop, width: cell.right - cell.left, height: metrics.rowHeight)))
            }
        }
        return placedKeys
    }
}

extension KeyboardRow {
    static func rows(for request: LayoutRequest) -> [KeyboardRow] {
        let state = request.state
        func character(_ text: String, heldAlternatives: [String]) -> KeySpecification {
            KeySpecification(
                role: .character(text), face: .text(state.shift.typedText(text, on: state.page)),
                heldAlternatives: heldAlternatives.map { state.shift.typedText($0, on: state.page) })
        }
        let characterRows: [[KeySpecification]]
        let leading: KeySpecification
        switch state.page {
        case .letters:
            let letterLayout = request.settings.letterLayout
            characterRows = letterLayout.letterRows(vyunKey: request.settings.vyunKey).map { row in
                row.map { letter in
                    var key = character(letter, heldAlternatives: letterLayout.heldAlternatives(forLetter: letter))
                    key.hint = request.settings.showsHints ? letterLayout.hint(forLetter: letter) : nil
                    return key
                }
            }
            let shiftSymbol: KeySymbol
            switch state.shift {
            case .off: shiftSymbol = .shift
            case .once: shiftSymbol = .shiftOnce
            case .locked: shiftSymbol = .capsLock
            }
            leading = KeySpecification(role: .shift, face: .symbol(shiftSymbol))
        case .numbers, .symbols:
            let isNumbers = state.page == .numbers
            characterRows = (isNumbers ? SecondaryPages.numbers : SecondaryPages.symbols).map { row in
                row.map { character($0, heldAlternatives: SecondaryPages.heldAlternatives(for: $0)) }
            }
            leading = isNumbers
                ? KeySpecification(role: .pageSwitch(.symbols), face: .text("#+="))
                : KeySpecification(role: .pageSwitch(.numbers), face: .text("123"))
        }
        var rows = characterRows.dropLast().map(KeyboardRow.centered)
        rows.append(.flanked(
            leading: leading, center: characterRows[characterRows.count - 1],
            trailing: KeySpecification(role: .delete, face: .symbol(.delete))))
        rows.append(bottomRow(for: request, character: character))
        return rows
    }

    private static func bottomRow(
        for request: LayoutRequest, character: (String, [String]) -> KeySpecification
    ) -> KeyboardRow {
        let state = request.state
        let settings = request.settings
        let pageSwitch = state.page == .letters
            ? KeySpecification(role: .pageSwitch(.numbers), face: .text("123"))
            : KeySpecification(role: .pageSwitch(.letters), face: .text("ԱԲԳ"))
        let space = KeySpecification(role: .space, face: .blank)
        let returnKey = KeySpecification(
            role: .returnKey, face: .symbol(state.returnKey.symbol),
            style: state.returnKey.style, isEnabled: state.isReturnEnabled)

        var spaceWithEmojiKey: [(key: KeySpecification, share: RowShare)] = [(space, .remainder)]
        if settings.showsEmojiKey {
            spaceWithEmojiKey.insert((KeySpecification(role: .emojiPanel, face: .symbol(.emoji)), .tenths(1)), at: 0)
        }
        var entries: [(key: KeySpecification, share: RowShare)] = []
        if request.showsNextKeyboardKey {
            entries.append((pageSwitch, .tenths(1.25)))
            entries.append((KeySpecification(role: .nextKeyboard, face: .symbol(.nextKeyboard)), .tenths(1.25)))
        } else {
            entries.append((pageSwitch, .tenths(1.5)))
        }
        if state.keyboardKind == .emailAddress {
            entries += spaceWithEmojiKey
            entries.append((character("@", []), .tenths(1)))
            entries.append((character(".", []), .tenths(1)))
        } else {
            entries.append((character(settings.commaKey, settings.commaAlternatives), .tenths(1)))
            entries += spaceWithEmojiKey
            if let colonKey = settings.colonKey {
                entries.append((character(colonKey, settings.colonAlternatives), .tenths(1)))
            }
        }
        entries.append((returnKey, .tenths(request.metrics.returnKeyTenths)))
        return .shared(entries)
    }
}
