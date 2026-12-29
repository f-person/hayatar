import XCTest
@testable import SharedDefaults

final class LayoutTests: XCTestCase {
    func testEveryLayoutIsReadBackFromItsStoredName() {
        for layout in Layout.allCases {
            XCTAssertEqual(Layout(storedValue: layout.rawValue), layout)
        }
    }

    func testAnUnknownStoredLayoutReadsAsTheDefault() {
        XCTAssertEqual(Layout(storedValue: "dvorak"), .phonetic)
        XCTAssertEqual(Layout(storedValue: ""), .phonetic)
    }

    func testTheLayoutsAreNamedForTheSettingsScreen() {
        XCTAssertEqual(Layout.allCases.map(\.name), ["Phonetic", "Western", "HM QWERTY", "Typewriter", "iOS Armenian"])
    }
}
