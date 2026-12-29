import SharedDefaults
import SwiftUI

/// Every letter layout on the user's own keyboard, one a page, above the settings that change what its keys are:
/// each change shows on the keyboard at once. The page shown becomes the keyboard's layout when selected.
struct LayoutPickerView: View {
    @Binding var chosen: SLayout
    @State private var shown: SLayout
    /// Read when the screen opens and after each change here: SwiftUI builds a link's destination long before.
    @State private var preferences: KeyboardPreferences?
    private let defaults: SharedDefaults

    /// HM QWERTY is not offered until it is ready.
    static let offeredLayouts = SLayout.allCases.filter { $0 != .hmQwerty }
    private static let tallestPreview: CGFloat = 340
    private static let previewShareOfScreen: CGFloat = 0.42

    /// A layout that is not offered, as one stored by an earlier version, opens on the first that is.
    init(defaults: SharedDefaults, chosen: Binding<SLayout>, showing: SLayout? = nil) {
        let asked = showing ?? chosen.wrappedValue
        _chosen = chosen
        _shown = State(initialValue: Self.offeredLayouts.contains(asked) ? asked : Self.offeredLayouts[0])
        self.defaults = defaults
    }

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                Group {
                    if let preferences {
                        LayoutPager(layouts: Self.offeredLayouts, preferences: preferences, shown: $shown)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: min(Self.tallestPreview, screen.size.height * Self.previewShareOfScreen))
                ChoiceSelectionBar(name: shown.name, isChosen: shown == chosen, systemImage: "keyboard", select: select)
                keySettings
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Layout and keys")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: readPreferences)
    }

    private var keySettings: some View {
        Form {
            Section(header: Text("Keys")) {
                Toggle("«ու» key in place of «ւ»", isOn: shownOnTheKeyboard(defaults.vyunKeyTypesU))
                Toggle("Display callout hints", isOn: shownOnTheKeyboard(defaults.displayCalloutHints))
                Toggle("Emoji key next to the space bar", isOn: shownOnTheKeyboard(defaults.showEmojiKey))
                Picker("Key size", selection: keySize) {
                    ForEach(KeySizePreference.allCases, id: \.self) { keySize in
                        Text(keySize.name).tag(keySize)
                    }
                }
            }
            Section(header: Text("Comma and colon keys")) {
                LabelledTextField(title: "\",\" replacement (e.g. with \"և\")", text: shownOnTheKeyboard(defaults.commaReplacement))
                LabelledTextField(title: "\"։\" replacement (e.g. with \"՞\")", text: shownOnTheKeyboard(defaults.colonReplacement))
                LabelledTextField(title: "Callout characters for \",\"", text: shownOnTheKeyboard(defaults.commaCalloutCharacters))
                LabelledTextField(title: "Callout characters for \"։\"", text: shownOnTheKeyboard(defaults.colonCalloutCharacters))
            }
        }
    }

    private func shownOnTheKeyboard<Value>(_ preference: Preference<Value>) -> Binding<Value> {
        Binding(
            get: { preference.value },
            set: { newValue in
                preference.value = newValue
                readPreferences()
            })
    }

    private var keySize: Binding<KeySizePreference> {
        let stored = shownOnTheKeyboard(defaults.keySize)
        return Binding(get: { KeySizePreference(storedValue: stored.wrappedValue) }, set: { stored.wrappedValue = $0.rawValue })
    }

    private func readPreferences() {
        preferences = KeyboardPreferences(defaults)
    }

    private func select() {
        defaults.layout.value = shown.rawValue
        chosen = shown
    }
}
