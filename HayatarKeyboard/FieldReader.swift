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
                // A caret moved off marked text takes that text out of the field.
                if !context.selected.isEmpty {
                    unmarkText()
                }
                adjustTextPosition(byCharacterOffset: context.utf16Offset(forCaretMoveBy: characters))
            case .extendSelection(let characters):
                extendSelection(by: characters, in: context)
            case .deleteMarkedSelection:
                deleteMarkedSelection(in: context)
            }
        }
    }

    /// A keyboard has no call that selects: the text beside the selection is taken out and put back as marked
    /// text, all of it selected.
    private func extendSelection(by characters: Int, in context: DocumentContext) {
        let widened = context.applying([.extendSelection(by: characters)]).selected
        let taken = characters < 0 ? widened.dropLast(context.selected.count) : widened.dropFirst(context.selected.count)
        guard !taken.isEmpty else { return }
        deleteMarkedSelection(in: context)
        if characters > 0 {
            adjustTextPosition(byCharacterOffset: taken.utf16.count)
        }
        for _ in taken { deleteBackward() }
        setMarkedText(widened, selectedRange: NSRange(location: 0, length: widened.utf16.count))
    }

    /// Measured in a text view: one delete takes out marked text that is all selected, and none of the spaces around it.
    private func deleteMarkedSelection(in context: DocumentContext) {
        guard !context.selected.isEmpty else { return }
        deleteBackward()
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
