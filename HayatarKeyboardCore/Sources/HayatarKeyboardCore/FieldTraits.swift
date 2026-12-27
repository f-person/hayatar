public enum FieldKeyboardKind: Hashable, Sendable {
    case standard
    case emailAddress
    case numbersAndPunctuation
}

public enum Autocapitalization: Hashable, Sendable {
    case none
    case words
    case sentences
    case allCharacters
}

public enum ReturnKeyKind: String, CaseIterable, Sendable {
    case `default`
    case go
    case google
    case join
    case next
    case route
    case search
    case send
    case yahoo
    case done
    case emergencyCall
    case `continue`

    public var symbol: KeySymbol {
        switch self {
        case .default: return .returnArrow
        case .next, .continue: return .chevronForward
        case .go, .join, .route, .emergencyCall: return .arrowForward
        case .search, .google, .yahoo: return .magnifier
        case .send: return .arrowUp
        case .done: return .checkmark
        }
    }

    public var style: KeyStyle {
        switch self {
        case .default, .next, .continue: return .standard
        case .go, .google, .join, .route, .search, .send, .yahoo, .done, .emergencyCall: return .accent
        }
    }
}

public enum KeyboardSurface: Hashable, Sendable {
    case keys
    /// Every key blank: the finger moves the caret.
    case caretTrackpad
    /// A finger is drawing a word across the keys: no key looks pressed and none offers its held alternatives.
    case swipe
    /// The emoji panel covers the keys.
    case emojiPanel
}

/// What the keyboard shows that follows from typing and the field; the typing session owns it.
public struct KeyboardState: Hashable, Sendable {
    public var page: KeyboardPage
    public var shift: ShiftState
    public var keyboardKind: FieldKeyboardKind
    public var returnKey: ReturnKeyKind
    public var isReturnEnabled: Bool
    public var surface: KeyboardSurface

    public init(
        page: KeyboardPage, shift: ShiftState, keyboardKind: FieldKeyboardKind, returnKey: ReturnKeyKind, isReturnEnabled: Bool,
        surface: KeyboardSurface = .keys
    ) {
        self.page = page
        self.shift = shift
        self.keyboardKind = keyboardKind
        self.returnKey = returnKey
        self.isReturnEnabled = isReturnEnabled
        self.surface = surface
    }
}

public struct FieldTraits: Hashable, Sendable {
    public var keyboardKind: FieldKeyboardKind
    public var autocapitalization: Autocapitalization
    public var returnKey: ReturnKeyKind
    public var enablesReturnKeyAutomatically: Bool

    public init(
        keyboardKind: FieldKeyboardKind = .standard,
        autocapitalization: Autocapitalization = .sentences,
        returnKey: ReturnKeyKind = .default,
        enablesReturnKeyAutomatically: Bool = false
    ) {
        self.keyboardKind = keyboardKind
        self.autocapitalization = autocapitalization
        self.returnKey = returnKey
        self.enablesReturnKeyAutomatically = enablesReturnKeyAutomatically
    }
}
