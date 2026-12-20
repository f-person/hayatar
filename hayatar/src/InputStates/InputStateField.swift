import SwiftUI
import UIKit

/// The keyboard language a field asks iOS for. iOS opens the keyboard it last used for that language,
/// so with both Hayatar and the built-in Armenian keyboard enabled, Armenian opens whichever was used last.
enum InputStateKeyboard: String, CaseIterable, Identifiable {
    case lastUsed
    case english
    case armenian

    var id: String { rawValue }

    var name: String {
        switch self {
        case .lastUsed: return "Last used"
        case .english: return "English"
        case .armenian: return "Armenian"
        }
    }

    private var languagePrefix: String? {
        switch self {
        case .lastUsed: return nil
        case .english: return "en"
        case .armenian: return "hy"
        }
    }

    /// An enabled keyboard of this language, nil when the choice is left to iOS or none is enabled.
    var inputMode: UITextInputMode? {
        guard let languagePrefix else { return nil }
        return UITextInputMode.activeInputModes.first { $0.primaryLanguage?.hasPrefix(languagePrefix) == true }
    }
}

struct InputStateField: UIViewRepresentable {
    let state: InputState
    let keyboard: InputStateKeyboard
    var focusesOnAppear = false

    func makeUIView(context: Context) -> UIView {
        let view: InputStateHostView
        switch state.host {
        case .textField:
            let textField = InputStateTextField()
            textField.borderStyle = .roundedRect
            view = textField
        case .searchField:
            view = InputStateSearchField()
        case .textView:
            let textView = InputStateTextView()
            textView.font = .preferredFont(forTextStyle: .body)
            textView.backgroundColor = .secondarySystemBackground
            textView.layer.cornerRadius = 8
            view = textView
        }
        view.apply(state.traits)
        view.document = state.document
        view.keyboard = keyboard
        view.replaceText(with: state.document.text)
        view.accessibilityIdentifier = state.id.rawValue
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if focusesOnAppear {
            DispatchQueue.main.async { _ = view.becomeFirstResponder() }
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard let hostView = view as? InputStateHostView, hostView.keyboard != keyboard else { return }
        hostView.keyboard = keyboard
        hostView.reloadInputViews()
    }
}

private protocol InputStateHostView: UIView, UITextInput {
    var keyboard: InputStateKeyboard { get set }
    var document: DocumentContext { get set }

    var keyboardType: UIKeyboardType { get set }
    var returnKeyType: UIReturnKeyType { get set }
    var enablesReturnKeyAutomatically: Bool { get set }
    var autocapitalizationType: UITextAutocapitalizationType { get set }
    var autocorrectionType: UITextAutocorrectionType { get set }
    var spellCheckingType: UITextSpellCheckingType { get set }
    var smartQuotesType: UITextSmartQuotesType { get set }
    var smartDashesType: UITextSmartDashesType { get set }
    var smartInsertDeleteType: UITextSmartInsertDeleteType { get set }
    var keyboardAppearance: UIKeyboardAppearance { get set }
    var isSecureTextEntry: Bool { get set }
    var textContentType: UITextContentType! { get set }
}

extension InputStateHostView {
    func apply(_ traits: InputTraits) {
        keyboardType = traits.keyboardType
        returnKeyType = traits.returnKeyType
        enablesReturnKeyAutomatically = traits.enablesReturnKeyAutomatically
        autocapitalizationType = traits.autocapitalizationType
        autocorrectionType = traits.autocorrectionType
        spellCheckingType = traits.spellCheckingType
        smartQuotesType = traits.smartQuotesType
        smartDashesType = traits.smartDashesType
        smartInsertDeleteType = traits.smartInsertDeleteType
        keyboardAppearance = traits.keyboardAppearance
        isSecureTextEntry = traits.isSecureTextEntry
        textContentType = traits.textContentType
    }

    func replaceText(with text: String) {
        guard let wholeDocument = textRange(from: beginningOfDocument, to: endOfDocument) else { return }
        replace(wholeDocument, withText: text)
    }

    /// A field accepts a selection only while it is being edited, and a tap places the caret after focus.
    func restoreDocumentSelectionAfterFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isFirstResponder, self.currentText == self.document.text else { return }
            let range = self.document.selectedRange
            guard let start = self.position(from: self.beginningOfDocument, offset: range.location),
                  let end = self.position(from: start, offset: range.length) else { return }
            self.selectedTextRange = self.textRange(from: start, to: end)
        }
    }

    private var currentText: String? {
        textRange(from: beginningOfDocument, to: endOfDocument).flatMap(text(in:))
    }
}

private final class InputStateTextField: UITextField, InputStateHostView {
    var keyboard = InputStateKeyboard.lastUsed
    var document = DocumentContext.empty

    override var textInputMode: UITextInputMode? { keyboard.inputMode ?? super.textInputMode }

    override func becomeFirstResponder() -> Bool {
        let didBecomeFirstResponder = super.becomeFirstResponder()
        restoreDocumentSelectionAfterFocus()
        return didBecomeFirstResponder
    }
}

private final class InputStateSearchField: UISearchTextField, InputStateHostView {
    var keyboard = InputStateKeyboard.lastUsed
    var document = DocumentContext.empty

    override var textInputMode: UITextInputMode? { keyboard.inputMode ?? super.textInputMode }

    override func becomeFirstResponder() -> Bool {
        let didBecomeFirstResponder = super.becomeFirstResponder()
        restoreDocumentSelectionAfterFocus()
        return didBecomeFirstResponder
    }
}

private final class InputStateTextView: UITextView, InputStateHostView {
    var keyboard = InputStateKeyboard.lastUsed
    var document = DocumentContext.empty

    override var textInputMode: UITextInputMode? { keyboard.inputMode ?? super.textInputMode }

    override func becomeFirstResponder() -> Bool {
        let didBecomeFirstResponder = super.becomeFirstResponder()
        restoreDocumentSelectionAfterFocus()
        return didBecomeFirstResponder
    }
}
