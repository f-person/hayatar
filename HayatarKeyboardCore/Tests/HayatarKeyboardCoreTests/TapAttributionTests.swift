import XCTest
@testable import HayatarKeyboardCore

final class TapAttributionTests: XCTestCase {
    private func layout(_ letterLayout: LetterLayout = .phonetic, page: KeyboardPage = .letters) -> KeyboardLayout {
        KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
            settings: Fixture.settings(letterLayout), state: Fixture.state(page: page), showsNextKeyboardKey: false))
    }

    func testEveryPointOfTheRowsBelongsToAKey() {
        for letterLayout in LetterLayout.allCases {
            for page in [KeyboardPage.letters, .numbers, .symbols] {
                let layout = layout(letterLayout, page: page)
                var pointsWithoutKey = 0
                for y in stride(from: 51.0, to: layout.height, by: 1.0) {
                    for x in stride(from: 0.0, to: 402.0, by: 2) where layout.key(atX: x, y: y) == nil {
                        pointsWithoutKey += 1
                    }
                }
                XCTAssertEqual(pointsWithoutKey, 0, "\(letterLayout) \(page)")
            }
        }
    }

    func testATapInAGapGoesToTheNearerKey() throws {
        let layout = layout()
        let first = layout.keys[0], second = layout.keys[1], below = try XCTUnwrap(layout.keys.first { $0.id.row == 1 })
        let gapMiddle = (first.drawn.maxX + second.drawn.x) / 2
        XCTAssertEqual(layout.key(atX: gapMiddle - 0.5, y: first.drawn.y + 10)?.id, first.id)
        XCTAssertEqual(layout.key(atX: gapMiddle + 0.5, y: first.drawn.y + 10)?.id, second.id)
        XCTAssertEqual(layout.key(atX: first.drawn.x + 5, y: first.drawn.maxY + 9)?.id, first.id, "the gap below a key is its own")
        XCTAssertEqual(layout.key(atX: first.drawn.x + 5, y: below.drawn.y - 0.5)?.id, below.id)
    }

    func testTheTopRowReachesALittleAboveItself() {
        let layout = layout()
        XCTAssertEqual(layout.key(atX: 20, y: 51 - 5)?.id, layout.keys[0].id)
        XCTAssertNil(layout.key(atX: 20, y: 51 - 7))
        XCTAssertNil(layout.key(atX: 20, y: layout.height))
    }

    func testBesideAShorterRowTheNearestKeyWins() throws {
        let layout = layout(.hmQwerty)
        let thirdRow = layout.keys.filter { $0.id.row == 2 }
        let secondRow = layout.keys.filter { $0.id.row == 1 }
        XCTAssertLessThan(thirdRow.count, secondRow.count)
        let margin = thirdRow[0].cell.x / 2
        XCTAssertEqual(layout.key(atX: margin, y: thirdRow[0].cell.y + 27)?.id, thirdRow[0].id)
        XCTAssertEqual(layout.key(atX: margin, y: thirdRow[0].cell.y + 2)?.id, secondRow[0].id, "nearer the key above than the first of its own row")
    }

    func testAWideKeyOwnsItsWholeWidth() throws {
        let layout = layout()
        let space = try XCTUnwrap(layout.keys.first { $0.role == .space })
        for x in stride(from: space.cell.x + 0.5, to: space.cell.maxX, by: 4) {
            XCTAssertEqual(layout.key(atX: x, y: space.drawn.y + 20)?.role, .space, "\(x)")
        }
    }

    /// A scripted tap registers about a point right of where it is aimed: every recorded boundary sits that far left.
    private let scriptedTapOffset = 1.0

    private func wronglyAttributedTaps(keyboard: String) throws -> (wrong: [String], total: Int) {
        let folder = Reference.phone.appendingPathComponent("\(keyboard)/tap-attribution")
        var names: [String] = []
        var cells: [KeyRectangle] = []
        for row in try Reference.rows(folder.appendingPathComponent("keys.tsv")) {
            let name = row[0].lowercased()
            names.append(name.count == 1 || ["shift", "delete", "more", "space"].contains(name) ? name : "return")
            cells.append(KeyRectangle(x: Double(row[2])!, y: Double(row[3])!, width: Double(row[4])!, height: Double(row[5])!))
        }
        let attribution = TapAttribution(cells: cells)
        var wrong: [String] = []
        var total = 0
        for row in try Reference.rows(folder.appendingPathComponent("taps.tsv")).dropFirst() where row[2] != "unclear" && row[2] != "none" {
            total += 1
            let chosen = attribution.indexOfCell(atX: Double(row[0])! + scriptedTapOffset, y: Double(row[1])!).map { names[$0] }
            if chosen != row[2] {
                wrong.append("\(row[0]),\(row[1]) iOS \(row[2]), rule \(chosen ?? "none")")
            }
        }
        return (wrong, total)
    }

    func testTheRuleNamesTheKeyIOSArmenianChose() throws {
        let (wrong, total) = try wronglyAttributedTaps(keyboard: "armenian")
        XCTAssertGreaterThan(total, 700)
        XCTAssertLessThanOrEqual(wrong.count, total * 25 / 1000, wrong.joined(separator: "; "))
    }

    /// iOS English moves its boundaries by what is likely to be typed next, which the rule does not follow.
    func testTheRuleNamesTheKeyIOSEnglishChoseExceptWhereItFavoursLikelyLetters() throws {
        let (wrong, total) = try wronglyAttributedTaps(keyboard: "english")
        XCTAssertGreaterThan(total, 550)
        XCTAssertLessThanOrEqual(wrong.count, total * 7 / 100, wrong.joined(separator: "; "))
    }
}
