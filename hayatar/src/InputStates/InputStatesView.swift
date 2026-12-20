import SwiftUI

/// The testing ground: every catalogued input state as a live field, grouped by what varies.
struct InputStatesView: View {
    @AppStorage("inputStatesKeyboard") private var keyboard = InputStateKeyboard.lastUsed

    var body: some View {
        ConditionalNavigationView {
            List {
                Section(footer: Text("Tap a field to see the keyboard in that state. English and Armenian ask iOS for a keyboard of that language: it opens the one last used for it, Hayatar or the built-in Armenian. Last used leaves the choice to iOS.")) {
                    InputStateKeyboardPicker(keyboard: $keyboard)
                }
                Section {
                    ForEach(InputStateSection.allCases) { section in
                        NavigationLink(destination: InputStateSectionView(section: section, keyboard: $keyboard)) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(section.title).font(.headline)
                                    Spacer()
                                    Text("\(InputStateCatalog.states(in: section).count)")
                                        .foregroundColor(.secondary)
                                }
                                Text(section.summary)
                                    .font(.footnote)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Input States")
        }
    }
}

private struct InputStateSectionView: View {
    let section: InputStateSection
    @Binding var keyboard: InputStateKeyboard

    var body: some View {
        List {
            Section(footer: Text(section.summary)) {
                InputStateKeyboardPicker(keyboard: $keyboard)
            }
            ForEach(InputStateCatalog.states(in: section)) { state in
                Section {
                    InputStateRow(state: state, keyboard: keyboard)
                }
            }
        }
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct InputStateKeyboardPicker: View {
    @Binding var keyboard: InputStateKeyboard

    var body: some View {
        Picker("Keyboard", selection: $keyboard) {
            ForEach(InputStateKeyboard.allCases) { keyboard in
                Text(keyboard.name).tag(keyboard)
            }
        }
        .pickerStyle(.segmented)
    }
}

struct InputStateRow: View {
    let state: InputState
    let keyboard: InputStateKeyboard
    var focusesOnAppear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(state.title).font(.headline)
            Text(state.occurrence)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(state.host.name), text \(state.document.summary)\n\(state.traits.summary(separator: "\n"))")
                .font(.caption.monospaced())
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            InputStateField(state: state, keyboard: keyboard, focusesOnAppear: focusesOnAppear)
                .frame(height: state.host == .textView ? 88 : 36)
        }
        .padding(.vertical, 4)
    }
}
