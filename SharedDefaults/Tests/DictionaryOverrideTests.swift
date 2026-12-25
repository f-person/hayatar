import XCTest
@testable import SharedDefaults

private let dictionaryKey = PreferenceKey.spellCheckDictionary.rawValue
private let appliedKey = DictionaryOverride.appliedKey
private let mix = SpellCheckDictionary.hayatarReformed.rawValue
private let armenian = SpellCheckDictionary.armenianSpellCheckDictionary.rawValue
private let martakert = SpellCheckDictionary.martakertHyspell.rawValue
private let classical = SpellCheckDictionary.wooormHyw.rawValue

final class DictionaryOverrideTests: XCTestCase {
    private var devices: [Device] = []

    override func tearDown() {
        devices.forEach { $0.local.removePersistentDomain(forName: $0.suiteName) }
        super.tearDown()
    }

    private func makeDevice(storing dictionary: String?) -> Device {
        let device = Device(suiteName: "dev.fperson.hayatar.tests.\(UUID().uuidString)")
        devices.append(device)
        device.local.set(dictionary, forKey: dictionaryKey)
        return device
    }

    private func syncingCloud(storing dictionary: String) -> CloudStoreFake {
        CloudStoreFake([PreferenceKey.enableSync.rawValue: true, dictionaryKey: dictionary])
    }

    func testArmenianAndMartakertMoveToTheMix() {
        for stored in [armenian, martakert] {
            let device = makeDevice(storing: stored)
            XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, mix)
            XCTAssertEqual(device.local.string(forKey: dictionaryKey), mix)
            XCTAssertTrue(device.local.bool(forKey: appliedKey))
        }
    }

    func testTheClassicalDictionaryStays() {
        let device = makeDevice(storing: classical)
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, classical)
        XCTAssertTrue(device.local.bool(forKey: appliedKey))
    }

    func testAFreshInstallIsOnlyMarked() {
        let device = makeDevice(storing: nil)
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, mix)
        XCTAssertNil(device.local.object(forKey: dictionaryKey))
        XCTAssertTrue(device.local.bool(forKey: appliedKey))
    }

    func testAnUnknownDictionaryMovesToTheMix() {
        let device = makeDevice(storing: "aDictionaryNoLongerShipped")
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, mix)
    }

    func testAPickAfterTheOverrideIsNeverOverridden() {
        let device = makeDevice(storing: martakert)
        device.openKeyboard().spellCheckDictionary.value = martakert
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, martakert)
    }

    func testAnyWriteComesAfterTheOverride() {
        let device = makeDevice(storing: armenian)
        device.openKeyboard().enableSuggestions.value = false
        XCTAssertEqual(device.local.string(forKey: dictionaryKey), mix)
    }

    func testResettingToDefaultsKeepsTheMarker() {
        let device = makeDevice(storing: martakert)
        let defaults = device.openKeyboard()
        defaults.resetToDefaults()
        XCTAssertTrue(device.local.bool(forKey: appliedKey))
        defaults.spellCheckDictionary.value = armenian
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, armenian)
    }

    func testNoDictionaryIsReplacedByOneOfAnotherOrthography() {
        for dictionary in SpellCheckDictionary.allCases {
            XCTAssertEqual(DictionaryOverride.dictionary(replacing: dictionary).orthography, dictionary.orthography, "\(dictionary)")
        }
    }

    func testTheAppCompletesInICloudWhatTheKeyboardDidOnTheDevice() {
        let cloud = syncingCloud(storing: armenian)
        let device = makeDevice(storing: armenian)
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, mix)
        XCTAssertEqual(device.openApp(with: cloud).spellCheckDictionary.value, mix)
        XCTAssertEqual(cloud.object(forKey: dictionaryKey) as? String, mix)
        XCTAssertTrue(cloud.bool(forKey: appliedKey))
        _ = device.openApp(with: cloud)
        XCTAssertEqual(device.openKeyboard().spellCheckDictionary.value, mix)
    }

    func testADeviceStillHoldingTheOldChoiceDoesNotBringItBack() {
        let cloud = syncingCloud(storing: armenian)
        let first = makeDevice(storing: armenian)
        let second = makeDevice(storing: armenian)
        _ = first.openApp(with: cloud)
        _ = second.openApp(with: cloud)
        XCTAssertEqual(cloud.object(forKey: dictionaryKey) as? String, mix)
        XCTAssertEqual(second.openKeyboard().spellCheckDictionary.value, mix)
        XCTAssertTrue(second.local.bool(forKey: appliedKey))
    }

    func testADeviceUpdatedLaterKeepsAPickMadeAfterTheOverride() {
        let cloud = syncingCloud(storing: armenian)
        let first = makeDevice(storing: armenian)
        let second = makeDevice(storing: armenian)
        first.openApp(with: cloud).spellCheckDictionary.value = martakert
        XCTAssertEqual(second.openApp(with: cloud).spellCheckDictionary.value, martakert)
        XCTAssertEqual(cloud.object(forKey: dictionaryKey) as? String, martakert)
        XCTAssertEqual(second.openKeyboard().spellCheckDictionary.value, martakert)
    }

    func testADeviceWhoseKeyboardOpensFirstUsesTheMixUntilItsAppOpens() {
        let cloud = syncingCloud(storing: armenian)
        let first = makeDevice(storing: armenian)
        let second = makeDevice(storing: armenian)
        first.openApp(with: cloud).spellCheckDictionary.value = martakert
        XCTAssertEqual(second.openKeyboard().spellCheckDictionary.value, mix)
        _ = second.openApp(with: cloud)
        XCTAssertEqual(second.openKeyboard().spellCheckDictionary.value, martakert)
        XCTAssertEqual(cloud.object(forKey: dictionaryKey) as? String, martakert)
    }

    func testWithSyncOffICloudIsLeftAlone() {
        let cloud = CloudStoreFake([dictionaryKey: armenian])
        let device = makeDevice(storing: armenian)
        XCTAssertEqual(device.openApp(with: cloud).spellCheckDictionary.value, mix)
        XCTAssertEqual(cloud.object(forKey: dictionaryKey) as? String, armenian)
        XCTAssertNil(cloud.object(forKey: appliedKey))
    }
}

/// One install's app-group store, opened as the keyboard opens it (no iCloud) or as the app does.
private struct Device {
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

private final class CloudStoreFake: NSUbiquitousKeyValueStore {
    private var values: [String: Any]

    init(_ values: [String: Any]) {
        self.values = values
        super.init()
    }

    override func object(forKey key: String) -> Any? { values[key] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
}
