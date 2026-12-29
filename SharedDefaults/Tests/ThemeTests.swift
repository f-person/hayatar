import XCTest
@testable import SharedDefaults

final class ThemeTests: XCTestCase {
    private var devices: [Device] = []

    override func tearDown() {
        devices.forEach { $0.local.removePersistentDomain(forName: $0.suiteName) }
        super.tearDown()
    }

    private func openKeyboard(storing theme: String?) -> SharedDefaults {
        let device = Device(suiteName: "dev.fperson.hayatar.tests.\(UUID().uuidString)")
        devices.append(device)
        device.local.set(theme, forKey: PreferenceKey.keyboardTheme.rawValue)
        return device.openKeyboard()
    }

    func testAFreshInstallHasTheDefaultTheme() {
        XCTAssertEqual(Theme(storedValue: openKeyboard(storing: nil).keyboardTheme.value), .standard)
    }

    func testAnUnknownStoredThemeReadsAsTheDefault() {
        XCTAssertEqual(Theme(storedValue: openKeyboard(storing: "neonGreen").keyboardTheme.value), .standard)
        XCTAssertEqual(Theme(storedValue: ""), .standard)
    }

    func testEveryThemeIsReadBackAsStored() {
        for theme in Theme.allCases {
            XCTAssertEqual(Theme(storedValue: openKeyboard(storing: theme.rawValue).keyboardTheme.value), theme)
        }
    }

    func testResettingToDefaultsBringsBackTheDefaultTheme() {
        let defaults = openKeyboard(storing: Theme.darkRed.rawValue)
        defaults.resetToDefaults()
        XCTAssertEqual(Theme(storedValue: defaults.keyboardTheme.value), .standard)
    }

    func testTheThemesAreNamedForTheSettingsScreen() {
        XCTAssertEqual(Theme.allCases.map(\.name), ["Default", "Brown", "Dark red", "Teal", "Pink", "Carrot", "Red", "Orange", "Yellow", "Green", "Blue", "Violet"])
    }
}
