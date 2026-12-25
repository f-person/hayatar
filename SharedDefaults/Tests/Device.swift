import Foundation
@testable import SharedDefaults

/// One install's app-group store, opened as the keyboard opens it (no iCloud) or as the app does.
struct Device {
    let suiteName: String

    var local: UserDefaults { UserDefaults(suiteName: suiteName)! }

    func openKeyboard() -> SharedDefaults {
        SharedDefaults(canAccessCloud: false, localSuiteName: suiteName) { nil }
    }

    func openApp(with cloud: NSUbiquitousKeyValueStore) -> SharedDefaults {
        let defaults = SharedDefaults(canAccessCloud: true, localSuiteName: suiteName) { cloud }
        defaults.maybeFetchCloudPreferences()
        return defaults
    }
}
