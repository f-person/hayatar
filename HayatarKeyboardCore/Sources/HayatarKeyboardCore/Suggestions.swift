import Foundation

/// How «և» is written: the dictionaries use the ligature; some writers want two letters.
public enum YevSpelling: Hashable, Sendable {
    case ligature
    case twoLetters

    private static let ligatureText = "և"
    private static let twoLettersText = "եւ"

    static func asInDictionaries(_ word: String) -> String {
        word.replacingOccurrences(of: twoLettersText, with: ligatureText)
    }

    func written(_ dictionaryWord: String) -> String {
        switch self {
        case .ligature: return dictionaryWord
        case .twoLetters: return dictionaryWord.replacingOccurrences(of: Self.ligatureText, with: Self.twoLettersText)
        }
    }
}

/// The word being typed, as the dictionary is asked about it.
public struct SuggestionQuery: Hashable, Sendable {
    public let typed: String
    /// The typed word in the dictionaries' spelling; its capitals stay, the dictionary reads them.
    public let lookup: String

    /// Nil when the caret does not follow a word, or text is selected.
    public init?(_ context: DocumentContext) {
        guard context.selected.isEmpty else { return nil }
        let word = context.wordBeforeCaret
        guard !word.isEmpty else { return nil }
        typed = word
        lookup = YevSpelling.asInDictionaries(word)
    }
}

public struct Suggestion: Hashable, Sendable {
    /// What choosing it writes.
    public let text: String
    /// The typed word it was made for, which it replaces.
    public let replacing: String
    /// The typed word is shown in quotes when the dictionary does not know it.
    public let showsQuotes: Bool
}

public enum SuggestionBar {
    public static let slotCount = 3

    /// The typed word first, then the dictionary's candidates in its order.
    public static func suggestions(
        for query: SuggestionQuery, isTypedWordKnown: Bool, candidates: [String], yevSpelling: YevSpelling
    ) -> [Suggestion] {
        var suggestions = [Suggestion(text: query.typed, replacing: query.typed, showsQuotes: !isTypedWordKnown)]
        for candidate in candidates where suggestions.count < slotCount {
            let text = yevSpelling.written(candidate)
            if !suggestions.contains(where: { $0.text == text }) {
                suggestions.append(Suggestion(text: text, replacing: query.typed, showsQuotes: false))
            }
        }
        return suggestions
    }
}
