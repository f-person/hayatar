import XCTest
@testable import SharedDefaults

final class KeyboardSizeTests: XCTestCase {
    private var devices: [Device] = []

    override func tearDown() {
        devices.forEach { $0.local.removePersistentDomain(forName: $0.suiteName) }
        super.tearDown()
    }

    private func openKeyboard(storing value: String?, for key: PreferenceKey) -> SharedDefaults {
        let device = Device(suiteName: "dev.fperson.hayatar.tests.\(UUID().uuidString)")
        devices.append(device)
        device.local.set(value, forKey: key.rawValue)
        return device.openKeyboard()
    }

    func testAFreshInstallHasAMediumSuggestionBarAndStandardKeys() {
        let defaults = openKeyboard(storing: nil, for: .suggestionBarHeight)
        XCTAssertEqual(SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value), .medium)
        XCTAssertEqual(KeySizePreference(storedValue: defaults.keySize.value), .standard)
    }

    func testAnUnknownStoredSizeReadsAsTheDefault() {
        XCTAssertEqual(SuggestionBarHeight(storedValue: openKeyboard(storing: "huge", for: .suggestionBarHeight).suggestionBarHeight.value), .medium)
        XCTAssertEqual(KeySizePreference(storedValue: openKeyboard(storing: "huge", for: .keySize).keySize.value), .standard)
        XCTAssertEqual(SuggestionBarHeight(storedValue: ""), .medium)
        XCTAssertEqual(KeySizePreference(storedValue: ""), .standard)
    }

    func testEverySizeIsReadBackAsStored() {
        for height in SuggestionBarHeight.allCases {
            let defaults = openKeyboard(storing: height.rawValue, for: .suggestionBarHeight)
            XCTAssertEqual(SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value), height)
        }
        for keySize in KeySizePreference.allCases {
            XCTAssertEqual(KeySizePreference(storedValue: openKeyboard(storing: keySize.rawValue, for: .keySize).keySize.value), keySize)
        }
    }

    func testResettingToDefaultsBringsBackTheDefaultSizes() {
        let defaults = openKeyboard(storing: SuggestionBarHeight.compact.rawValue, for: .suggestionBarHeight)
        defaults.keySize.value = KeySizePreference.compact.rawValue
        defaults.resetToDefaults()
        XCTAssertEqual(SuggestionBarHeight(storedValue: defaults.suggestionBarHeight.value), .medium)
        XCTAssertEqual(KeySizePreference(storedValue: defaults.keySize.value), .standard)
    }

    func testTheSuggestionBarGrowsFromCompactToTall() {
        XCTAssertEqual(SuggestionBarHeight.allCases.map(\.points), [24, 32, 42])
    }
}
