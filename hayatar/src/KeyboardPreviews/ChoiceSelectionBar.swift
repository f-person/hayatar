import SwiftUI

/// Under a picker's pages: the name of the choice shown and the button that makes it the keyboard's.
struct ChoiceSelectionBar: View {
    let name: String
    let isChosen: Bool
    let systemImage: String
    let select: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text(name).font(.headline)
            Button(action: select) {
                Label(isChosen ? "Selected" : "Select", systemImage: isChosen ? "checkmark" : systemImage)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isChosen)
        }
        .padding()
    }
}
