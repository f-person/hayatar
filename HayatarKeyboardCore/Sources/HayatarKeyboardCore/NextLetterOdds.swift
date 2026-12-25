/// How likely each letter is to be typed next, from counts of letter triples in real text
/// (tool/corpus/count_letter_triples.py). Used to weigh a tap that lands between two keys.
public struct NextLetterOdds: Sendable {
    private typealias Shares = [Character: Double]

    private let afterTwoLetters: [String: Shares]
    private let afterOneLetter: [Character: Shares]
    private let overall: Shares

    /// What the two letters before, the one letter before and no context each count for.
    private static let blend = (twoLetters: 0.7, oneLetter: 0.2, overall: 0.1)
    private static let wordStart: Character = "^"
    private static let wordEnd: Character = "$"
    public static let countedTextOrthography = Orthography.reformed

    /// `triplesTable` has one row per triple: the two letters before («^» for each missing one at the start of
    /// a word), a tab, the letter that follows («$» for the end of the word), a tab, its count.
    public init(triplesTable: String) {
        var twoLetterCounts: [String: Shares] = [:]
        var oneLetterCounts: [Character: Shares] = [:]
        var overallCounts: Shares = [:]
        for row in triplesTable.split(separator: "\n") {
            let fields = row.split(separator: "\t")
            guard fields.count == 3, let following = fields[1].first, following != Self.wordEnd,
                  let before = fields[0].last, let count = Double(fields[2]) else { continue }
            twoLetterCounts[String(fields[0]), default: [:]][following, default: 0] += count
            oneLetterCounts[before, default: [:]][following, default: 0] += count
            overallCounts[following, default: 0] += count
        }
        func shares(_ counts: Shares) -> Shares {
            let total = counts.values.reduce(0, +)
            return counts.mapValues { $0 / total }
        }
        afterTwoLetters = twoLetterCounts.mapValues(shares)
        afterOneLetter = oneLetterCounts.mapValues(shares)
        overall = shares(overallCounts)
    }

    /// The share of each letter after the text before the caret, keyed by the letter as a lowercase key types it.
    /// Every letter the table knows gets a share, however unlikely here.
    public func odds(after beforeCaret: String) -> [String: Double] {
        let word = Self.countedTextOrthography.writingYev(
            in: DocumentContext(beforeCaret: beforeCaret).wordBeforeCaret.lowercased()
        ).filter { !DocumentContext.marksInsideWords.contains($0) }
        let last = word.last ?? Self.wordStart
        let secondToLast = word.dropLast().last ?? Self.wordStart
        let twoLetters = afterTwoLetters[String([secondToLast, last])] ?? [:]
        let oneLetter = afterOneLetter[last] ?? [:]
        var odds: [String: Double] = [:]
        for (letter, overallShare) in overall {
            odds[String(letter)] = Self.blend.twoLetters * (twoLetters[letter] ?? 0)
                + Self.blend.oneLetter * (oneLetter[letter] ?? 0) + Self.blend.overall * overallShare
        }
        return odds
    }
}
