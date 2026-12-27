import XCTest
@testable import HayatarKeyboardCore

final class CostTests: XCTestCase {
    /// A press that flips shift redraws the keys, so the two are timed as one; the bound only catches a blow-up.
    func testAKeyPressWithItsLayoutStaysFarBelowAFrame() {
        var session = TypingSession(field: FieldTraits(autocapitalization: .words), context: DocumentContext())
        var document = DocumentContext(beforeCaret: String(repeating: "բառ ", count: 50))
        let presses = 5_000
        let start = DispatchTime.now().uptimeNanoseconds
        for index in 0..<presses {
            let role: KeyRole = index.isMultiple(of: 2) ? .character("ա") : .space
            let time = Double(index)
            _ = session.handle(.pressed(role), at: time, context: document)
            document = document.applying(session.handle(.released(role), at: time, context: document).edits)
            _ = KeyboardLayout(LayoutRequest(
                width: 402, sideInset: 0, scale: 3, metrics: .phonePortrait,
                settings: Fixture.settings(), state: session.state, showsNextKeyboardKey: false))
        }
        let millisecondsPerPress = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000 / Double(presses)
        print("COST key press with layout: \(millisecondsPerPress) ms")
        XCTAssertLessThan(millisecondsPerPress, 5)
    }

    /// Reading and indexing happen once, off the main thread; a search runs on it at every key of the query.
    func testTheSlowestEmojiSearchStaysBelowAFrame() throws {
        func milliseconds(_ work: () throws -> Void) rethrows -> Double {
            let start = DispatchTime.now().uptimeNanoseconds
            try work()
            return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        }
        let table = Reference.repository.appendingPathComponent("HayatarKeyboard/Emoji/emoji-hy.tsv")
        var catalog = EmojiCatalog(table: "")
        let reading = try milliseconds { catalog = EmojiCatalog(table: try String(contentsOf: table, encoding: .utf8)) }
        var search = EmojiSearch(catalog)
        let indexing = milliseconds { search = EmojiSearch(catalog) }
        let queries = "աբգդեզէըթժիլխծկհձղճմյնշոչպջռսվտրցւփքօֆ".map(String.init) + ["սիր", "սիրտ", "դրոշ", "ժպտացող դեմք", "կատու"]
        let costs = queries.map { query in (0..<5).map { _ in milliseconds { _ = search.emoji(matching: query) } }.min() ?? 0 }
        let slowest = zip(queries, costs).max { $0.1 < $1.1 }!
        print("COST emoji table read: \(reading) ms, index: \(indexing) ms, slowest search «\(slowest.0)»: \(slowest.1) ms, mean: \(costs.reduce(0, +) / Double(costs.count)) ms")
        XCTAssertLessThan(slowest.1, 4)
    }
}
