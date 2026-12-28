import HayatarKeyboardCore
import UIKit

extension UITextDocumentProxy {
    var fieldTraits: FieldTraits {
        FieldTraits(
            keyboardKind: keyboardKind,
            autocapitalization: autocapitalization,
            returnKey: returnKeyKind,
            enablesReturnKeyAutomatically: enablesReturnKeyAutomatically ?? false)
    }

    /// `documentIdentifier` is declared as never nil but is nil until the field is connected, right after the
    /// keyboard starts; reading it then through Swift stops the extension.
    var documentIdentifierIfKnown: UUID? {
        (self as? NSObject)?.value(forKey: "documentIdentifier") as? UUID
    }

    var documentContext: DocumentContext {
        DocumentContext(
            beforeCaret: documentContextBeforeInput ?? "",
            selected: selectedText ?? "",
            afterCaret: documentContextAfterInput ?? "")
    }

    /// `context` is the text the edits were made for.
    func apply(_ edits: [Edit], in context: DocumentContext) {
        var context = context
        for edit in edits {
            defer { context = context.applying([edit]) }
            switch edit {
            case .insert(let text):
                insertText(text)
            case .deleteBackward(let count):
                for _ in 0..<count { deleteBackward() }
            case .moveCaret(let characters):
                adjustTextPosition(byCharacterOffset: context.utf16Offset(forCaretMoveBy: characters))
            }
        }
    }

    private var keyboardKind: FieldKeyboardKind {
        switch keyboardType ?? .default {
        case .emailAddress: return .emailAddress
        // iOS gives a digit pad to a keyboard extension only when no keyboard of its own is switched on.
        case .numbersAndPunctuation, .numberPad, .decimalPad, .asciiCapableNumberPad: return .numbersAndPunctuation
        default: return .standard
        }
    }

    private var autocapitalization: Autocapitalization {
        switch autocapitalizationType ?? .sentences {
        case .none: return .none
        case .words: return .words
        case .sentences: return .sentences
        case .allCharacters: return .allCharacters
        @unknown default: return .sentences
        }
    }

    private var returnKeyKind: ReturnKeyKind {
        switch returnKeyType ?? .default {
        case .default: return .default
        case .go: return .go
        case .google: return .google
        case .join: return .join
        case .next: return .next
        case .route: return .route
        case .search: return .search
        case .send: return .send
        case .yahoo: return .yahoo
        case .done: return .done
        case .emergencyCall: return .emergencyCall
        case .continue: return .continue
        @unknown default: return .default
        }
    }
}
