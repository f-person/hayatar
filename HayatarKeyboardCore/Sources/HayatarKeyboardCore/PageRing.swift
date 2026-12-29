/// The pages of a picker, which follow each other round and round: after the last comes the first.
public struct PageRing: Hashable, Sendable {
    public let pageCount: Int

    public init(pageCount: Int) {
        self.pageCount = pageCount
    }

    public func page(_ step: Int, from page: Int) -> Int {
        ((page + step) % pageCount + pageCount) % pageCount
    }
}

/// The pages a carousel holds at once: the one shown in its middle slot and as many on each side, so a second swipe
/// can start before the first has come to rest. A ring shorter than the window has the same page in two slots.
public struct PageWindow: Hashable, Sendable {
    public let ring: PageRing
    public let pagesEachSide: Int
    /// The ring's page in each slot, from the left.
    public private(set) var pages: [Int]

    public init(ring: PageRing, showing page: Int, pagesEachSide: Int) {
        self.ring = ring
        self.pagesEachSide = pagesEachSide
        pages = (-pagesEachSide...pagesEachSide).map { ring.page($0, from: page) }
    }

    public var middleSlot: Int { pagesEachSide }

    /// Moves the window along the ring until `slot` is its middle, and says how far: slots given up on the left
    /// and gained on the right, the other way round below zero.
    public mutating func bringToTheMiddle(slot: Int) -> Int {
        let moved = slot - middleSlot
        for _ in 0..<abs(moved) {
            if moved > 0 {
                pages.removeFirst()
                pages.append(ring.page(1, from: pages[pages.count - 1]))
            } else {
                pages.removeLast()
                pages.insert(ring.page(-1, from: pages[0]), at: 0)
            }
        }
        return moved
    }
}
