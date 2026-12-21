import SwiftUI
import SharedDefaults

/// A key as the keyboard drew it: `frame` is its content's box, measured from the top left of the keyboard's window.
struct DrawnKey: Equatable {
    let name: String
    let label: String
    let frame: CGRect
}

extension View {
    func writingDrawnKeysReport() -> some View {
        #if targetEnvironment(simulator)
        return onPreferenceChange(DrawnKeysPreference.self, perform: DrawnKeysReport.write)
        #else
        return self
        #endif
    }

    func reportingDrawnKey(name: String, label: String) -> some View {
        #if targetEnvironment(simulator)
        return background(GeometryReader { geometry in
            Color.clear.preference(
                key: DrawnKeysPreference.self,
                value: [DrawnKey(name: name, label: label, frame: geometry.frame(in: .global))]
            )
        })
        #else
        return self
        #endif
    }
}

#if targetEnvironment(simulator)
private struct DrawnKeysPreference: SwiftUI.PreferenceKey {
    static let defaultValue: [DrawnKey] = []

    static func reduce(value: inout [DrawnKey], nextValue: () -> [DrawnKey]) {
        value += nextValue()
    }
}

/// Keeps a file of the keys on screen for the test script on the Mac, which taps keys by name
/// and cannot see inside a keyboard extension. One row per key: name, label, x, y, width, height.
private enum DrawnKeysReport {
    private static let fileName = "drawn-keys.tsv"

    static func write(_ keys: [DrawnKey]) {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedDefaults.appGroupID) else { return }
        let rows = keys.map { key in
            [key.name, key.label, "\(key.frame.minX)", "\(key.frame.minY)", "\(key.frame.width)", "\(key.frame.height)"]
                .joined(separator: "\t")
        }
        let table = rows.joined(separator: "\n") + "\n"
        try? table.write(to: container.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
    }
}
#endif
