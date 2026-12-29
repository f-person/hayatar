//
//  Preference.swift
//  SharedDefaults
//
//  Created by arshak ‎ on 16.04.23.
//

import Foundation

public class Preference<T> {
    private let storage: Storage
    public let key: PreferenceKey
    public var value: T {
        get {
            return storage.get(key.rawValue, defaultValue: key.defaultValue as! T)
        }
        set {
            storage.set(newValue, forKey: key.rawValue)
        }
    }
    
    public init(storage: Storage, key: PreferenceKey) {
        self.storage = storage
        self.key = key
    }
}

public enum PreferenceKey: String, CaseIterable {
    case enableHapticFeedback
    case enableAudioFeedback
    case colonCalloutCharacters
    case commaCalloutCharacters
    case enableSync
    case enableAutocapitalization
    case displayCalloutHints
    case replaceYev
    case spellCheckDictionary
    case layout
    case enableSuggestions
    case commaReplacement
    case colonReplacement
    case displayColon
    case favorLikelyLetters
    case enableSwipeTyping
    case vyunKeyTypesU
    case keyboardTheme
    case suggestionBarHeight
    case keySize
    case showEmojiKey

    public var defaultValue: Any {
        switch self {
        case .enableHapticFeedback:
            return true
        case .enableAudioFeedback:
            return true
        case .colonCalloutCharacters:
            return "։,՞֊՛՝՜"
        case .commaCalloutCharacters:
            return ",«»—՟()՚"
        case .enableSync:
            return false
        case .favorLikelyLetters:
            return false
        case .enableSwipeTyping:
            return true
        case .showEmojiKey:
            return true
        case .vyunKeyTypesU:
            return false
        case .enableAutocapitalization:
            return true
        case .displayCalloutHints:
            return true
        case .replaceYev:
            return false
        case .spellCheckDictionary:
            return SpellCheckDictionary.hayatarReformed.rawValue
        case .layout:
            return Layout.phonetic.rawValue
        case .enableSuggestions:
            return true
        case .commaReplacement:
            return ","
        case .colonReplacement:
            return "։"
        case .displayColon:
            return true
        case .keyboardTheme:
            return Theme.standard.rawValue
        case .suggestionBarHeight:
            return SuggestionBarHeight.medium.rawValue
        case .keySize:
            return KeySizePreference.standard.rawValue
        }
    }
}

public enum SpellCheckDictionary: String, CaseIterable {
    /// The two dictionaries of reformed spelling as one.
    case hayatarReformed
    case armenianSpellCheckDictionary
    case martakertHyspell
    case wooormHyw
    
    public var filename: String {
        switch self {
        case .hayatarReformed:
            return "hayatar_hy"
        case .armenianSpellCheckDictionary:
            return "arm_spellcheck_dict"
        case .martakertHyspell:
            return "martakert_hyspell"
        case .wooormHyw:
            return "wooorm_hyw"
        }
    }
    
    public var name: String {
        switch self {
        case .hayatarReformed:
            return "Hayatar (mix)"
        case .armenianSpellCheckDictionary:
            return "Armenian Spell Checker Dictionary"
        case .martakertHyspell:
            return "Hyspell by martakert"
        case .wooormHyw:
            return "hyw by wooorm (դասական)"
        }
    }
    
    public var totalWords: Int {
        switch self {
        case .hayatarReformed:
            return 95352
        case .armenianSpellCheckDictionary:
            return 47306
        case .martakertHyspell:
            return 65344
        case .wooormHyw:
            return 68594
        }
    }

    public enum Orthography {
        case reformed
        case classical

        /// «And», among the most used words of any text in this spelling: a dictionary compiled with counts has one for it.
        public var wordEveryCountedDictionaryHas: String {
            switch self {
            case .reformed:
                return "և"
            case .classical:
                return "եւ"
            }
        }
    }

    public var orthography: Orthography {
        switch self {
        case .hayatarReformed, .armenianSpellCheckDictionary, .martakertHyspell:
            return .reformed
        case .wooormHyw:
            return .classical
        }
    }
}

/**
 This exists to fix naming conflicts with SwiftUI
 */
public typealias SLayout = Layout

public enum Layout: String, CaseIterable {
    case phonetic
    case western
    case hmQwerty
    case typewriter
    case iosArmenian
    
    public var name: String {
        switch self {
        case .phonetic:
            return "Phonetic"
        case .western:
            return "Western"
        case .hmQwerty:
            return "HM QWERTY"
        case .typewriter:
            return "Typewriter"
        case .iosArmenian:
            return "iOS Armenian"
        }
    }
}

public enum Theme: String, CaseIterable {
    case standard
    case brown
    case darkRed
    case teal
    case pink
    case carrot
    case red
    case orange
    case yellow
    case green
    case blue
    case violet

    /// A value this version does not know, such as one a later version synced, reads as the default.
    public init(storedValue: String) {
        self = Theme(rawValue: storedValue) ?? Theme(rawValue: PreferenceKey.keyboardTheme.defaultValue as! String)!
    }

    /// The themes are a ring: the first follows the last.
    public var following: Theme { neighbour(1) }
    public var preceding: Theme { neighbour(-1) }

    private func neighbour(_ step: Int) -> Theme {
        let themes = Theme.allCases
        return themes[(themes.firstIndex(of: self)! + step + themes.count) % themes.count]
    }

    public var name: String {
        switch self {
        case .standard:
            return "Default"
        case .brown:
            return "Brown"
        case .darkRed:
            return "Dark red"
        case .teal:
            return "Teal"
        case .pink:
            return "Pink"
        case .carrot:
            return "Carrot"
        case .red:
            return "Red"
        case .orange:
            return "Orange"
        case .yellow:
            return "Yellow"
        case .green:
            return "Green"
        case .blue:
            return "Blue"
        case .violet:
            return "Violet"
        }
    }
}

public enum SuggestionBarHeight: String, CaseIterable {
    case compact
    case medium
    case tall

    /// A value this version does not know, such as one a later version synced, reads as the default.
    public init(storedValue: String) {
        self = SuggestionBarHeight(rawValue: storedValue)
            ?? SuggestionBarHeight(rawValue: PreferenceKey.suggestionBarHeight.defaultValue as! String)!
    }

    public var name: String {
        switch self {
        case .compact:
            return "Compact"
        case .medium:
            return "Medium"
        case .tall:
            return "Tall"
        }
    }

    /// Tall leaves as much below the suggestions as the 18 pt iOS 26 and later put above a keyboard extension.
    public var points: Double {
        switch self {
        case .compact:
            return 24
        case .medium:
            return 32
        case .tall:
            return 42
        }
    }
}

public enum KeySizePreference: String, CaseIterable {
    case standard
    case compact

    /// A value this version does not know, such as one a later version synced, reads as the default.
    public init(storedValue: String) {
        self = KeySizePreference(rawValue: storedValue) ?? KeySizePreference(rawValue: PreferenceKey.keySize.defaultValue as! String)!
    }

    public var name: String {
        switch self {
        case .standard:
            return "Standard"
        case .compact:
            return "Compact (as iOS Armenian)"
        }
    }
}
