/// A place on the keyboard, in its points; y grows downwards.
public struct FingerPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = FingerPoint(x: 0, y: 0)

    func distance(from other: FingerPoint) -> Double {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}

/// Where a sliding finger was and when, on the clock of the events that reported it.
public struct SwipePoint: Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let time: Double
}

/// A letter key a slide may pass: the letter it spells in a slide, and the middle of its cell.
public struct SwipeKey: Hashable, Sendable {
    public let letter: String
    public let x: Double
    public let y: Double

    /// The letter a slide reads from a key of the letters page that types `text`, or nil where it reads none.
    static func letter(spelledBy text: String, on page: KeyboardPage) -> String? {
        guard page == .letters else { return nil }
        // fastspell takes one letter per key and «ո» has a key of its own, so the «ու» key slides as «ւ».
        if VyunKey(text: text) != nil { return VyunKey.letter.text }
        return text.count == 1 && text.allSatisfy(\.isLetter) ? text : nil
    }
}

/// Numbers measured on iOS English 27.2 with scripted strokes, in points.
public enum SwipeMetrics {
    /// A finger this far from where it went down is drawing a word; nearer, it taps or slips onto a neighbour.
    /// Strokes of a second became slides at 45 pt; quick ones of 50 pt did not and ones of 52 pt did.
    public static let travelThatStartsASwipe = 45.0
    /// The band's candidates are asked for again each time the finger has gone this much further.
    public static let travelBetweenPreviews = 12.0
    /// The word to write and an alternative for each slot of the band.
    public static let wordsToAskFor = 1 + SuggestionBar.slotCount
    /// Finger positions nearer than this to the last one kept add nothing a recogniser can use.
    static let smallestStep = 0.5
}

/// The way of one finger over the keys since it went down.
struct SwipePath: Hashable, Sendable {
    private(set) var points: [SwipePoint]
    private var length = 0.0
    private var furthestFromStart = 0.0
    private var lengthAtLastPreview = 0.0

    init(from point: FingerPoint, at time: Double) {
        points = [SwipePoint(x: point.x, y: point.y, time: time)]
    }

    private var start: FingerPoint { FingerPoint(x: points[0].x, y: points[0].y) }
    private var end: FingerPoint { FingerPoint(x: points[points.count - 1].x, y: points[points.count - 1].y) }

    /// Measured on iOS: a slide that ends in the band is written, one that ends above the keyboard is dropped.
    var endsAboveTheKeyboard: Bool { end.y < 0 }

    var isASwipe: Bool { furthestFromStart >= SwipeMetrics.travelThatStartsASwipe }

    mutating func extend(to point: FingerPoint, at time: Double) {
        let step = point.distance(from: end)
        guard step >= SwipeMetrics.smallestStep else { return }
        length += step
        furthestFromStart = max(furthestFromStart, point.distance(from: start))
        points.append(SwipePoint(x: point.x, y: point.y, time: time))
    }

    var isDueForPreview: Bool { length - lengthAtLastPreview >= SwipeMetrics.travelBetweenPreviews }

    mutating func previewWasAsked() {
        lengthAtLastPreview = length
    }
}

public enum SwipePurpose: Hashable, Sendable {
    /// The finger is still moving: the answer only shows in the band.
    case preview
    /// The finger lifted: the answer's first word is written.
    case word
}

/// A path the shell is to have read as a word; it answers through `TypingSession.receive`.
public struct SwipeRequest: Hashable, Sendable {
    public struct ID: Hashable, Sendable {
        fileprivate let sessionMark: UInt64
        fileprivate let number: Int
    }

    public let id: ID
    public let purpose: SwipePurpose
    public let path: [SwipePoint]
}

/// Mints the ids of one session's requests. An answer still on its way when the next session starts carries the
/// earlier session's mark, so the next session takes it for no request of its own.
struct SwipeRequestCounter: Hashable, Sendable {
    private let sessionMark = UInt64.random(in: .min ... .max)
    private var requestsMade = 0

    mutating func request(_ purpose: SwipePurpose, _ path: SwipePath) -> SwipeRequest {
        requestsMade += 1
        return SwipeRequest(id: SwipeRequest.ID(sessionMark: sessionMark, number: requestsMade), purpose: purpose, path: path.points)
    }
}

public struct SwipeAnswer: Hashable, Sendable {
    public let request: SwipeRequest.ID
    /// The words the path may spell, best first, as they are written; empty when it spells nothing.
    public let words: [String]

    /// `candidates` are the dictionary's, in its spelling and order.
    public init(to request: SwipeRequest, candidates: [String], yevSpelling: YevSpelling) {
        self.request = request.id
        var words: [String] = []
        for candidate in candidates.map(yevSpelling.written) where !words.contains(candidate) {
            words.append(candidate)
        }
        self.words = words
    }
}

/// The capitals a slid word and its alternatives are written with.
struct SwipeCapitals: Hashable, Sendable {
    private enum Extent: Hashable, Sendable {
        case none
        case firstLetter
        case everyLetter
    }

    private let extent: Extent

    init(shift: ShiftState, field: FieldTraits) {
        switch shift {
        case .off: extent = .none
        case .once: extent = field.autocapitalization == .allCharacters ? .everyLetter : .firstLetter
        case .locked: extent = .everyLetter
        }
    }

    func written(_ word: String) -> String {
        switch extent {
        case .none: return word
        case .firstLetter: return ShiftState.once.typedText(word, on: .letters)
        case .everyLetter: return ShiftState.locked.typedText(word, on: .letters)
        }
    }
}

/// Where a slid word needs a space before it, as measured on iOS English: after a letter, a digit or a closing
/// mark; none at the start of a line, after a space, after a mark that opens or after a hyphen.
enum SwipeSpacing {
    private static let openingMarks: Set<Character> = ["(", "[", "{", "«", "“", "‘", "‹"]
    private static let hyphens: Set<Character> = ["-", "֊", "‐", "‑"]
    private static let straightQuotes: Set<Character> = ["\"", "'"]

    /// Whether text typed right after a slid word is parted from it: a letter, a digit or a mark that opens is;
    /// a mark that closes or ends joins the word.
    static func startsAWord(_ text: String) -> Bool {
        text.first.map { $0.isLetter || $0.isNumber || openingMarks.contains($0) } ?? false
    }

    /// Text right after the caret is parted from the word slid in before it.
    static func needsSpace(before afterCaret: String) -> Bool {
        afterCaret.first.map { $0.isLetter || $0.isNumber } ?? false
    }

    static func needsSpace(after beforeCaret: String) -> Bool {
        guard let last = beforeCaret.last, !last.isWhitespace, !openingMarks.contains(last), !hyphens.contains(last) else { return false }
        guard straightQuotes.contains(last) else { return true }
        // A straight quote opens when nothing is written right before it.
        return beforeCaret.dropLast().last.map { !$0.isWhitespace } ?? false
    }
}

/// What the last slide left before the caret, until something else is typed or the caret leaves it.
enum SwipeAftermath: Hashable, Sendable {
    case word(String)
    /// A word slid in before other text: a space parts the two and the caret stands before that space.
    case wordBeforeText(String)
    /// One of the slid word's alternatives, chosen from the band, with the space that follows it.
    case chosenAlternative(String)

    private var text: String {
        switch self {
        case .word(let text), .wordBeforeText(let text), .chosenAlternative(let text): return text
        }
    }

    func stands(before context: DocumentContext) -> Bool {
        context.selected.isEmpty && context.beforeCaret.hasSuffix(text)
    }

    /// Measured on iOS: the first delete takes the slid word whole, or a chosen alternative with its space, but
    /// one letter of a word slid in before other text.
    var lengthOfFirstDelete: Int {
        switch self {
        case .word(let text), .chosenAlternative(let text): return text.count
        case .wordBeforeText: return 1
        }
    }

    /// Measured on iOS: what is tapped right after a slid word starts a new word, unless it is a mark that joins it.
    var partsWhatIsTypedNext: Bool {
        switch self {
        case .word: return true
        case .wordBeforeText, .chosenAlternative: return false
        }
    }
}

/// What a finished slide writes, from the words the dictionary read its path as.
struct SwipedWord: Hashable, Sendable {
    let edits: [Edit]
    let aftermath: SwipeAftermath
    let alternatives: [Suggestion]

    /// Nil when the path spells nothing.
    init?(spelling words: [String], in context: DocumentContext, capitals: SwipeCapitals) {
        guard let word = words.first.map(capitals.written) else { return nil }
        let spaceBefore = SwipeSpacing.needsSpace(after: context.beforeCaret) ? " " : ""
        if SwipeSpacing.needsSpace(before: context.afterCaret) {
            // Measured on iOS: the caret stays at the end of the word, before the space that parts it from what follows.
            edits = [.insert(spaceBefore + word + " "), .moveCaret(by: -1)]
            aftermath = .wordBeforeText(word)
        } else {
            edits = [.insert(spaceBefore + word)]
            aftermath = .word(word)
        }
        var alternatives: [Suggestion] = []
        for alternative in words.dropFirst().map(capitals.written) where alternatives.count < SuggestionBar.slotCount {
            if alternative != word, !alternatives.contains(where: { $0.text == alternative }) {
                alternatives.append(Suggestion(text: alternative, replacing: word, showsQuotes: false))
            }
        }
        self.alternatives = alternatives
    }
}

extension KeyboardLayout {
    /// The keys a slide can spell with, each as the one letter it spells.
    public var swipeKeys: [SwipeKey] {
        keys.compactMap { key in
            guard case .character(let text) = key.role, let letter = SwipeKey.letter(spelledBy: text, on: key.id.page) else { return nil }
            return SwipeKey(letter: letter, x: key.cell.x + key.cell.width / 2, y: key.cell.y + key.cell.height / 2)
        }
    }
}
