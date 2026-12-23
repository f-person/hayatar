/// Which key a touch belongs to: the one whose core is nearest. A key's core is the line along the middle of
/// its cell, shortened at each end by half the narrowest cell, so a letter's core is its centre and a wide
/// key's is a line. Recorded on iOS Armenian, this rule names the key iOS chose for 98% of 717 taps on and
/// between keys, the rest lying within a probe's step of a boundary (reference/keyboard/…/tap-attribution).
struct TapAttribution: Hashable, Sendable {
    private struct Core: Hashable, Sendable {
        let fromX: Double
        let toX: Double
        let y: Double
    }

    private let cores: [Core]
    private let halfNarrowest: Double
    private let top: Double
    private let bottom: Double

    /// iOS gives the top row taps a little above it as well.
    static let reachAboveTopRow = 6.0

    init(cells: [KeyRectangle]) {
        let halfNarrowest = (cells.map(\.width).min() ?? 0) / 2
        self.halfNarrowest = halfNarrowest
        cores = cells.map { Core(fromX: $0.x + halfNarrowest, toX: $0.maxX - halfNarrowest, y: $0.y + $0.height / 2) }
        top = (cells.map(\.y).min() ?? 0) - Self.reachAboveTopRow
        bottom = cells.map(\.maxY).max() ?? 0
    }

    /// `bonuses`, one per cell, favour likelier keys: a key's bonus is taken off its squared distance, which moves
    /// its boundary with a neighbour by half their difference over the distance between the two cores.
    func indexOfCell(atX x: Double, y: Double, bonuses: [Double]? = nil) -> Int? {
        guard y >= top, y < bottom else { return nil }
        var nearest: (index: Int, score: Double)?
        for (index, core) in cores.enumerated() {
            let acrossDistance = x - min(max(x, core.fromX), core.toX)
            let score = acrossDistance * acrossDistance + (y - core.y) * (y - core.y) - (bonuses?[index] ?? 0)
            if nearest.map({ score < $0.score }) ?? true {
                nearest = (index, score)
            }
        }
        return nearest?.index
    }

    /// The distance between the cores of two neighbouring letters.
    var narrowestCellWidth: Double { halfNarrowest * 2 }
}
