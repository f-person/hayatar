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
        }
    }
}

public enum SpellCheckDictionary: String, CaseIterable {
    /// The two dictionaries of reformed spelling as one; the rewritten keyboard has it, Hunspell has no such file.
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
    
    /// The files the KeyboardKit keyboard's Hunspell reads for this choice.
    public var hunspellFilename: String {
        switch self {
        case .hayatarReformed:
            return SpellCheckDictionary.armenianSpellCheckDictionary.filename
        case .armenianSpellCheckDictionary, .martakertHyspell, .wooormHyw:
            return filename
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
        }
    }
}
