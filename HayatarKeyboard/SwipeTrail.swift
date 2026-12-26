import HayatarKeyboardCore
import UIKit

/// The line a finger leaves while it slides a word: widest and strongest at the finger, thinning and fading
/// behind it until it is gone.
final class SwipeTrail: NSObject {
    let layer = CALayer()

    private var points: [(point: CGPoint, time: CFTimeInterval)] = []
    private let bands: [CAShapeLayer]
    private var displayLink: CADisplayLink?

    /// iOS could not be measured drawing its trail (the simulator's scripted touches leave none), so these are
    /// chosen by eye.
    private static let secondsVisible = 0.55
    private static let bandCount = 10
    private static let widthAtFinger: CGFloat = 8
    private static let widthAtTail: CGFloat = 2
    private static let opacityAtFinger: Float = 0.55
    private static let leastDistanceBetweenPoints: CGFloat = 1.5

    override init() {
        layer.zPosition = LayerDepth.swipeTrail.rawValue
        bands = (0..<Self.bandCount).map { index in
            let band = CAShapeLayer()
            band.strokeColor = nil
            band.opacity = Self.opacityAtFinger * (1 - Float(index) / Float(Self.bandCount))
            return band
        }
        super.init()
        bands.forEach(layer.addSublayer)
    }

    func apply(_ palette: KeyboardPalette) {
        bands.forEach { $0.fillColor = UIColor(palette.swipeTrail).cgColor }
    }

    /// `time` is on the clock of `CACurrentMediaTime`, as a touch's timestamp is.
    func add(_ point: CGPoint, at time: CFTimeInterval) {
        if let last = points.last, hypot(point.x - last.point.x, point.y - last.point.y) < Self.leastDistanceBetweenPoints {
            return
        }
        points.append((point, time))
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(redraw))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func clear() {
        points = []
        redraw()
    }

    /// The line is one ribbon cut across into bands of falling opacity. Neighbouring bands share the edge between
    /// them exactly, so no part is drawn twice: strokes laid end to end overlap at their joins and show as dots.
    @objc private func redraw() {
        let now = CACurrentMediaTime()
        points.removeAll { now - $0.time > Self.secondsVisible }
        let edges = ribbonEdges(at: now)
        let secondsPerBand = Self.secondsVisible / Double(Self.bandCount)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (index, band) in bands.enumerated() {
            let youngest = Double(index) * secondsPerBand, oldest = Double(index + 1) * secondsPerBand
            // Points run from oldest to newest; a band also takes the point just older than its own, the shared edge.
            var inBand = points.indices.filter { now - points[$0].time >= youngest && now - points[$0].time < oldest }
            if let first = inBand.first, first > 0 {
                inBand.insert(first - 1, at: 0)
            } else if inBand.isEmpty, let older = points.indices.last(where: { now - points[$0].time >= oldest }),
                      points.indices.contains(older + 1), now - points[older + 1].time < youngest {
                inBand = [older, older + 1]
            }
            let path = UIBezierPath()
            if inBand.count > 1 {
                path.move(to: edges[inBand[0]].left)
                inBand.dropFirst().forEach { path.addLine(to: edges[$0].left) }
                inBand.reversed().forEach { path.addLine(to: edges[$0].right) }
                path.close()
            }
            if index == 0, let newest = points.last, points.count > 1 {
                let radius = Self.widthAtFinger / 2
                path.append(UIBezierPath(ovalIn: CGRect(x: newest.point.x - radius, y: newest.point.y - radius, width: 2 * radius, height: 2 * radius)))
                path.usesEvenOddFillRule = false
            }
            band.path = path.cgPath
        }
        CATransaction.commit()
        if points.isEmpty {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    /// The two sides of the ribbon at each point: half its width out from the point, square to the line there.
    private func ribbonEdges(at now: CFTimeInterval) -> [(left: CGPoint, right: CGPoint)] {
        points.indices.map { index in
            let point = points[index].point
            let before = points[max(index - 1, 0)].point, after = points[min(index + 1, points.count - 1)].point
            let length = max(hypot(after.x - before.x, after.y - before.y), 0.001)
            let across = CGPoint(x: -(after.y - before.y) / length, y: (after.x - before.x) / length)
            let age = CGFloat(min(max((now - points[index].time) / Self.secondsVisible, 0), 1))
            let half = (Self.widthAtFinger + (Self.widthAtTail - Self.widthAtFinger) * age) / 2
            return (CGPoint(x: point.x + across.x * half, y: point.y + across.y * half),
                    CGPoint(x: point.x - across.x * half, y: point.y - across.y * half))
        }
    }
}
