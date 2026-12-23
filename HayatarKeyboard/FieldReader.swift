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

    var documentContext: DocumentContext {
        DocumentContext(
            beforeCaret: documentContextBeforeInput ?? "",
            selected: selectedText ?? "",
            afterCaret: documentContextAfterInput ?? "")
    }

    func apply(_ edits: [Edit]) {
        for edit in edits {
            switch edit {
            case .insert(let text):
                insertText(text)
            case .deleteBackward(let count):
                for _ in 0..<count { deleteBackward() }
            }
        }
    }

    private var keyboardKind: FieldKeyboardKind {
        switch keyboardType ?? .default {
        case .emailAddress: return .emailAddress
        case .numbersAndPunctuation: return .numbersAndPunctuation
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
