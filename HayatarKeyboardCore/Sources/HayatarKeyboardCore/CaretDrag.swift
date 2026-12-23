public enum KeyboardSurface: Hashable, Sendable {
    case keys
    /// Every key blank: the finger moves the caret.
    case caretTrackpad
    /// A finger is drawing a word across the keys: no key looks pressed and none offers its held alternatives.
    case swipe
}

/// Numbers measured on the iOS 27.2 keyboards, in points.
public enum CaretModeMetrics {
    /// A finger further than this from where it went down when the hold delay passes types a space when it lifts.
    public static let travelAllowedBeforeStart = 18.0
    /// iOS moves its caret a point per point of slow travel; Armenian letters in a field's 17 pt text average this width.
    public static let pointsPerCharacter = 8.0
    /// A finger that lifts having gone less far than this leaves the keys blank a moment longer.
    public static let travelThatReturnsTheKeysAtOnce = 16.0

    /// Caret points per finger point, by finger speed in points per second: iOS's own, from scripted strokes of even speed.
    static let gainBySpeed: [(speed: Double, gain: Double)] = [(90, 1), (120, 1.2), (180, 1.55), (240, 1.7), (400, 1.9), (750, 2.4)]

    static func gain(atSpeed speed: Double) -> Double {
        guard let faster = gainBySpeed.firstIndex(where: { $0.speed >= speed }) else { return gainBySpeed[gainBySpeed.count - 1].gain }
        guard faster > 0 else { return gainBySpeed[0].gain }
        let (below, above) = (gainBySpeed[faster - 1], gainBySpeed[faster])
        return below.gain + (above.gain - below.gain) * (speed - below.speed) / (above.speed - below.speed)
    }
}

/// Turns the finger's travel while caret mode lasts into caret steps along the text.
struct CaretDrag: Hashable, Sendable {
    private let start: FingerPoint
    private var lastX: Double
    private var lastTime: Double
    private var caretPoints = 0.0
    private var charactersMoved = 0
    private var furthestTravel = 0.0

    init(from finger: FingerPoint, at time: Double) {
        start = finger
        lastX = finger.x
        lastTime = time
    }

    var returnsTheKeysAtOnce: Bool { furthestTravel >= CaretModeMetrics.travelThatReturnsTheKeysAtOnce }

    /// Characters the caret is to move now; vertical travel moves nothing, as a keyboard extension can only step along the text.
    mutating func charactersToMove(for finger: FingerPoint, at time: Double) -> Int {
        furthestTravel = max(furthestTravel, finger.distance(from: start))
        let fingerPoints = finger.x - lastX
        guard fingerPoints != 0 else { return 0 }
        let elapsed = time - lastTime
        let speed = elapsed > 0 ? abs(fingerPoints) / elapsed : 0
        caretPoints += fingerPoints * CaretModeMetrics.gain(atSpeed: speed)
        lastX = finger.x
        lastTime = time
        let charactersWanted = Int((caretPoints / CaretModeMetrics.pointsPerCharacter).rounded())
        defer { charactersMoved = charactersWanted }
        return charactersWanted - charactersMoved
    }
}
