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
    @State private var defaults: SharedDefaults

    init(defaults sharedDefaults: SharedDefaults) {
        defaults = sharedDefaults
        self.tempSelectedDictionary = SpellCheckDictionary(rawValue: sharedDefaults.spellCheckDictionary.value) ?? .hayatarReformed
        self.tempSelectedLayout = SLayout(storedValue: sharedDefaults.layout.value)
        self.tempSelectedTheme = Theme(storedValue: sharedDefaults.keyboardTheme.value)
        self.tempSelectedSuggestionBarHeight = SuggestionBarHeight(storedValue: sharedDefaults.suggestionBarHeight.value)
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
                    NavigationLink(destination: ThemePickerView(defaults: defaults, chosen: $tempSelectedTheme)) {
                        HStack {
                            Text("Theme")
                            Spacer()
                            Text(tempSelectedTheme.name).foregroundColor(.secondary)
                        }
                    }
                    Picker("Suggestion bar height", selection: $tempSelectedSuggestionBarHeight) {
                        ForEach(SuggestionBarHeight.allCases, id: \.self) { height in
                            Text(height.name).tag(height)
                        }
                    }
                    .onChange(of: tempSelectedSuggestionBarHeight) {
                        defaults.suggestionBarHeight.value = $0.rawValue
                    }
                }

                Section(header: Text("Layout"), footer: Text("Each choice is shown on your own keyboard.")) {
                    NavigationLink(destination: LayoutPickerView(defaults: defaults, chosen: $tempSelectedLayout)) {
                        HStack {
                            Text("Layout and keys")
                            Spacer()
                            Text(tempSelectedLayout.name).foregroundColor(.secondary)
                        }
                    }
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
                
                VoiceSettingsView()

                SyncSettingsView(defaults: defaults)
                
                Section {
                    ResetSettingsButton(onReset: {
                        defaults.resetToDefaults()
                        // Update the view by reinitializing defaults
                        defaults = SharedDefaults(canAccessCloud: true)
                        self.tempSelectedDictionary = SpellCheckDictionary(rawValue: defaults.spellCheckDictionary.value) ?? .hayatarReformed
                        self.tempSelectedTheme = Theme(storedValue: defaults.keyboardTheme.value)
                        self.tempSelectedSuggestionBarHeight = SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value)
                        self.tempSelectedLayout = SLayout(storedValue: defaults.layout.value)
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
