import XCTest
@testable import HayatarKeyboardCore

final class PageRingTests: XCTestCase {
    func testAfterTheLastPageComesTheFirstAndBeforeTheFirstTheLast() {
        let ring = PageRing(pageCount: 12)
        XCTAssertEqual(ring.page(1, from: 0), 1)
        XCTAssertEqual(ring.page(1, from: 11), 0)
        XCTAssertEqual(ring.page(-1, from: 0), 11)
        XCTAssertEqual(ring.page(0, from: 5), 5)
        XCTAssertEqual(ring.page(25, from: 3), 4)
        XCTAssertEqual(ring.page(-25, from: 3), 2)
    }

    func testAWindowHoldsThePagesAroundTheOneShownAndWrapsAtBothEnds() {
        let ring = PageRing(pageCount: 12)
        XCTAssertEqual(PageWindow(ring: ring, showing: 0, pagesEachSide: 2).pages, [10, 11, 0, 1, 2])
        XCTAssertEqual(PageWindow(ring: ring, showing: 11, pagesEachSide: 2).pages, [9, 10, 11, 0, 1])
        XCTAssertEqual(PageWindow(ring: ring, showing: 5, pagesEachSide: 2).middleSlot, 2)
    }

    func testASwipeThatRestsOffTheMiddleMovesTheWindowAlongTheRing() {
        var window = PageWindow(ring: PageRing(pageCount: 12), showing: 0, pagesEachSide: 2)
        XCTAssertEqual(window.bringToTheMiddle(slot: 3), 1)
        XCTAssertEqual(window.pages, [11, 0, 1, 2, 3])
        XCTAssertEqual(window.bringToTheMiddle(slot: 0), -2, "two swipes back before the first came to rest")
        XCTAssertEqual(window.pages, [9, 10, 11, 0, 1])
        XCTAssertEqual(window.bringToTheMiddle(slot: 2), 0)
        XCTAssertEqual(window.pages, [9, 10, 11, 0, 1])
    }

    /// Four layouts are fewer than the five pages held, so one layout stands in both end slots: the slot says which.
    func testInARingShorterThanTheWindowTheSlotDecidesWhichWayItMoves() {
        var window = PageWindow(ring: PageRing(pageCount: 4), showing: 1, pagesEachSide: 2)
        XCTAssertEqual(window.pages, [3, 0, 1, 2, 3])
        XCTAssertEqual(window.bringToTheMiddle(slot: 4), 2)
        XCTAssertEqual(window.pages, [1, 2, 3, 0, 1])
        XCTAssertEqual(window.bringToTheMiddle(slot: 0), -2)
        XCTAssertEqual(window.pages, [3, 0, 1, 2, 3])
        var onePage = PageWindow(ring: PageRing(pageCount: 1), showing: 0, pagesEachSide: 2)
        XCTAssertEqual(onePage.bringToTheMiddle(slot: 3), 1)
        XCTAssertEqual(onePage.pages, [0, 0, 0, 0, 0])
    }

    func testSwipingOnThroughARingShowsEveryPageOnceAndComesBack() {
        var window = PageWindow(ring: PageRing(pageCount: 4), showing: 3, pagesEachSide: 2)
        var shown: [Int] = []
        for _ in 0..<4 {
            shown.append(window.pages[window.middleSlot])
            _ = window.bringToTheMiddle(slot: window.middleSlot + 1)
        }
        XCTAssertEqual(shown, [3, 0, 1, 2])
        XCTAssertEqual(window.pages[window.middleSlot], 3)
    }
}
