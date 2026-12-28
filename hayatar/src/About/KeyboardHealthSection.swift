import SharedDefaults
import SwiftUI

/// What the keyboard recorded about its own processes, shown once the keyboard has full access and has been used.
struct KeyboardHealthSection: View {
    private let health = UserDefaults(suiteName: SharedDefaults.appGroupID).flatMap(KeyboardHealth.stored(in:))

    var body: some View {
        if let health {
            Section(
                header: Text("Keyboard health"),
                footer: Text("If iOS shows its own keyboard in place of Hayatar, these numbers tell why: a keyboard that ended while it showed, or one that took seconds to start.")
            ) {
                row("Since", Self.dates.string(from: health.since))
                row("Times opened", "\(health.openings)")
                row("Times started", "\(health.processStarts)")
                row("Ended while showing", health.lastEndedWhileShown.map { "\(health.endedWhileShown), last \(Self.dates.string(from: $0))" } ?? "\(health.endedWhileShown)")
                row("Slowest start", String(format: "%.1f s", health.slowestStartSeconds))
                row("Most memory used", String(format: "%.0f MB", health.peakFootprintMegabytes))
                if let leastAvailable = health.leastAvailableMegabytes {
                    row("Least memory left", String(format: "%.0f MB", leastAvailable))
                }
                row("Memory warnings", "\(health.memoryWarnings)")
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundColor(.secondary)
        }
    }

    private static let dates: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
