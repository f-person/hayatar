import XCTest
@testable import HayatarKeyboardCore

final class LikelyLetterTests: XCTestCase {
    /// «բա» is followed by «ր» nine times in ten; at the start of a word «ա» and «բ» are equally common. Of the
    /// 310 letters counted in all, 150 are «ա» and 100 are «ր».
    private let odds = NextLetterOdds(triplesTable: """
        ^^\tա\t50
        ^^\tբ\t50
        ^ա\tր\t10
        ^բ\tա\t100
        բա\tր\t90
        բա\tն\t10
        բա\t$\t500
        ար\t$\t100
        """)

    private func layout(vyunKey: VyunKey = .letter) -> KeyboardLayout {
        KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
            settings: Fixture.settings(vyunKey: vyunKey), state: Fixture.state(), showsNextKeyboardKey: false))
    }

    func testOddsFollowTheLastTwoLettersOfTheWord() {
        XCTAssertEqual(odds.odds(after: "")["ա"]!, 0.7 * 0.5 + 0.2 * 0.5 + 0.1 * (150.0 / 310), accuracy: 0.0001)
        XCTAssertEqual(odds.odds(after: "մի բա")["ր"]!, 0.7 * 0.9 + 0.2 * (100.0 / 110) + 0.1 * (100.0 / 310), accuracy: 0.0001)
        XCTAssertGreaterThan(odds.odds(after: "Բա")["ր"]!, 5 * odds.odds(after: "Բա")["ն"]!)
        XCTAssertEqual(odds.odds(after: "բա "), odds.odds(after: ""))
        XCTAssertEqual(odds.odds(after: "բ՞ա"), odds.odds(after: "բա"))
    }

    func testYevTypedAsTwoLettersIsReadAsTheLigatureTheCountedTextHas() {
        let odds = NextLetterOdds(triplesTable: "աև\tս\t90\nաև\tլ\t10\nեւ\tր\t50\n")
        XCTAssertEqual(odds.odds(after: "նաեւ"), odds.odds(after: "նաև"))
        XCTAssertGreaterThan(odds.odds(after: "նաեւ")["ս"]!, odds.odds(after: "նաեւ")["ր"]!)
    }

    func testEveryKnownLetterKeepsAShareAndTheEndOfAWordIsNotALetter() {
        let unseen = odds.odds(after: "նն")
        XCTAssertEqual(Set(unseen.keys), ["ա", "բ", "ր", "ն"])
        XCTAssertTrue(unseen.values.allSatisfy { $0 > 0 })
        XCTAssertEqual(unseen.values.reduce(0, +), 0.1, accuracy: 0.0001, "only the overall shares are left")
    }

    func testALikelyLetterTakesTheTapsBetweenItAndAnUnlikelyNeighbour() throws {
        let layout = layout()
        let likely = try XCTUnwrap(layout.keys.first { $0.role == .character("ր") })
        let neighbour = try XCTUnwrap(layout.keys.first { $0.id.row == likely.id.row && $0.id.column == likely.id.column - 1 })
        let boundary = likely.cell.x
        let y = likely.cell.y + 27
        let bonuses = try XCTUnwrap(layout.tapBonuses(favouring: ["ր": 0.9, "ջ": 0.001, "չ": 0.001, "ա": 0.03]))
        XCTAssertEqual(layout.key(atX: boundary - 3, y: y)?.id, neighbour.id)
        XCTAssertEqual(layout.key(atX: boundary - 3, y: y, bonuses: bonuses)?.id, likely.id)
    }

    func testABoundaryMovesNoFurtherThanTheLimitAndAKeysMiddleStaysItsOwn() throws {
        let layout = layout()
        let likely = try XCTUnwrap(layout.keys.first { $0.role == .character("ր") })
        let neighbour = try XCTUnwrap(layout.keys.first { $0.id.row == likely.id.row && $0.id.column == likely.id.column - 1 })
        let y = likely.cell.y + 27
        let bonuses = try XCTUnwrap(layout.tapBonuses(favouring: ["ր": 0.999999, "ջ": 0.000000001, "ա": 0.0000001]))
        let limit = LikelyLetterWeighting.largestBoundaryShift
        XCTAssertEqual(layout.key(atX: likely.cell.x - limit + 0.5, y: y, bonuses: bonuses)?.id, likely.id)
        XCTAssertEqual(layout.key(atX: likely.cell.x - limit - 0.5, y: y, bonuses: bonuses)?.id, neighbour.id)
        XCTAssertEqual(layout.key(atX: neighbour.cell.x + neighbour.cell.width / 2, y: y, bonuses: bonuses)?.id, neighbour.id)
    }

    func testOtherKeysAreNotWeighed() throws {
        let layout = layout()
        let bonuses = try XCTUnwrap(layout.tapBonuses(favouring: ["զ": 0.9, "շ": 0.0001]))
        for (key, bonus) in zip(layout.keys, bonuses) {
            if case .character(let letter) = key.role, ["զ", "շ"].contains(letter) { continue }
            XCTAssertEqual(bonus, 0, "\(key.role)")
        }
        let space = try XCTUnwrap(layout.keys.first { $0.role == .space })
        XCTAssertEqual(layout.key(atX: space.cell.x + 2, y: space.cell.y + 27, bonuses: bonuses)?.role, .space)
    }

    func testTheDigraphKeyIsNotWeighedThoughVyunIsLikely() throws {
        let layout = layout(vyunKey: .digraph)
        let digraphKeyIndex = try XCTUnwrap(layout.keys.firstIndex { $0.role == .character("ու") })
        let bonuses = try XCTUnwrap(layout.tapBonuses(favouring: ["ւ": 0.9, "ո": 0.0001, "ա": 0.01]))
        XCTAssertEqual(bonuses[digraphKeyIndex], 0)
    }

    func testEqualOddsAndOtherPagesChangeNothing() {
        let layout = layout()
        let even = layout.tapBonuses(favouring: ["է": 0.1, "թ": 0.1, "փ": 0.1])
        XCTAssertEqual(even, Array(repeating: 0, count: layout.keys.count))
        let numbers = KeyboardLayout(LayoutRequest(
            width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
            settings: Fixture.settings(), state: Fixture.state(page: .numbers), showsNextKeyboardKey: false))
        XCTAssertNil(numbers.tapBonuses(favouring: ["է": 0.9, "թ": 0.1]))
        XCTAssertNil(layout.tapBonuses(favouring: [:]))
    }
}
