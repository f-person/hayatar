import HayatarKeyboardCore
import SharedDefaults

struct KeyboardPreferences: Equatable {
    let settings: KeyboardSettings
    let theme: KeyboardTheme
    let typing: TypingConfiguration
    let playsHaptics: Bool
    let playsSounds: Bool
    let dictionary: SpellCheckDictionary
    let showsSuggestions: Bool
    let suggestionBarHeight: SuggestionBarHeight
    let keySize: KeySize
    /// Takes effect only with a dictionary that can read slides.
    let wantsSwipeTyping: Bool
    let yevSpelling: YevSpelling
    let favorsLikelyLetters: Bool

    init(_ defaults: SharedDefaults) {
        let savedLayout = Layout(rawValue: defaults.layout.value)
            ?? Layout(rawValue: PreferenceKey.layout.defaultValue as? String ?? "") ?? .phonetic
        settings = KeyboardSettings(
            letterLayout: savedLayout.letterLayout,
            vyunKey: defaults.vyunKeyTypesU.value ? .digraph : .letter,
            commaKey: defaults.commaReplacement.value,
            commaAlternatives: defaults.commaCalloutCharacters.value.map(String.init),
            colonKey: defaults.displayColon.value ? defaults.colonReplacement.value : nil,
            colonAlternatives: defaults.colonCalloutCharacters.value.map(String.init),
            showsHints: defaults.displayCalloutHints.value,
            showsEmojiKey: defaults.showEmojiKey.value)
        theme = Theme(storedValue: defaults.keyboardTheme.value).keyboardTheme
        typing = TypingConfiguration(isAutocapitalizationEnabled: defaults.enableAutocapitalization.value)
        playsHaptics = defaults.enableHapticFeedback.value
        playsSounds = defaults.enableAudioFeedback.value
        dictionary = SpellCheckDictionary(rawValue: defaults.spellCheckDictionary.value) ?? .hayatarReformed
        showsSuggestions = defaults.enableSuggestions.value
        suggestionBarHeight = SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value)
        keySize = KeySizePreference(storedValue: defaults.keySize.value).coreKeySize
        wantsSwipeTyping = defaults.enableSwipeTyping.value
        yevSpelling = defaults.replaceYev.value ? .twoLetters : .ligature
        favorsLikelyLetters = defaults.favorLikelyLetters.value
            && Orthography(dictionary.orthography) == NextLetterOdds.countedTextOrthography
    }

    private static let bandHeightWithoutSuggestions = 6.0

    /// `safeAreaSideInset` is the wider of the keyboard view's two side insets.
    func layoutRequest(
        keyboardWidth: Double, safeAreaSideInset: Double, screen: DeviceScreen, scale: Double, onPad: Bool, state: KeyboardState,
        showsNextKeyboardKey: Bool
    ) -> LayoutRequest {
        let form = KeyboardForm(onPad: onPad, keyboardWidth: keyboardWidth)
        let bandHeight = showsSuggestions ? suggestionBarHeight.points : Self.bandHeightWithoutSuggestions
        let spacing = KeySpacing(of: form, keyboardWidth: keyboardWidth, on: screen, keySize: keySize, safeAreaSideInset: safeAreaSideInset)
        return LayoutRequest(
            width: keyboardWidth, sideInset: spacing.sideInset, scale: scale, metrics: spacing.metrics.withBand(height: bandHeight),
            settings: settings, state: state, showsNextKeyboardKey: showsNextKeyboardKey, form: form)
    }
}

private extension Layout {
    var letterLayout: LetterLayout {
        switch self {
        case .phonetic: return .phonetic
        case .western: return .western
        case .hmQwerty: return .hmQwerty
        case .typewriter: return .typewriter
        case .iosArmenian: return .iosArmenian
        }
    }
}

private extension KeySizePreference {
    var coreKeySize: KeySize {
        switch self {
        case .standard: return .standard
        case .compact: return .compact
        }
    }
}

extension Theme {
    var keyboardTheme: KeyboardTheme {
        switch self {
        case .standard: return .standard
        case .brown: return .brown
        case .darkRed: return .darkRed
        case .teal: return .teal
        case .pink: return .pink
        case .carrot: return .carrot
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .blue: return .blue
        case .violet: return .violet
        }
    }
}

extension Orthography {
    init(_ orthography: SpellCheckDictionary.Orthography) {
        switch orthography {
        case .reformed: self = .reformed
        case .classical: self = .classical
        }
    }
}
