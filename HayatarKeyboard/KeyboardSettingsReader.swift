import HayatarKeyboardCore
import SharedDefaults

struct KeyboardPreferences {
    let settings: KeyboardSettings
    let typing: TypingConfiguration
    let playsHaptics: Bool
    let playsSounds: Bool
    let dictionary: SpellCheckDictionary
    let showsSuggestions: Bool
    /// Takes effect only with a dictionary that can read slides.
    let wantsSwipeTyping: Bool
    let yevSpelling: YevSpelling
    /// The letter counts are of reformed spelling, so they do not serve the classical dictionary.
    let favorsLikelyLetters: Bool

    init(_ defaults: SharedDefaults) {
        let savedLayout = Layout(rawValue: defaults.layout.value)
            ?? Layout(rawValue: PreferenceKey.layout.defaultValue as? String ?? "") ?? .phonetic
        settings = KeyboardSettings(
            letterLayout: savedLayout.letterLayout,
            commaKey: defaults.commaReplacement.value,
            commaAlternatives: defaults.commaCalloutCharacters.value.map(String.init),
            colonKey: defaults.displayColon.value ? defaults.colonReplacement.value : nil,
            colonAlternatives: defaults.colonCalloutCharacters.value.map(String.init),
            showsHints: defaults.displayCalloutHints.value)
        typing = TypingConfiguration(isAutocapitalizationEnabled: defaults.enableAutocapitalization.value)
        playsHaptics = defaults.enableHapticFeedback.value
        playsSounds = defaults.enableAudioFeedback.value
        dictionary = SpellCheckDictionary(rawValue: defaults.spellCheckDictionary.value) ?? .armenianSpellCheckDictionary
        showsSuggestions = defaults.enableSuggestions.value
        wantsSwipeTyping = defaults.enableSwipeTyping.value
        yevSpelling = defaults.replaceYev.value ? .twoLetters : .ligature
        favorsLikelyLetters = defaults.favorLikelyLetters.value && dictionary != .wooormHyw
    }
}

private extension Layout {
    var letterLayout: LetterLayout {
        switch self {
        case .phonetic: return .phonetic
        case .western: return .western
        case .hmQwerty: return .hmQwerty
        case .typewriter: return .typewriter
        }
    }
}
