import HayatarKeyboardCore
import SharedDefaults

struct KeyboardPreferences {
    let settings: KeyboardSettings
    let typing: TypingConfiguration
    let playsHaptics: Bool
    let playsSounds: Bool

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
