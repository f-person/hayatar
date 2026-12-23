import fastspell
import Foundation
import HayatarKeyboardCore
import SharedDefaults

/// Asks a compiled dictionary about the word being typed, off the main thread; only the latest query is answered.
final class SpellChecker {
    let dictionaryChoice: SpellCheckDictionary
    let yevSpelling: YevSpelling

    private enum Asked: Equatable {
        case nothingYet
        case query(SuggestionQuery?)
    }

    private let dictionary: OpaquePointer
    private let queue = DispatchQueue(label: "dev.fperson.hayatar.suggestions", qos: .userInitiated)
    private let latestLock = NSLock()
    private var latest = Asked.nothingYet

    private static let candidateLimit = 6

    init?(dictionary dictionaryChoice: SpellCheckDictionary, yevSpelling: YevSpelling) {
        guard let path = Bundle(for: SpellChecker.self).path(forResource: dictionaryChoice.filename, ofType: "fspl"),
              let dictionary = fastspell_open(path) else { return nil }
        self.dictionary = dictionary
        self.dictionaryChoice = dictionaryChoice
        self.yevSpelling = yevSpelling
    }

    deinit {
        fastspell_close(dictionary)
    }

    /// Calls `receive` on the main thread, unless the query is the one asked last or a later one overtakes it.
    /// Must be called on the main thread; no query (nil) is answered at once with no suggestions.
    func ask(_ query: SuggestionQuery?, receive: @escaping ([Suggestion]) -> Void) {
        guard setLatest(.query(query)) else { return }
        guard let query else {
            receive([])
            return
        }
        queue.async { [self] in
            guard isLatest(query) else { return }
            let suggestions = SuggestionBar.suggestions(
                for: query,
                isTypedWordKnown: fastspell_spell(dictionary, query.lookup),
                candidates: candidates(for: query.lookup),
                yevSpelling: yevSpelling)
            DispatchQueue.main.async { [self] in
                guard isLatest(query) else { return }
                receive(suggestions)
            }
        }
    }

    /// Makes the next `ask` answer even for the query asked last, and drops any answer still on its way.
    func forgetLatest() {
        _ = setLatest(.nothingYet)
    }

    /// False when it already was the latest.
    private func setLatest(_ asked: Asked) -> Bool {
        latestLock.lock()
        defer { latestLock.unlock() }
        guard latest != asked else { return false }
        latest = asked
        return true
    }

    private func isLatest(_ query: SuggestionQuery) -> Bool {
        latestLock.lock()
        defer { latestLock.unlock() }
        return latest == .query(query)
    }

    private func candidates(for word: String) -> [String] {
        var collected: [String] = []
        withUnsafeMutablePointer(to: &collected) { collectedPointer in
            fastspell_suggest(dictionary, word, Self.candidateLimit, { suggestion, context in
                guard let suggestion, let context else { return }
                context.assumingMemoryBound(to: [String].self).pointee.append(String(cString: suggestion))
            }, collectedPointer)
        }
        return collected
    }
}
