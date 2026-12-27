import Foundation

/// Finds emoji by the words of their names and keywords.
///
/// As measured on iOS: the query's last word has to begin a word of the emoji, and each word before it has to be
/// one. The order is Hayatar's own: an emoji whose name holds the word comes before one that only has it as a
/// keyword, a whole word before the start of one, and equals stay in the catalog's order.
public struct EmojiSearch: Sendable {
    private let emoji: [Emoji]
    private let words: [String]
    /// For the word at the same place in `words`, every emoji that has it.
    private let holders: [[Holder]]

    private struct Holder {
        let emojiIndex: Int32
        let isInName: Bool
    }

    public init(_ catalog: EmojiCatalog) {
        emoji = catalog.emoji
        var holdersOfWord: [String: [Holder]] = [:]
        for (index, entry) in catalog.emoji.enumerated() {
            var nameWords = Set(Self.words(of: entry.name))
            for word in nameWords {
                holdersOfWord[word, default: []].append(Holder(emojiIndex: Int32(index), isInName: true))
            }
            for keyword in entry.keywords {
                for word in Self.words(of: keyword) where nameWords.insert(word).inserted {
                    holdersOfWord[word, default: []].append(Holder(emojiIndex: Int32(index), isInName: false))
                }
            }
        }
        words = holdersOfWord.keys.sorted()
        holders = words.map { holdersOfWord[$0] ?? [] }
    }

    public func emoji(matching query: String) -> [Emoji] {
        var costs: [Int32: Int] = [:]
        let queryWords = Self.words(of: query)
        for (position, queryWord) in queryWords.enumerated() {
            let isBeingTyped = position == queryWords.count - 1
            var costsForWord: [Int32: Int] = [:]
            var index = firstIndex(notBefore: queryWord)
            while index < words.count, words[index].hasPrefix(queryWord) {
                let isWholeWord = words[index] == queryWord
                guard isWholeWord || isBeingTyped else { break }
                for holder in holders[index] {
                    let cost = (holder.isInName ? 0 : 2) + (isWholeWord ? 0 : 1)
                    costsForWord[holder.emojiIndex] = min(cost, costsForWord[holder.emojiIndex] ?? cost)
                }
                index += 1
            }
            if position == 0 {
                costs = costsForWord
            } else {
                var narrowed: [Int32: Int] = [:]
                for (emojiIndex, cost) in costs {
                    if let costForWord = costsForWord[emojiIndex] { narrowed[emojiIndex] = cost + costForWord }
                }
                costs = narrowed
            }
            if costs.isEmpty { return [] }
        }
        return costs.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map { emoji[Int($0.key)] }
    }

    private func firstIndex(notBefore word: String) -> Int {
        var low = 0
        var high = words.count
        while low < high {
            let middle = (low + high) / 2
            if words[middle] < word { low = middle + 1 } else { high = middle }
        }
        return low
    }

    /// Lowercase words of letters and digits, with «և» as the two letters CLDR's keywords spell it with.
    static func words(of text: String) -> [String] {
        Orthography.classical.writingYev(in: text.lowercased())
            .split { !($0.isLetter || $0.isNumber) }
            .map(String.init)
    }
}
