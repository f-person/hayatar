//
//  ContentView.swift
//  hayatar
//
//  Created by arshak ‎ on 25.03.23.
//

import SwiftUI
import SharedDefaults

/// Opens the shared settings away from the main thread, then shows the form. Opening them asks iCloud for the
/// account and may copy settings from it, which can take long enough to leave the app's screen black when done
/// while the app starts.
struct PreferencesView: View {
    @State private var defaults: SharedDefaults?

    var body: some View {
        Group {
            if let defaults {
                PreferencesForm(defaults: defaults)
            } else {
                ConditionalNavigationView {
                    ProgressView().navigationTitle("Preferences")
                }
            }
        }
        .onAppear(perform: openSettings)
    }

    private func openSettings() {
        guard defaults == nil else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let opened = SharedDefaults(canAccessCloud: true)
            opened.maybeFetchCloudPreferences()
            _ = opened.layout.value
            DispatchQueue.main.async {
                defaults = opened
            }
        }
    }
}

private struct PreferencesForm: View {
    @State private var tempSelectedDictionary: SpellCheckDictionary
    @State private var tempSelectedLayout: SLayout
    @State private var tempSelectedTheme: Theme
    @State private var tempSelectedSuggestionBarHeight: SuggestionBarHeight
    @State private var tempSelectedKeySize: KeySizePreference
    @State private var defaults: SharedDefaults

    init(defaults sharedDefaults: SharedDefaults) {
        defaults = sharedDefaults
        self.tempSelectedDictionary = SpellCheckDictionary(rawValue: sharedDefaults.spellCheckDictionary.value) ?? .hayatarReformed
        self.tempSelectedLayout = SLayout(rawValue: sharedDefaults.layout.value) ?? .phonetic
        self.tempSelectedTheme = Theme(storedValue: sharedDefaults.keyboardTheme.value)
        self.tempSelectedSuggestionBarHeight = SuggestionBarHeight(storedValue: sharedDefaults.suggestionBarHeight.value)
        self.tempSelectedKeySize = KeySizePreference(storedValue: sharedDefaults.keySize.value)
    }

    var body: some View {
        return ConditionalNavigationView {
            Form {
                Section(header: Text("Feedback")) {
                    Toggle(isOn: defaults.enableHapticFeedback.binding()) {
                        Text("Haptic Feedback")
                    }
                    Toggle(isOn: defaults.enableAudioFeedback.binding()) {
                        Text("Input Sound")
                    }
                }

                Section(header: Text("Appearance")) {
                    Picker("Theme", selection: $tempSelectedTheme) {
                        ForEach(Theme.allCases, id: \.self) { theme in
                            Text(theme.name).tag(theme)
                        }
                    }
                    .onChange(of: tempSelectedTheme) {
                        defaults.keyboardTheme.value = $0.rawValue
                    }
                    Picker("Suggestion bar height", selection: $tempSelectedSuggestionBarHeight) {
                        ForEach(SuggestionBarHeight.allCases, id: \.self) { height in
                            Text(height.name).tag(height)
                        }
                    }
                    .onChange(of: tempSelectedSuggestionBarHeight) {
                        defaults.suggestionBarHeight.value = $0.rawValue
                    }
                    Picker("Key size", selection: $tempSelectedKeySize) {
                        ForEach(KeySizePreference.allCases, id: \.self) { keySize in
                            Text(keySize.name).tag(keySize)
                        }
                    }
                    .onChange(of: tempSelectedKeySize) {
                        defaults.keySize.value = $0.rawValue
                    }
                }
                
                Section(header: Text("Layout")) {
                    Picker("Keyboard Layout", selection: $tempSelectedLayout) {
                        // Temporarily hide hmQwerty until it's ready
                        ForEach(Layout.allCases.filter {$0 != Layout.hmQwerty} , id: \.self) { layout in
                            Text(layout.name).tag(layout.rawValue)
                        }
                    }
                    .onChange(of: tempSelectedLayout) {
                        defaults.layout.value = $0.rawValue
                    }
                    Toggle(isOn: defaults.vyunKeyTypesU.binding()) {
                        Text("«ու» key in place of «ւ»")
                    }
                    Toggle(isOn: defaults.displayCalloutHints.binding()) {
                        Text("Display callout hints")
                    }
                    Toggle(isOn: defaults.showEmojiKey.binding()) {
                        Text("Emoji key next to the space bar")
                    }
                    LabelledTextField(title: "\",\" replacement (e.g. with \"և\")", text: defaults.commaReplacement.binding())
                    LabelledTextField(title: "\"։\" replacement (e.g. with \"՞\")", text: defaults.colonReplacement.binding())
                    LabelledTextField(title: "Callout characters for \",\"", text: defaults.commaCalloutCharacters.binding())
                    LabelledTextField(title: "Callout characters for \"։\"", text: defaults.colonCalloutCharacters.binding())
                }
                
                Section(header: Text("Behavior")) {
                    Toggle(isOn: defaults.enableAutocapitalization.binding()) {
                        Text("Autocapitalization")
                    }
                    Toggle(isOn: defaults.favorLikelyLetters.binding()) {
                        Text("Favor likely letters between keys")
                    }
                    Toggle(isOn: defaults.enableSwipeTyping.binding()) {
                        Text("Slide to type")
                    }
                }
                
                Section(header: Text("Suggestions")) {
                    Toggle(isOn: defaults.enableSuggestions.binding()) {
                        Text("Enable suggestions")
                    }
                    Toggle(isOn: defaults.replaceYev.binding()) {
                        Text("Replace «և» with «եւ»")
                    }
                    Picker("Dictionary", selection: $tempSelectedDictionary) {
                        ForEach(SpellCheckDictionary.allCases, id: \.self) { dictionary in
                            Text("\(dictionary.name)\n(\(dictionary.totalWords) words)").tag(dictionary.rawValue)
                        }
                    }
                    .onChange(of: tempSelectedDictionary) {
                        defaults.spellCheckDictionary.value = $0.rawValue
                    }
                    .pickerStyle(conditionalNavigationPickerStyle)
                }
                
                SyncSettingsView(defaults: defaults)
                
                Section {
                    ResetSettingsButton(onReset: {
                        defaults.resetToDefaults()
                        // Update the view by reinitializing defaults
                        defaults = SharedDefaults(canAccessCloud: true)
                        self.tempSelectedDictionary = SpellCheckDictionary(rawValue: defaults.spellCheckDictionary.value) ?? .hayatarReformed
                        self.tempSelectedTheme = Theme(storedValue: defaults.keyboardTheme.value)
                        self.tempSelectedSuggestionBarHeight = SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value)
                        self.tempSelectedKeySize = KeySizePreference(storedValue: defaults.keySize.value)
                    })
                }
            }.navigationTitle("Preferences")
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        PreferencesView()
    }
}
