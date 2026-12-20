import UIKit

/// One situation a keyboard can be shown in: everything it can read from the text input it serves.
struct InputState: Identifiable {
    struct ID: Hashable, RawRepresentable {
        let rawValue: String
    }

    let id: ID
    let section: InputStateSection
    let title: String
    let occurrence: String
    let host: InputHost
    let traits: InputTraits
    let document: DocumentContext

    init(
        _ slug: String,
        in section: InputStateSection,
        title: String,
        occurrence: String,
        host: InputHost = .textField,
        document: DocumentContext = .empty,
        traits configure: (inout InputTraits) -> Void = { _ in }
    ) {
        var traits = InputTraits()
        configure(&traits)
        self.id = ID(rawValue: "\(section.rawValue).\(slug)")
        self.section = section
        self.title = title
        self.occurrence = occurrence
        self.host = host
        self.traits = traits
        self.document = document
    }
}

enum InputStateSection: String, CaseIterable, Identifiable {
    case keyboardType
    case returnKey
    case returnKeyEnablement
    case autocapitalization
    case correction
    case appearance
    case contentType
    case documentContext
    case realWorld

    var id: String { rawValue }

    var title: String {
        switch self {
        case .keyboardType: return "Keyboard type"
        case .returnKey: return "Return key"
        case .returnKeyEnablement: return "Return key enablement"
        case .autocapitalization: return "Autocapitalization"
        case .correction: return "Correction and suggestions"
        case .appearance: return "Appearance"
        case .contentType: return "Content type and secure entry"
        case .documentContext: return "Document context"
        case .realWorld: return "Real-world combinations"
        }
    }

    var summary: String {
        switch self {
        case .keyboardType:
            return "The field's keyboardType picks the key set: which page opens first and what sits beside the space bar."
        case .returnKey:
            return "The field's returnKeyType picks the label and the emphasis of the return key."
        case .returnKeyEnablement:
            return "With enablesReturnKeyAutomatically the return key is disabled while the field is empty."
        case .autocapitalization:
            return "The field's autocapitalizationType and the text before the caret decide whether shift starts engaged."
        case .correction:
            return "Autocorrection, spell checking and smart punctuation decide whether the suggestion bar shows and what typing rewrites."
        case .appearance:
            return "The field's keyboardAppearance can force a light or dark keyboard against the system setting."
        case .contentType:
            return "textContentType feeds AutoFill suggestions; secure entry replaces a custom keyboard with the system one."
        case .documentContext:
            return "What surrounds the caret: the keyboard reads it for suggestions, shift and deletion."
        case .realWorld:
            return "Trait combinations as well-known apps set them."
        }
    }
}

enum InputHost {
    case textField
    case searchField
    case textView

    var name: String {
        switch self {
        case .textField: return "UITextField"
        case .searchField: return "UISearchTextField"
        case .textView: return "UITextView"
        }
    }
}

/// Mirrors what `UITextDocumentProxy` reports: the text on each side of the caret and the selection between.
struct DocumentContext: Equatable {
    var beforeCaret = ""
    var selected = ""
    var afterCaret = ""

    static let empty = DocumentContext()

    static func caretAfter(_ beforeCaret: String) -> DocumentContext {
        DocumentContext(beforeCaret: beforeCaret)
    }

    var text: String { beforeCaret + selected + afterCaret }

    var selectedRange: NSRange {
        NSRange(location: beforeCaret.utf16.count, length: selected.utf16.count)
    }

    var summary: String {
        guard self != .empty else { return "empty" }
        let caret = selected.isEmpty ? "│" : "[\(selected)]"
        return "\"\(beforeCaret)\(caret)\(afterCaret)\"".replacingOccurrences(of: "\n", with: "⏎")
    }
}

/// The `UITextInputTraits` a host can set, at UIKit's defaults.
struct InputTraits: Equatable {
    var keyboardType = UIKeyboardType.default
    var returnKeyType = UIReturnKeyType.default
    var enablesReturnKeyAutomatically = false
    var autocapitalizationType = UITextAutocapitalizationType.sentences
    var autocorrectionType = UITextAutocorrectionType.default
    var spellCheckingType = UITextSpellCheckingType.default
    var smartQuotesType = UITextSmartQuotesType.default
    var smartDashesType = UITextSmartDashesType.default
    var smartInsertDeleteType = UITextSmartInsertDeleteType.default
    var keyboardAppearance = UIKeyboardAppearance.default
    var isSecureTextEntry = false
    var textContentType: UITextContentType?
}
