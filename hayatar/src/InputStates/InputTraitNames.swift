import UIKit

extension InputTraits {
    /// The traits that differ from UIKit's defaults, written as the host would set them.
    func summary(separator: String) -> String {
        let defaults = InputTraits()
        var parts: [String] = []
        if keyboardType != defaults.keyboardType { parts.append("keyboardType = .\(keyboardType.name)") }
        if returnKeyType != defaults.returnKeyType { parts.append("returnKeyType = .\(returnKeyType.name)") }
        if enablesReturnKeyAutomatically { parts.append("enablesReturnKeyAutomatically = true") }
        if autocapitalizationType != defaults.autocapitalizationType {
            parts.append("autocapitalizationType = .\(autocapitalizationType.name)")
        }
        if autocorrectionType != defaults.autocorrectionType {
            parts.append("autocorrectionType = .\(autocorrectionType.name)")
        }
        if spellCheckingType != defaults.spellCheckingType {
            parts.append("spellCheckingType = .\(spellCheckingType.name)")
        }
        if smartQuotesType != defaults.smartQuotesType {
            parts.append("smartQuotesType = .\(smartQuotesType.name)")
        }
        if smartDashesType != defaults.smartDashesType {
            parts.append("smartDashesType = .\(smartDashesType.name)")
        }
        if smartInsertDeleteType != defaults.smartInsertDeleteType {
            parts.append("smartInsertDeleteType = .\(smartInsertDeleteType.name)")
        }
        if keyboardAppearance != defaults.keyboardAppearance {
            parts.append("keyboardAppearance = .\(keyboardAppearance.name)")
        }
        if isSecureTextEntry { parts.append("isSecureTextEntry = true") }
        if let textContentType { parts.append("textContentType = .\(textContentType.rawValue)") }
        return parts.isEmpty ? "all traits default" : parts.joined(separator: separator)
    }
}

extension UIKeyboardType {
    var name: String {
        switch self {
        case .default: return "default"
        case .asciiCapable: return "asciiCapable"
        case .numbersAndPunctuation: return "numbersAndPunctuation"
        case .URL: return "URL"
        case .numberPad: return "numberPad"
        case .phonePad: return "phonePad"
        case .namePhonePad: return "namePhonePad"
        case .emailAddress: return "emailAddress"
        case .decimalPad: return "decimalPad"
        case .twitter: return "twitter"
        case .webSearch: return "webSearch"
        case .asciiCapableNumberPad: return "asciiCapableNumberPad"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UIReturnKeyType {
    var name: String {
        switch self {
        case .default: return "default"
        case .go: return "go"
        case .google: return "google"
        case .join: return "join"
        case .next: return "next"
        case .route: return "route"
        case .search: return "search"
        case .send: return "send"
        case .yahoo: return "yahoo"
        case .done: return "done"
        case .emergencyCall: return "emergencyCall"
        case .continue: return "continue"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextAutocapitalizationType {
    var name: String {
        switch self {
        case .none: return "none"
        case .words: return "words"
        case .sentences: return "sentences"
        case .allCharacters: return "allCharacters"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UIKeyboardAppearance {
    var name: String {
        switch self {
        case .default: return "default"
        case .dark: return "dark"
        case .light: return "light"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextAutocorrectionType {
    var name: String {
        switch self {
        case .default: return "default"
        case .no: return "no"
        case .yes: return "yes"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextSpellCheckingType {
    var name: String {
        switch self {
        case .default: return "default"
        case .no: return "no"
        case .yes: return "yes"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextSmartQuotesType {
    var name: String {
        switch self {
        case .default: return "default"
        case .no: return "no"
        case .yes: return "yes"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextSmartDashesType {
    var name: String {
        switch self {
        case .default: return "default"
        case .no: return "no"
        case .yes: return "yes"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}

extension UITextSmartInsertDeleteType {
    var name: String {
        switch self {
        case .default: return "default"
        case .no: return "no"
        case .yes: return "yes"
        @unknown default: return "unknown(\(rawValue))"
        }
    }
}
