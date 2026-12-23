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
}
