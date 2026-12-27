public enum KeyboardPage: Hashable, Sendable {
    case letters
    case numbers
    case symbols
}

public enum ShiftState: Hashable, Sendable {
    case off
    case once
    case locked

    /// What a key with this text types and shows: «ու» becomes «Ու» under shift and «ՈՒ» under caps lock; «և», whose
    /// capital is two letters, stays.
    public func typedText(_ text: String, on page: KeyboardPage) -> String {
        func capital(_ character: Character) -> String {
            let capital = String(character).uppercased()
            return capital.count == 1 ? capital : String(character)
        }
        guard page == .letters, let first = text.first else { return text }
        switch self {
        case .off: return text
        case .once: return capital(first) + text.dropFirst()
        case .locked: return text.map(capital).joined()
        }
    }
}

public struct KeyID: Hashable, Sendable {
    public let page: KeyboardPage
    public let row: Int
    public let column: Int

    public init(page: KeyboardPage, row: Int, column: Int) {
        self.page = page
        self.row = row
        self.column = column
    }
}

public enum KeyRole: Hashable, Sendable {
    /// The text the key inserts with shift off.
    case character(String)
    case shift
    case delete
    case space
    case returnKey
    case pageSwitch(KeyboardPage)
    case nextKeyboard
    case emojiPanel
}

public enum KeySymbol: Hashable, Sendable {
    case shift
    case shiftOnce
    case capsLock
    case delete
    case nextKeyboard
    case emoji
    case returnArrow
    case chevronForward
    case arrowForward
    case arrowUp
    case magnifier
    case checkmark
}

public enum KeyFace: Hashable, Sendable {
    case text(String)
    case symbol(KeySymbol)
    case blank
}

public enum KeyStyle: Hashable, Sendable {
    case standard
    case accent
}

public struct KeyRectangle: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    public func contains(x pointX: Double, y pointY: Double) -> Bool {
        pointX >= x && pointX < maxX && pointY >= y && pointY < maxY
    }
}

public struct PlacedKey: Hashable, Sendable {
    public let id: KeyID
    public let role: KeyRole
    public let face: KeyFace
    public let style: KeyStyle
    public let isEnabled: Bool
    /// What holding the key offers, as typed under the current shift; empty when it offers nothing.
    public let heldAlternatives: [String]
    public let hint: String?
    public let drawn: KeyRectangle
    /// The key's share of its row: the drawn key with the gaps around it.
    public let cell: KeyRectangle
}
