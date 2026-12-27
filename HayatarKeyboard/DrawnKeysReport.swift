import HayatarKeyboardCore
import SharedDefaults
import UIKit

/// Keeps a file of the keys on screen for the test script on the Mac, which taps keys by name
/// and cannot see inside a keyboard extension. One row per key: name, label, x, y, width, height.
enum DrawnKeysReport {
    /// What can be tapped beside the keys, such as a suggestion or an emoji, with its box in the view the report is written for.
    typealias NamedBox = (name: String, box: CGRect)

    static func write(_ keys: [PlacedKey], _ namedBoxes: [NamedBox], in view: UIView) {
        #if targetEnvironment(simulator)
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedDefaults.appGroupID) else { return }
        var rows = keys.map { key -> String in
            let frame = view.convert(key.drawn.cgRect, to: nil)
            let label: String
            if case .text(let text) = key.face { label = text } else { label = "" }
            return [key.reportName, label, "\(frame.minX)", "\(frame.minY)", "\(frame.width)", "\(frame.height)"]
                .joined(separator: "\t")
        }
        for (name, box) in namedBoxes {
            // The script takes the tallest box it is given for a drawn key, so these stay shorter than one.
            let frame = view.convert(box.insetBy(dx: 0, dy: max(0, (box.height - 24) / 2)), to: nil)
            rows.append([name, "", "\(frame.minX)", "\(frame.minY)", "\(frame.width)", "\(frame.height)"].joined(separator: "\t"))
        }
        let table = rows.joined(separator: "\n") + "\n"
        try? table.write(to: container.appendingPathComponent("drawn-keys.tsv"), atomically: true, encoding: .utf8)
        #endif
    }
}

private extension PlacedKey {
    var reportName: String {
        switch role {
        case .character:
            if case .text(let text) = face { return text }
            return ""
        case .shift: return "shift"
        case .delete: return "delete"
        case .space: return "space"
        case .returnKey: return "return"
        case .nextKeyboard: return "globe"
        case .emojiPanel: return "emoji"
        case .pageSwitch(let page): return page == .symbols || (page == .numbers && id.page == .symbols) ? "shift" : "more"
        }
    }
}
