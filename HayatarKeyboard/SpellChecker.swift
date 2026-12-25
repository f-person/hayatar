import fastspell
import Foundation
import HayatarKeyboardCore
import SharedDefaults

/// Asks a compiled dictionary about the word being typed and about slides over the keys, off the main thread;
/// only the latest query is answered.
final class SpellChecker {
    let dictionaryChoice: SpellCheckDictionary
    let yevSpelling: YevSpelling
    /// Reading a slide takes a dictionary compiled with word counts.
    let canReadSwipes: Bool

    private enum Asked: Equatable {
        case nothingYet
        case query(SuggestionQuery?)
    }

    private let dictionary: OpaquePointer
    private let dictionaryOrthography: Orthography
    private let queue = DispatchQueue(label: "dev.fperson.hayatar.suggestions", qos: .userInitiated)
    private let latestLock = NSLock()
    private var latest = Asked.nothingYet
    private var latestSwipe: SwipeRequest.ID?

    private static let candidateLimit = 6

    init?(dictionary dictionaryChoice: SpellCheckDictionary, yevSpelling: YevSpelling) {
        guard let path = Bundle(for: SpellChecker.self).path(forResource: dictionaryChoice.filename, ofType: "fspl"),
              let dictionary = fastspell_open(path) else { return nil }
        self.dictionary = dictionary
        self.dictionaryChoice = dictionaryChoice
        self.yevSpelling = yevSpelling
        dictionaryOrthography = Orthography(dictionaryChoice.orthography)
        canReadSwipes = fastspell_frequency(dictionary, dictionaryChoice.orthography.wordEveryCountedDictionaryHas) > 0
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
            let lookup = query.lookup(in: dictionaryOrthography)
            let suggestions = SuggestionBar.suggestions(
                for: query,
                isTypedWordKnown: fastspell_spell(dictionary, lookup),
                candidates: candidates(for: lookup),
                yevSpelling: yevSpelling)
            DispatchQueue.main.async { [self] in
                guard isLatest(query) else { return }
                receive(suggestions)
            }
        }
    }

    /// Reads a slide as words and calls `receive` on the main thread. A slide still in progress is not read once a
    /// later request has overtaken it; a finished slide always is.
    /// Must be called on the main thread.
    func read(_ request: SwipeRequest, over keys: [SwipeKey], receive: @escaping (SwipeAnswer) -> Void) {
        setLatestSwipe(request.id)
        queue.async { [self] in
            guard request.purpose == .word || isLatestSwipe(request.id) else { return }
            let answer = SwipeAnswer(to: request, candidates: words(spelledBy: request.path, over: keys), yevSpelling: yevSpelling)
            DispatchQueue.main.async { receive(answer) }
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

    private func setLatestSwipe(_ request: SwipeRequest.ID) {
        latestLock.lock()
        defer { latestLock.unlock() }
        latestSwipe = request
    }

    private func isLatestSwipe(_ request: SwipeRequest.ID) -> Bool {
        latestLock.lock()
        defer { latestLock.unlock() }
        return latestSwipe == request
    }

    private static let collectWord: fastspell_receiver = { word, context in
        guard let word, let context else { return }
        context.assumingMemoryBound(to: [String].self).pointee.append(String(cString: word))
    }

    private func candidates(for word: String) -> [String] {
        var collected: [String] = []
        withUnsafeMutablePointer(to: &collected) { collectedPointer in
            fastspell_suggest(dictionary, word, Self.candidateLimit, Self.collectWord, collectedPointer)
        }
        return collected
    }

    private func words(spelledBy path: [SwipePoint], over keys: [SwipeKey]) -> [String] {
        let letters = keys.map { strdup($0.letter) }
        defer { letters.forEach { free($0) } }
        let dictionaryKeys = zip(keys, letters).map { key, letter in fastspell_key(character: UnsafePointer(letter), x: key.x, y: key.y) }
        let dictionaryPath = path.map { fastspell_point(x: $0.x, y: $0.y, time: $0.time) }
        var collected: [String] = []
        withUnsafeMutablePointer(to: &collected) { collectedPointer in
            fastspell_swipe(
                dictionary, dictionaryKeys, dictionaryKeys.count, dictionaryPath, dictionaryPath.count, SwipeMetrics.wordsToAskFor,
                Self.collectWord, collectedPointer)
        }
        return collected
    }
}
